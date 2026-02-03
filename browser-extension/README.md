# URL Queue Capture (Browser Extension)

## What it does
Captures all open tab URLs, filters YouTube video links (watch/shorts), and
sends the batch to a local HTTP endpoint. The server still validates inputs.
In clipboard mode, it copies the YouTube video URLs (one per line) to your
clipboard.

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

The badge shows the number of YouTube URLs captured on success or `ERR` on failure.

## Clipboard Mode
Open the extension options and set Capture mode to "Clipboard". When you click
the button or use the shortcut, the YouTube video URLs from open tabs are
copied to your clipboard (one per line).

Notes:
- Some pages (like `chrome://` or extension pages) cannot be scripted, so
  clipboard writes will fail there.

## Local API Mode
The extension calls the configured HTTP endpoint (default:
`http://127.0.0.1:17845/ingest`) with a JSON payload:
```json
{
  "urls": ["https://www.youtube.com/watch?v=123"]
}
```
The extension sends a JSON POST to the local endpoint.
