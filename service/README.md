# URL Queue Local Service

## Overview
This provides:
- `urlq_server.py`: Local HTTP ingest service writing to SQLite.
- `urlq_worker.py`: Queue consumer that runs a command for each URL.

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

## Home Manager module
Import the module and enable the services in your Home Manager configuration:
```nix
{
  imports = [ inputs.urlq.lib.urlq.homeManagerModule ];
  services.urlq = {
    enable = true;
    serverPackage = inputs.urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server;
    workerPackage = inputs.urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-worker;
  };
}
```

## Run the worker
```sh
nix run /home/hippoid/fun/video-downloader#urlq-worker
```
By default it runs:
```
yt-dlp --cookies-from-browser firefox {url}
```

## Inspect the queue
```sh
nix run /home/hippoid/fun/video-downloader#urlq-query
```
