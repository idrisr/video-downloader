#!/usr/bin/env python3

import json
import os
import socket
import struct
import sys


DEFAULT_SOCKET = os.path.expanduser("~/.local/share/urlqueue.sock")


def env_path(key: str, fallback: str) -> str:
    value = os.environ.get(key)
    return os.path.expanduser(value) if value else fallback


def read_message() -> dict | None:
    raw_len = sys.stdin.buffer.read(4)
    if not raw_len:
        return None
    msg_len = struct.unpack("<I", raw_len)[0]
    data = sys.stdin.buffer.read(msg_len)
    return json.loads(data.decode("utf-8"))


def send_message(payload: dict) -> None:
    encoded = json.dumps(payload).encode("utf-8")
    sys.stdout.buffer.write(struct.pack("<I", len(encoded)))
    sys.stdout.buffer.write(encoded)
    sys.stdout.buffer.flush()


def send_to_socket(socket_path: str, payload: dict) -> dict:
    message = json.dumps({"type": "ingest", "payload": payload}) + "\n"
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.connect(socket_path)
        sock.sendall(message.encode("utf-8"))
        data = b""
        while True:
            chunk = sock.recv(4096)
            if not chunk:
                break
            data += chunk
            if b"\n" in chunk:
                break
    response_line = data.split(b"\n", 1)[0]
    return json.loads(response_line.decode("utf-8"))


def main() -> int:
    socket_path = env_path("URLQ_SOCKET", DEFAULT_SOCKET)
    while True:
        msg = read_message()
        if msg is None:
            break
        try:
            response = send_to_socket(socket_path, msg)
        except Exception as exc:
            response = {"error": "socket_error", "message": str(exc)}
        send_message(response)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
