# Architecture Spec: Browser-to-yt-dlp (Minimal)

## 1) Problem Statement
Avoid manual copy/paste of URLs by sending open tab URLs to a local service
that filters YouTube video URLs (watch/shorts) and runs yt-dlp in a single
batch.

## 2) Goals
- One click to send all open tab URLs; the server filters to YouTube videos.
- Minimal moving parts: a single local HTTP service.
- Local-only, no external dependencies beyond yt-dlp.

## 3) Non-goals
- Durable queueing or retries.
- Multi-user or remote deployments.
- Status dashboards or job history.

## 4) User Experience (Happy Path)
1. User clicks the browser toolbar button.
2. Extension collects open tab URLs and POSTs them to
   `http://127.0.0.1:17845/ingest`.
3. Server filters YouTube video links (watch/shorts) and runs
   `yt-dlp --cookies-from-browser firefox <url1> <url2> ...` immediately.
4. User sees output in the service logs.

## 5) System Overview
Two components:
- Browser extension (capture)
- Local HTTP ingest service (runs yt-dlp)

## 6) HTTP API
- Endpoint: `POST /ingest`
- Request:
  ```json
  { "urls": ["https://www.youtube.com/watch?v=abc123"] }
  ```
- Legacy request (still accepted):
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
