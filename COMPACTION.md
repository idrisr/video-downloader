Progress summary:
- Pivoted system from native messaging host to localhost HTTP ingest.
- Updated extension to send HTTP POSTs to `http://127.0.0.1:17845/ingest`, with optional token via `Authorization: Bearer <token>`, and added host permissions for localhost.
- Updated UI: options now use Local API mode (http) with endpoint + token, removed native host fields.
- Server now runs a threaded HTTP server in `service/urlq_server.py` with `/ingest` endpoint, URL validation, SQLite queue. No native host or unix socket usage.
- Added logging toggle via `URLQ_LOG=1` with request logs; added `env_flag`, and logging in handler.
- Added guard in extension to prevent sending non-http(s) URLs.

Nix/flake changes:
- Flake cleaned up: removed native host packages/manifest install and socket-echo. Only packages now are `browser-extension`, `urlq-server`, and `urlq-server-logged`.
- `packages.default = browser-extension`. `apps.default` and `apps.urlq-server` run `urlq-server`. Added `apps.urlq-server-logged` wrapping `URLQ_LOG=1`.
- Systemd unit `systemd/user/urlq-ingest.service` now runs `%h/.nix-profile/bin/urlq-server`.
- Docs updated to Nix-only build/run.

Files edited:
- `browser-extension/src/background.ts` (HTTP fetch, error parsing, http(s) guard).
- `browser-extension/src/options.ts` (mode http/clipboard, endpoint/token).
- `browser-extension/options.html` (local API fields, ids).
- `browser-extension/manifest.json` (remove nativeMessaging; add localhost permissions; update description).
- `browser-extension/README.md` (Nix build instructions, local API mode).
- `browser-extension/package.json` description updated.
- `service/urlq_server.py` (HTTP server, logging).
- `service/README.md` (HTTP settings, Nix run, URLQ_LOG).
- `systemd/user/urlq-ingest.service` (ExecStart uses nix profile).
- `ARCH_SPEC.md` (updated to HTTP model).
- `doc/src/00-main.tex` and `doc/src/glossary.tex` updated for HTTP/local API + Nix build.
- `flake.nix` updated with urlq-server and urlq-server-logged packages/apps, default package/app adjustments.

Removed files (per user request to clean leftover native host stuff):
- `service/urlq_native_host.py`
- `service/urlq_socket_echo.py`
- `service/com.local.urlqueue.json`
- `com.local.urlqueue.json`
- `Justfile`
- `doc/critique.md`

Commands run:
- Various `rg`, `cat`, `sed`. `nix build` earlier failed because `service/urlq_native_host.py` was untracked, but that file is now removed.

User debugging:
- Browser showed ERR due to invalid_url when active tab was about:debugging/moz-extension. After updating extension guard, works on real http(s) pages.

Next likely tasks:
- If user wants, update systemd unit to include `Environment=URLQ_LOG=1` by default.
- Ensure `nix build .#browser-extension` and `nix run .#urlq-server` are the expected commands.
- Possibly remove any remaining references to native host (already cleaned by rg).

Pending:
- After last user request, added `urlq-server-logged` app; user asked to make logging a nix run command; done.

Current state to be aware:
- `apps.default` runs `urlq-server`. `packages.default` builds extension.
- `urlq-server-logged` app runs with logging.
