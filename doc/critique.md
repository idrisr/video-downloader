# Critique: URL Queue Capture Codebase

## Findings

### High
- `service/urlq_native_host.py:1` uses a Nix-store pinned shebang. This will break after GC or on other machines. Use `/usr/bin/env python3` or a stable wrapper script and point the native host manifest at that wrapper.
- `com.local.urlqueue.json:4`, `service/com.local.urlqueue.json:4`, `systemd/user/urlq-ingest.service:7` hard-code `/home/hippoid/...`. Any repo move or user change breaks native host and systemd. Firefox native host manifests do not expand `~`, so paths must be absolute and stable.
- `systemd/user/urlq-ingest.service:7` relies on `/usr/bin/env python3` in systemd PATH, which is often missing on Nix systems. The service can fail even if it works in an interactive shell.

### Medium
- `flake.nix:49-78` only Nix-builds the browser extension. The native host and server are executed directly from the repo, so runtime is not actually Nix-pinned.
- `service/urlq_native_host.py:51` relies on `URLQ_SOCKET`, but Firefox does not pass your shell environment to native messaging. Any socket override must be set in a wrapper or hard-coded in the host.
- `service/urlq_native_host.py:18-23` reads a single chunk of the message body. Large payloads could be truncated; should loop until `msg_len` bytes are read.
- `service/urlq_socket_echo.py:24-29` reads only one 4k chunk. Larger payloads will be cut off.

### Low
- `browser-extension/manifest.json:2` MV2 background page is OK for Firefox, but is a portability risk for Chrome long-term.
- `browser-extension/src/background.ts:118-123` captures `secret`, but the server does not validate it. It is currently a no-op.
