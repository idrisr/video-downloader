# Architecture Spec: Browser-to-yt-dlp (Minimal)

## 1) Problem Statement
Avoid manual copy/paste of URLs by sending the current tab directly to a local
service that runs yt-dlp immediately.

## 2) Goals
- One click to send the active URL.
- Minimal moving parts: a single local HTTP service.
- Local-only, no external dependencies beyond yt-dlp.

## 3) Non-goals
- Durable queueing or retries.
- Multi-user or remote deployments.
- Status dashboards or job history.

## 4) User Experience (Happy Path)
1. User clicks the browser toolbar button.
2. Extension POSTs the URL to `http://127.0.0.1:17845/ingest`.
3. Server runs `yt-dlp --cookies-from-browser firefox <url>` immediately.
4. User sees output in the service logs.

## 5) System Overview
Two components:
- Browser extension (capture)
- Local HTTP ingest service (runs yt-dlp)

## 6) HTTP API
- Endpoint: `POST /ingest`
- Request:
  ```json
  { "url": "https://www.youtube.com/watch?v=abc123" }
  ```
- Response:
  - `200` on success
  - `400` on invalid URL
  - `500` on yt-dlp failure

## 7) Security Considerations
- Bind to `127.0.0.1` only.
- Allowlist YouTube domains only.

## 8) Deployment Steps (Local)
1. Install the extension (dev mode or packaged).
2. Start the server (`nix run .#urlq-server` or Home Manager module).
3. Configure the extension to target the local endpoint.
