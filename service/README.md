# URL Queue Local Service

## Overview
This provides:
- `urlq-server` (Haskell/Servant): Local HTTP ingest service that immediately runs yt-dlp.

## HTTP settings
- HTTP: `http://127.0.0.1:17845/ingest`
  (fixed to localhost for safety)
- Requests are always logged to stdout/stderr.

## Run the server
```sh
nix run /home/hippoid/fun/video-downloader#urlq-server
```

## Test local API mode
1. Start the server.
2. In the extension options, switch Capture mode to "Local API".
3. Click the toolbar icon; the server should spawn `yt-dlp` immediately.

## Home Manager module
Import the module and enable the services in your Home Manager configuration:
```nix
{
  imports = [ inputs.urlq.lib.urlq.homeManagerModule ];
  services.urlq = {
    enable = true;
    serverPackage = inputs.urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server;
  };
}
```
When `/ingest` is called, the server runs:
```
yt-dlp --cookies-from-browser firefox <url>
```
