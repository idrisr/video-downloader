# Extension Signing Workflow

Firefox Stable requires Mozilla-signed add-ons for permanent installation.
Signing is done by Mozilla's AMO service, not locally, so it cannot be part
of a pure Nix build.

## 1) Build the unsigned extension (Nix)

```
nix build .#browser-extension
```

The build output is in `./result/`.

If you need an XPI bundle directly from Nix:

```
nix build .#browser-extension-xpi
```

The XPI is in `./result/`.

## 2) Sign via AMO (outside Nix)

This step requires network access and AMO API credentials.

```
web-ext sign \
  --channel=unlisted \
  --source-dir ./result \
  --api-key "$AMO_KEY" \
  --api-secret "$AMO_SECRET"
```

The signed XPI is downloaded into `web-ext-artifacts/`.

## 3) Treat the signed XPI as a fixed artifact

Option A: commit the signed XPI to your config repo and reference it directly.

Option B: host it and fetch with a fixed hash (FOD):

```
src = pkgs.fetchurl {
  url = "https://example.com/urlq-capture-0.1.0-signed.xpi";
  sha256 = "sha256-...";
};
```

## 4) Install via Home Manager

```
{ pkgs, ... }:
let
  urlqExtension = pkgs.buildFirefoxXpiAddon {
    pname = "urlq-capture";
    version = "0.1.0";
    addonId = "urlq@idrisraja.com";
    src = ./urlq-capture-signed.xpi;
  };
in {
  programs.firefox.enable = true;
  programs.firefox.profiles.default.extensions = [ urlqExtension ];
}
```

Home Manager will symlink the signed XPI into the Firefox profile so it loads
on startup and persists across rebuilds.
