# URL Queue Capture (Browser Extension)

## What it does
Captures the current tab URL. In clipboard mode, it copies the URL to your
clipboard. In local API mode (default), it sends a JSON payload to a localhost
HTTP endpoint.

## Prerequisites
- Nix (flake-enabled)
- Local HTTP ingest service running

## Build
```sh
nix build .#browser-extension
```

The extension assets are in `./result/dist` after the build.

## Install (Firefox)
1. Build the extension (see above).
2. Open `about:debugging`.
3. Click "This Firefox".
4. Click "Load Temporary Add-on".
5. Select the `result/manifest.json` file from the Nix build output.

Note: This extension is Firefox-only and uses MV2 (background page).

## Use
- Click the extension toolbar button, or
- Use the keyboard shortcut (default: Alt+Shift+U)

The badge shows `OK` on success or `ERR` on failure.

## Clipboard Mode
Open the extension options and set Capture mode to "Clipboard". When you click
the button or use the shortcut, the active tab URL is copied to your clipboard.

Notes:
- Some pages (like `chrome://` or extension pages) cannot be scripted, so
  clipboard writes will fail there.

## Local API Mode
The extension calls the configured HTTP endpoint (default:
`http://127.0.0.1:17845/ingest`) with a JSON payload:
```json
{
  "url": "https://example.com/watch?v=123",
  "title": "Example Title",
  "source": "browser-extension",
  "captured_at": "2026-01-28T12:34:56Z"
}
```
If you configure an auth token, it is sent in the `Authorization: Bearer <token>`
header.
