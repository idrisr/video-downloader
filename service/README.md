# URL Queue Local Service

## Overview
This provides:
- `urlq_server.py`: Unix socket ingest service writing to SQLite.
- `urlq_native_host.py`: Native messaging host that forwards payloads to the socket.

## Socket + DB paths
- Socket: `~/.local/share/urlqueue.sock` (override with `URLQ_SOCKET`)
- DB: `~/.local/share/urlqueue/queue.db` (override with `URLQ_DB`)

## Run the server
```sh
python3 /home/hippoid/fun/video-downloader/service/urlq_server.py
```

## Register the native messaging host (Firefox)
The extension uses a fixed Firefox ID: `urlq@local`.
The manifest is built by Nix so the host path is injected as a store path.
```sh
mkdir -p ~/.mozilla/native-messaging-hosts
nix build /home/hippoid/fun/video-downloader#urlq-native-host-manifest \
  -o ~/.mozilla/native-messaging-hosts/com.local.urlqueue.json
```

## Test native mode
1. Start the server.
2. In the extension options, switch Capture mode to "Native host".
3. Click the toolbar icon; a row should appear in the SQLite DB.

## systemd (user)
```sh
systemctl --user daemon-reload
systemctl --user enable --now urlq-ingest.service
```

## Inspect the queue
```sh
sqlite3 ~/.local/share/urlqueue/queue.db "select id, url, status, captured_at from items order by id desc limit 10;"
```
