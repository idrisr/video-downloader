# URL Queue Capture

Local-first workflow for sending YouTube URLs from a browser extension to a local ingest service that runs `yt-dlp`.

## Nix Overlay Usage
This flake exports an overlay that provides the repo packages via `pkgs`:
- `pkgs.urlq-server`
- `pkgs.transcribe-parallel`
- `pkgs.browser-extension`

Example (flake consumer):
```nix
{
  inputs.urlq.url = "github:YOUR_ORG/video-downloader";

  outputs = { self, nixpkgs, urlq, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ urlq.overlays.default ];
      };
    in
    {
      packages.${system}.default = pkgs.urlq-server;
    };
}
```

## Home Manager Module
Use the module and rely on the overlay-provided packages:
```nix
{ inputs, ... }:
{
  imports = [ inputs.urlq.homeManagerModules.default ];
  services.urlq.enable = true;
  services.urlq.transcribe.enable = true;
}
```

## Build & Test
- `nix build .#browser-extension`
- `nix build .#urlq-server`
- `nix flake check`
