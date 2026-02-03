# Repository Guidelines

## Project Structure & Module Organization
- `browser-extension/`: Firefox MV2 extension (TypeScript) that captures tab URLs and sends them to a local endpoint.
- `service/`: Haskell ingest server (`UrlqServer.hs`, `Main.hs`) plus tests (`service/test/Main.hs`).
- `modules/`: Home Manager module for user services (`modules/home-manager.nix`).
- `scripts/`: Helper scripts (e.g., `transcribe_parallel.sh`) and Nix packaging.
- `tests/`: NixOS integration test definitions (`tests/urlq.nix`).
- `doc/`: LaTeX documentation sources.

## Build, Test, and Development Commands
- `nix build .#browser-extension`: Build the browser extension; output appears under `./result/`.
- `nix build .#urlq-server`: Build the Haskell ingest service binary.
- `nix run .#urlq-server`: Run the ingest server locally on `127.0.0.1:17845`.
- `nix flake check`: Run Nix checks (builds + NixOS tests).

## Coding Style & Naming Conventions
- TypeScript uses 2-space indentation; follow existing camelCase for functions and PascalCase for types.
- Haskell uses 4-space indentation; keep pure helper functions small and named descriptively.
- Nix files use 2-space indentation; prefer existing patterns in `modules/` and `flake.nix`.
- No formatter is enforced; keep changes consistent with surrounding code.

## Testing Guidelines
- Unit and property tests live in `service/test/Main.hs` using Tasty + HUnit + QuickCheck.
- NixOS integration tests are defined in `tests/urlq.nix` and run via `nix flake check`.
- When touching URL validation or ingest behavior, add or update tests in `service/test/Main.hs`.
- On every change, especially a change to a nix file, make sure it builds with
  `nix flake check`.

## Commit & Pull Request Guidelines
- Commit history uses short, imperative summaries (e.g., "Fix transcribe path triggering").
- Keep commits focused and scoped to a single change when possible.
- PRs should include: a brief summary, testing notes (commands run), and any user-facing behavior changes.

## Configuration & Security Notes
- The ingest service is intended to bind to `127.0.0.1` only; avoid exposing it externally.
- URL validation is YouTube-only; maintain the allowlist logic in both extension and server.
