import json
import os
import socket

DEFAULT_SOCKET = os.path.expanduser("~/.local/share/urlqueue.sock")


def env_path(key: str, fallback: str) -> str:
    value = os.environ.get(key)
    return os.path.expanduser(value) if value else fallback


def main() -> None:
    socket_path = env_path("URLQ_SOCKET", DEFAULT_SOCKET)
    os.makedirs(os.path.dirname(socket_path), exist_ok=True)
    try:
        os.remove(socket_path)
    except FileNotFoundError:
        pass

    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as server:
        server.bind(socket_path)
        server.listen(1)
        os.chmod(socket_path, 0o600)
        print(f"listening on {socket_path}")
        while True:
            conn, _ = server.accept()
            with conn:
                data = conn.recv(4096)
                if not data:
                    continue
                text = data.decode("utf-8", errors="replace").strip()
                print(f"received: {text}")
                conn.sendall((json.dumps({"status": "ok"}) + "\n").encode("utf-8"))


if __name__ == "__main__":
    main()
