{ buildNpmPackage, lib }:
buildNpmPackage {
  pname = "url-queue-capture-extension";
  version = "0.1.0";

  src = lib.cleanSourceWith {
    src = ../browser-extension;
    filter = path: type:
      let
        name = builtins.baseNameOf path;
      in
        !(name == "node_modules" || name == "result");
  };

  # Update this with the hash Nix prints on first build.
  npmDepsHash = "sha256-L6/Cu/maZ+//HWTWKeHXljFZd4Oz1XFFglV7FdexEXQ=";
  npmFlags = [ "--ignore-scripts" ];
  installPhase = ''
    runHook preInstall
    mkdir --parents $out
    cp --recursive dist $out/dist
    cp manifest.json $out/manifest.json
    cp background.html $out/background.html
    cp options.html $out/options.html
    cp --recursive icons $out/icons
    cp README.md $out/README.md
    runHook postInstall
  '';
}
