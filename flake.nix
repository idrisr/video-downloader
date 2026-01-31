{
  description = "URL Queue Capture browser extension";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/25.11";
  };

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
    in
    {
      packages.${system} = rec {
        urlq-server = pkgs.writeShellApplication {
          name = "urlq-server";
          runtimeInputs = [ pkgs.python3 ];
          text = ''
            export URLQ_SCHEMA=${./service/schema.sql}
            exec ${pkgs.python3}/bin/python3 ${./service/urlq_server.py} "$@"
          '';
        };

        urlq-server-logged = pkgs.writeShellApplication {
          name = "urlq-server-logged";
          text = ''
            URLQ_LOG=1 exec ${pkgs.lib.getExe urlq-server} "$@"
          '';
        };

        urlq-query = pkgs.writeShellApplication {
          name = "urlq-query";
          runtimeInputs = [ pkgs.sqlite ];
          text = ''
            db_path="''${URLQ_DB:-$HOME/.local/share/urlqueue/queue.db}"
            if [ "$#" -gt 0 ]; then
              exec sqlite3 -header -column "$db_path" "$@"
            fi
            exec sqlite3 -header -column "$db_path" \
              "SELECT id, status, created_at, url FROM urlq_queue ORDER BY id DESC LIMIT 50;"
          '';
        };

        browser-extension = pkgs.buildNpmPackage {
          pname = "url-queue-capture-extension";
          version = "0.1.0";

          src = pkgs.lib.cleanSourceWith {
            src = ./browser-extension;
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
            mkdir -p $out
            cp -r dist $out/dist
            cp manifest.json $out/manifest.json
            cp background.html $out/background.html
            cp options.html $out/options.html
            cp README.md $out/README.md
            runHook postInstall
          '';
        };

        default = browser-extension;
      };

      apps.${system} = rec {
        default = urlq-server-logged;

        urlq-server = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-server}";
        };

        urlq-server-logged = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-server-logged}";
        };

        urlq-query = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-query}";
        };
      };
    };
}
