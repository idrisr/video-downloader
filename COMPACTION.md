Progress summary:
- Simplified to a single local HTTP service: `/ingest` immediately launches yt-dlp (now in Haskell/Servant).
- Removed SQLite queue, worker, timers, and all URLQ_* env config (fixed host/port and fixed yt-dlp command).
- Server now uses Haskell/Servant and always logs requests + yt-dlp spawn.
- Token auth removed; extension no longer stores/sends tokens.

Nix/flake changes:
- Packages now include only `urlq-server` (Haskell/Servant + yt-dlp) and `browser-extension`.
- Apps only expose `urlq-server` (default app).
- Home Manager module now only enables the ingest service; no worker/db/token options.
- NixOS test stubs yt-dlp by putting a `yt-dlp` script first in PATH for the user service.

Files edited:
- `service/app/Main.hs` + `service/urlq-server.cabal` (Servant server, immediate yt-dlp spawn, fixed config, always logging).
- `modules/home-manager.nix` (single service, minimal options).
- `flake.nix` (drop worker/query/logged app, update test for PATH stub).
- `browser-extension/src/options.ts`, `browser-extension/src/background.ts`, `browser-extension/options.html`, `browser-extension/README.md` (remove token UI/logic).
- `service/README.md` and `ARCH_SPEC.md` (updated minimal model).

Removed files:
- `service/urlq_worker.py`
- `service/schema.sql`
- `systemd/user/urlq-worker.service`
- `systemd/user/urlq-worker.timer`

Current state:
- Endpoint: `http://127.0.0.1:17845/ingest` (no token).
- Command run: `yt-dlp --cookies-from-browser firefox <url>`.
