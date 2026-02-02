here is the problem. i want to fix my problem of having to copy/paste urls from
the browser to a file, and then feeding the filepath to a progrem for batch
processing.

arhictect a solution.  consider elements such as browser plugins, systemd
services, endspoings, etc.

## Nix build
- `nix build .#browser-extension`
- `nix build .#urlq-server`

## Nix tests
- `nix flake check`
