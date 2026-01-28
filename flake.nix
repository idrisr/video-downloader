{
  description = "URL Queue Capture browser extension";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/25.11";
  };

  outputs = { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f system);
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
          cleanSrc = pkgs.lib.cleanSourceWith {
            src = ./browser-extension;
            filter = path: type:
              let
                name = builtins.baseNameOf path;
              in
              !(name == "node_modules" || name == "result");
          };
        in
        {
          browser-extension = pkgs.buildNpmPackage {
            pname = "url-queue-capture-extension";
            version = "0.1.0";
            src = cleanSrc;
            # Update this with the hash Nix prints on first build.
            npmDepsHash = "sha256-L6/Cu/maZ+//HWTWKeHXljFZd4Oz1XFFglV7FdexEXQ=";
            npmFlags = [ "--ignore-scripts" ];
            installPhase = ''
              runHook preInstall
              mkdir -p $out
              cp -r dist $out/dist
              cp manifest.json $out/manifest.json
              cp background.html $out/background.html
              cp options.html $out/options.html
              cp README.md $out/README.md
              runHook postInstall
            '';
          };
          default = self.packages.${system}.browser-extension;
        });

      devShells = forAllSystems (system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.nodejs_20
              pkgs.nodePackages.typescript
            ];
          };
        });
    };
}
