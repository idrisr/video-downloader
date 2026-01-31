# Architecture Spec: Browser-to-Batch URL Capture

## 1) Problem Statement
I want to avoid manual copy/paste of URLs from the browser into a file, then
passing that file to a batch program. The solution should capture URLs
directly from the browser and feed them to a local batch processor.

## 2) Goals
- Zero-copy capture: one click or hotkey to enqueue the current page URL.
- Reliable local queue that survives reboots.
- Minimal user friction for daily use.
- Extensible for future integrations (mobile, other browsers, CLI).

## 3) Non-goals
- Cloud-first multi-user deployment.
- Full web crawler or site archiving.
- UI-heavy desktop app.

## 4) User Experience (Happy Path)
1. User clicks a browser toolbar button or presses a hotkey.
2. URL is sent to a local endpoint.
3. Local service appends the URL to a durable queue.
4. Worker picks it up and runs the batch processor.
5. User can view status in a simple local dashboard or CLI.

## 5) System Overview
The system is composed of four primary parts:
- Browser extension (capture)
- Local HTTP ingest service (queue insert)
- Durable queue + state store (persistence)
- Worker process (batch execution)

## 6) Component Details

### 6.1 Browser Extension
- Minimal MV2/MV3 extension (Firefox/Chromium).
- Toolbar button + optional keyboard shortcut.
- Captures the active tab URL and title.
- Sends JSON payload to a localhost HTTP endpoint.
- Handles errors (no local service running) with a user-facing notification.

### 6.2 Local HTTP Ingest Service
- Lightweight local daemon listening on `127.0.0.1:<port>` (default `17845`).
- Accepts JSON body:
  ```json
  {
    "url": "https://example.com/watch?v=123",
    "title": "Example Title",
    "source": "chrome-extension",
    "captured_at": "2026-01-28T12:34:56Z"
  }
  ```
- Normalizes and validates URLs.
- Inserts into queue store and returns a request id.

### 6.3 Queue + State Store
- SQLite database stored in user home (e.g., `~/.local/share/url-queue.db`).
- Tables:
  - `items(id, url, title, source, captured_at, status, attempts, last_error)`
  - `events(id, item_id, ts, type, message)`
- Status values: `queued`, `in_progress`, `done`, `failed`, `canceled`.
- Supports idempotency by unique index on normalized url + day bucket if desired.

### 6.4 Worker / Batch Processor
- Background service that polls the queue (or uses DB triggers).
- Runs user-defined command on each URL, e.g.:
  ```sh
  video-downloader --url "$URL"
  ```
- Captures stdout/stderr and writes to events table and log files.
- Retries with backoff (e.g., 3 attempts, exponential delay).

## 7) Service Management
- systemd user services:
  - `url-ingest.service` (HTTP ingest daemon)
  - `url-worker.service` (queue worker)
- systemd timer optional for periodic cleanup / retry.
- Logs via journald; optional rotating log files for batch output.

## 8) Security Considerations
- Bind HTTP server to `127.0.0.1` only.
- Optional shared token in `Authorization: Bearer <token>`.
- Rate limit per minute to mitigate accidental loops.
- Validate URL scheme (`http`/`https` only by default).
- Optional allowlist/denylist.

## 9) Interfaces

### 9.1 HTTP API
- Endpoint: `POST /ingest`
- Request:
  ```json
  {
    "url": "https://example.com/watch?v=123",
    "title": "Example Title",
    "source": "browser-extension",
    "captured_at": "2026-01-28T12:34:56Z"
  }
  ```
- Response:
  ```json
  { "id": 123, "status": "queued" }
  ```
### 9.2 Local Control Interface (Optional)
- CLI queries the SQLite DB directly for list/retry/cancel.

### 9.3 CLI
- `urlq add <url>`
- `urlq list --status queued`
- `urlq retry <id>`
- `urlq cancel <id>`

## 10) Data Flow
Browser -> Local HTTP ingest -> SQLite queue -> Worker -> Batch program

## 11) Deployment Steps (Local)
1. Install the extension (dev mode or packaged).
2. Install the local service binaries.
3. Run `systemctl --user enable --now url-ingest.service url-worker.service`.
4. Configure the local API endpoint and token in extension options (optional).

## 12) Open Questions
- Which browser(s) to support first (Chrome vs Firefox)?
- Preferred language for the local service (Go, Python, Node)?
- How should the batch processor be configured (config file, env vars)?
- Is a UI dashboard needed, or is CLI enough?

## 13) Next Steps
- Decide implementation language and storage location.
- Scaffold the local service and worker.
- Build a minimal extension for Chrome MV3.
- Wire systemd unit files.
