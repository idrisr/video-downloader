#!/usr/bin/env python3
import json
import os
import sqlite3
import sys
import threading
from datetime import datetime, timezone
from socketserver import ThreadingMixIn, UnixStreamServer, StreamRequestHandler

DEFAULT_SOCKET = os.path.expanduser("~/.local/share/urlqueue.sock")
DEFAULT_DB = os.path.expanduser("~/.local/share/urlqueue/queue.db")


def env_path(key: str, fallback: str) -> str:
    value = os.environ.get(key)
    return os.path.expanduser(value) if value else fallback


def ensure_parent(path: str) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)


def utc_now_iso() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat()


def open_db(db_path: str) -> sqlite3.Connection:
    ensure_parent(db_path)
    conn = sqlite3.connect(db_path, check_same_thread=False)
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS items (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            url TEXT NOT NULL,
            title TEXT,
            source TEXT,
            captured_at TEXT,
            status TEXT NOT NULL,
            attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT
        )

        """
    )
    conn.execute(
        """
        CREATE TABLE IF NOT EXISTS events (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            item_id INTEGER,
            ts TEXT NOT NULL,
            type TEXT NOT NULL,
            message TEXT,
            FOREIGN KEY(item_id) REFERENCES items(id)
        )
        """
    )
    conn.commit()
    return conn


def normalize_url(url: str) -> str:
    return url.strip()


def validate_url(url: str) -> bool:
    return url.startswith("http://") or url.startswith("https://")


class ThreadedUnixServer(ThreadingMixIn, UnixStreamServer):
    daemon_threads = True


class Handler(StreamRequestHandler):
    def handle(self) -> None:
        while True:
            line = self.rfile.readline()
            if not line:
                break
            try:
                payload = json.loads(line.decode("utf-8"))
                response = self.server.process(payload)
            except json.JSONDecodeError:
                response = {"error": "invalid_json"}
            except Exception as exc:
                response = {"error": "server_error", "message": str(exc)}
            self.wfile.write((json.dumps(response) + "\n").encode("utf-8"))
            self.wfile.flush()


class UrlQueueServer:
    def __init__(self, socket_path: str, db_path: str) -> None:
        self.socket_path = socket_path
        self.db_path = db_path
        self.conn = open_db(db_path)
        self.lock = threading.Lock()

    def process(self, payload: dict) -> dict:
        if payload.get("type") != "ingest":
            return {"error": "unsupported_type"}
        data = payload.get("payload") or payload
        url = normalize_url(str(data.get("url", "")))
        title = str(data.get("title", ""))
        source = str(data.get("source", ""))
        captured_at = str(data.get("captured_at") or utc_now_iso())

        if not url:
            return {"error": "missing_url"}
        if not validate_url(url):
            return {"error": "invalid_url"}

        with self.lock:
            cur = self.conn.execute(
                """
                INSERT INTO items (url, title, source, captured_at, status)
                VALUES (?, ?, ?, ?, 'queued')
                """,
                (url, title, source, captured_at),
            )
            item_id = cur.lastrowid
            self.conn.execute(
                "INSERT INTO events (item_id, ts, type, message) VALUES (?, ?, ?, ?)",
                (item_id, utc_now_iso(), "ingest", "queued"),
            )
            self.conn.commit()

        return {"id": item_id, "status": "queued"}

    def serve_forever(self) -> None:
        ensure_parent(self.socket_path)
        if os.path.exists(self.socket_path):
            os.remove(self.socket_path)
        server = ThreadedUnixServer(self.socket_path, Handler)
        server.process = self.process  # type: ignore[attr-defined]
        os.chmod(self.socket_path, 0o600)
        try:
            server.serve_forever()
        finally:
            server.server_close()
            if os.path.exists(self.socket_path):
                os.remove(self.socket_path)


def main() -> int:
    socket_path = env_path("URLQ_SOCKET", DEFAULT_SOCKET)
    db_path = env_path("URLQ_DB", DEFAULT_DB)
    server = UrlQueueServer(socket_path, db_path)
    sys.stdout.write(f"listening on {socket_path}\n")
    sys.stdout.flush()
    server.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
