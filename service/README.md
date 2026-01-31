# URL Queue Local Service

## Overview
This provides:
- `urlq_server.py`: Local HTTP ingest service writing to SQLite.

## HTTP + DB settings
- HTTP: `http://127.0.0.1:17845/ingest` (override with `URLQ_HTTP_HOST` / `URLQ_HTTP_PORT`)
- DB: `~/.local/share/urlqueue/queue.db` (override with `URLQ_DB`)
- Token: set `URLQ_TOKEN` to require `Authorization: Bearer <token>`
- Logging: set `URLQ_LOG=1` to log requests

## Run the server
```sh
nix run /home/hippoid/fun/video-downloader#urlq-server
```

## Test local API mode
1. Start the server.
2. In the extension options, switch Capture mode to "Local API".
3. Click the toolbar icon; a row should appear in the SQLite DB.

## systemd (user)
Install the server into your profile, then enable the unit:
```sh
nix profile install /home/hippoid/fun/video-downloader#urlq-server
```
```sh
systemctl --user daemon-reload
systemctl --user enable --now urlq-ingest.service
```

## Inspect the queue
```sh
sqlite3 ~/.local/share/urlqueue/queue.db "select id, url, status, captured_at from items order by id desc limit 10;"
```
