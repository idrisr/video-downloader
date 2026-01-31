#!/usr/bin/env python3
import os
import shlex
import sqlite3
import subprocess
import sys
from datetime import datetime, timezone
from typing import Any

DEFAULT_DB = os.path.expanduser("~/.local/share/urlqueue/queue.db")
DEFAULT_COMMAND = "yt-dlp --cookies-from-browser firefox {url}"


def env_path(key: str, fallback: str) -> str:
    value = os.environ.get(key)
    return os.path.expanduser(value) if value else fallback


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
    conn.row_factory = sqlite3.Row
    schema_path = os.environ.get("URLQ_SCHEMA") or os.path.join(
        os.path.dirname(__file__),
        "schema.sql",
    )
    with open(schema_path, "r", encoding="utf-8") as handle:
        conn.executescript(handle.read())
    conn.commit()
    return conn


def claim_next(conn: sqlite3.Connection, now_iso: str) -> dict[str, Any] | None:
    try:
        conn.execute("BEGIN IMMEDIATE")
        row = conn.execute(
            """
            SELECT id, url, attempts
            FROM urlq_queue
            WHERE status = 'queued'
            ORDER BY created_at ASC
            LIMIT 1
            """,
        ).fetchone()
        if not row:
            conn.execute("COMMIT")
            return None
        attempts = int(row["attempts"]) + 1
        conn.execute(
            """
            UPDATE urlq_queue
            SET status = 'processing',
                attempts = ?,
                updated_at = ?
            WHERE id = ?
            """,
            (attempts, now_iso, row["id"]),
        )
        conn.execute("COMMIT")
        return {"id": row["id"], "url": row["url"], "attempts": attempts}
    except sqlite3.Error:
        conn.execute("ROLLBACK")
        raise


def finish_item(
    conn: sqlite3.Connection,
    item_id: int,
    status: str,
    error: str | None,
) -> None:
    conn.execute(
        """
        UPDATE urlq_queue
        SET status = ?,
            updated_at = ?,
            last_error = ?,
            next_attempt_at = ?
        WHERE id = ?
        """,
        (status, utc_now_iso(), error, None, item_id),
    )
    conn.commit()


def truncate(text: str, limit: int = 2000) -> str:
    if len(text) <= limit:
        return text
    return text[: limit - 3] + "..."


def build_command(command: str, url: str) -> list[str]:
    if "{url}" in command:
        command = command.replace("{url}", url)
        return shlex.split(command)
    return shlex.split(command) + [url]


def run_command(command: str, url: str) -> None:
    args = build_command(command, url)
    result = subprocess.run(args, capture_output=True, text=True, check=False)
    if result.stdout:
        print(result.stdout, end="")
    if result.stderr:
        print(result.stderr, end="", file=sys.stderr)
    if result.returncode != 0:
        raise RuntimeError(f"command failed (exit {result.returncode})")


def worker_loop(
    conn: sqlite3.Connection,
    command: str,
    log_enabled: bool,
) -> int:
    while True:
        now_iso = utc_now_iso()
        item = claim_next(conn, now_iso)
        if not item:
            return 0

        item_id = int(item["id"])
        url = str(item["url"])
        attempts = int(item["attempts"])
        if log_enabled:
            print(f"processing id={item_id} attempts={attempts} url={url}", flush=True)

        try:
            run_command(command, url)
            finish_item(conn, item_id, "done", None)
            if log_enabled:
                print(f"done id={item_id}", flush=True)
        except Exception as exc:
            error = truncate(str(exc))
            finish_item(conn, item_id, "failed", error)
            if log_enabled:
                print(f"failed id={item_id} error={error}", flush=True)


def main() -> int:
    db_path = env_path("URLQ_DB", DEFAULT_DB)
    command = os.environ.get("URLQ_COMMAND") or DEFAULT_COMMAND
    log_enabled = env_flag("URLQ_LOG", False)

    conn = open_db(db_path)
    return worker_loop(conn, command=command, log_enabled=log_enabled)


if __name__ == "__main__":
    raise SystemExit(main())
