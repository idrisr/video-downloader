# URL Queue Capture (Browser Extension)

## What it does
Captures the current tab URL. In clipboard mode (default), it copies the URL to
your clipboard. In native host mode, it sends a JSON payload to a local native
messaging host, which forwards it to the Unix socket ingest service.

## Prerequisites
- Node.js 18+ with npm
- TypeScript toolchain (`npm install` will install it locally)
- Native messaging host installed and registered with your browser

## Build
```sh
cd browser-extension
npm install
npm run build
```

This compiles TypeScript into `dist/` for the extension to load.

## Install (Firefox)
1. Build the extension (see above).
2. Open `about:debugging`.
3. Click "This Firefox".
4. Click "Load Temporary Add-on".
5. Select the `browser-extension/manifest.json` file.

Note: This extension is Firefox-only and uses MV2 (background page).

## Use
- Click the extension toolbar button, or
- Use the keyboard shortcut (default: Alt+Shift+U)

The badge shows `OK` on success or `ERR` on failure.

## Clipboard Mode (Default)
Open the extension options and set Capture mode to "Clipboard". When you click
the button or use the shortcut, the active tab URL is copied to your clipboard.

Notes:
- Some pages (like `chrome://` or extension pages) cannot be scripted, so
  clipboard writes will fail there.

## Native Messaging Host
The extension calls `chrome.runtime.sendNativeMessage` with a JSON payload:
```json
{
  "url": "https://example.com/watch?v=123",
  "title": "Example Title",
  "source": "browser-extension",
  "captured_at": "2026-01-28T12:34:56Z",
  "secret": "optional-shared-secret"
}
```

The host name must match the registered native messaging host manifest.
