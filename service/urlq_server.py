#!/usr/bin/env python3
import json
import os
import sqlite3
import threading
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, HTTPServer
from socketserver import ThreadingMixIn
from typing import Any
from urllib.parse import urlparse, urlunparse

DEFAULT_HTTP_HOST = "127.0.0.1"
DEFAULT_HTTP_PORT = 17845
DEFAULT_DB = os.path.expanduser("~/.local/share/urlqueue/queue.db")


def env_path(key: str, fallback: str) -> str:
    value = os.environ.get(key)
    return os.path.expanduser(value) if value else fallback


def env_int(key: str, fallback: int) -> int:
    value = os.environ.get(key)
    if not value:
        return fallback
    try:
        return int(value)
    except ValueError:
        return fallback


def env_flag(key: str, fallback: bool = False) -> bool:
    value = os.environ.get(key)
    if value is None:
        return fallback
    return value.strip().lower() in {"1", "true", "yes", "on"}


def ensure_parent(path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def open_db(db_path: str) -> sqlite3.Connection:
    ensure_parent(db_path)
    conn = sqlite3.connect(db_path, check_same_thread=False)
    schema_path = os.environ.get("URLQ_SCHEMA") or os.path.join(
        os.path.dirname(__file__),
        "schema.sql",
    )
    with open(schema_path, "r", encoding="utf-8") as handle:
        conn.executescript(handle.read())
    conn.commit()
    return conn


def normalize_url(url: str) -> str:
    trimmed = url.strip()
    if not trimmed:
        return ""
    parsed = urlparse(trimmed)
    if not parsed.scheme or not parsed.netloc:
        return trimmed
    scheme = parsed.scheme.lower()
    netloc = parsed.netloc.lower()
    if scheme == "http" and netloc.endswith(":80"):
        netloc = netloc[:-3]
    if scheme == "https" and netloc.endswith(":443"):
        netloc = netloc[:-4]
    normalized = parsed._replace(scheme=scheme, netloc=netloc, fragment="")
    return urlunparse(normalized)


def validate_url(url: str) -> bool:
    if not (url.startswith("http://") or url.startswith("https://")):
        return False
    parsed = urlparse(url)
    if not parsed.hostname:
        return False
    host = parsed.hostname.lower()
    return host == "youtube.com" or host.endswith(".youtube.com") or host == "youtu.be"


class ThreadedHTTPServer(ThreadingMixIn, HTTPServer):
    daemon_threads = True
    allow_reuse_address = True


class UrlQueueService:
    def __init__(self, db_path: str) -> None:
        self.db_path = db_path
        self.conn = open_db(db_path)
        self.lock = threading.Lock()

    def process(self, payload: dict[str, Any]) -> dict[str, Any]:
        raw_url = str(payload.get("url", "")).strip()
        url = raw_url
        title = str(payload.get("title", ""))
        source = str(payload.get("source", ""))
        captured_at = str(payload.get("captured_at") or utc_now_iso())
        normalized_url = normalize_url(url)

        if not url:
            return {"error": "missing_url"}
        if not validate_url(normalized_url):
            return {"error": "invalid_url"}

        now = utc_now_iso()
        with self.lock:
            try:
                cur = self.conn.execute(
                    """
                    INSERT INTO urlq_queue (
                        url, normalized_url, title, source,
                        created_at, updated_at, status, attempts,
                        last_error, next_attempt_at
                    )
                    VALUES (?, ?, ?, ?, ?, ?, 'queued', 0, NULL, NULL)
                    """,
                    (url, normalized_url, title, source, captured_at, now),
                )
                item_id = cur.lastrowid
                status = "queued"
            except sqlite3.IntegrityError:
                row = self.conn.execute(
                    """
                    SELECT id, status
                    FROM urlq_queue
                    WHERE normalized_url = ?
                    """,
                    (normalized_url,),
                ).fetchone()
                if not row:
                    return {"error": "duplicate_url"}
                item_id, status = row
                self.conn.execute(
                    """
                    UPDATE urlq_queue
                    SET updated_at = ?
                    WHERE id = ?
                    """,
                    (now, item_id),
                )
            self.conn.commit()

        return {"id": item_id, "status": status}


class UrlQueueHandler(BaseHTTPRequestHandler):
    server: "UrlQueueHTTPServer"

    def do_POST(self) -> None:
        if self.path not in ("/ingest", "/ingest/"):
            self.send_json(404, {"error": "not_found"})
            self.server.log(f"POST {self.path} 404")
            return

        if not self.server.is_authorized(self.headers):
            self.send_json(401, {"error": "unauthorized"})
            self.server.log("POST /ingest 401")
            return

        length_header = self.headers.get("Content-Length")
        if not length_header:
            self.send_json(411, {"error": "missing_content_length"})
            self.server.log("POST /ingest 411")
            return

        try:
            length = int(length_header)
        except ValueError:
            self.send_json(400, {"error": "invalid_content_length"})
            self.server.log("POST /ingest 400 invalid_content_length")
            return

        raw = self.rfile.read(length)
        try:
            payload = json.loads(raw.decode("utf-8"))
        except json.JSONDecodeError:
            self.send_json(400, {"error": "invalid_json"})
            self.server.log("POST /ingest 400 invalid_json")
            return

        if not isinstance(payload, dict):
            self.send_json(400, {"error": "invalid_payload"})
            self.server.log("POST /ingest 400 invalid_payload")
            return

        response = self.server.service.process(payload)
        status = 200 if "error" not in response else 400
        self.send_json(status, response)
        url_value = payload.get("url")
        url = str(url_value) if isinstance(url_value, str) else ""
        suffix = f" url={url}" if url else ""
        self.server.log(f"POST /ingest {status}{suffix}")

    def do_OPTIONS(self) -> None:
        self.send_response(204)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def send_json(self, status: int, payload: dict[str, Any]) -> None:
        encoded = json.dumps(payload).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(encoded)))
        self.end_headers()
        self.wfile.write(encoded)

    def log_message(self, format: str, *args: Any) -> None:
        return


class UrlQueueHTTPServer(ThreadedHTTPServer):
    def __init__(
        self,
        server_address: tuple[str, int],
        service: UrlQueueService,
        token: str,
        log_enabled: bool,
    ) -> None:
        super().__init__(server_address, UrlQueueHandler)
        self.service = service
        self.token = token
        self.log_enabled = log_enabled

    def is_authorized(self, headers: Any) -> bool:
        if not self.token:
            return True
        auth = headers.get("Authorization", "")
        if auth.startswith("Bearer "):
            return auth[len("Bearer ") :].strip() == self.token
        return headers.get("X-Urlq-Token", "") == self.token

    def log(self, message: str) -> None:
        if self.log_enabled:
            print(message, flush=True)


def main() -> int:
    host = os.environ.get("URLQ_HTTP_HOST", DEFAULT_HTTP_HOST)
    port = env_int("URLQ_HTTP_PORT", DEFAULT_HTTP_PORT)
    token = os.environ.get("URLQ_TOKEN", "").strip()
    log_enabled = env_flag("URLQ_LOG", False)
    db_path = env_path("URLQ_DB", DEFAULT_DB)

    service = UrlQueueService(db_path)
    server = UrlQueueHTTPServer((host, port), service, token, log_enabled)
    print(f"listening on http://{host}:{port}/ingest")
    server.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
