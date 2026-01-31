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
        native-host = pkgs.writeShellApplication {
          name = "urlq-native-host";
          runtimeInputs = [ pkgs.python3 ];
          text = ''
            exec ${pkgs.python3}/bin/python3 ${./service/urlq_native_host.py} "$@"
          '';
        };

        native-host-manifest = (pkgs.formats.json { }).generate "com.local.urlqueue.json" {
          name = "com.local.urlqueue";
          description = "URL queue native messaging host";
          path = "${pkgs.lib.getExe native-host}";
          type = "stdio";
          allowed_extensions = [ "urlq@local" ];
        };

        native-host-manifest-install = pkgs.writeShellApplication {
          name = "urlq-install-native-host-manifest";
          runtimeInputs = [ pkgs.coreutils ];
          text = ''
            target_dir="$HOME/.mozilla/native-messaging-hosts"
            target_file="$target_dir/com.local.urlqueue.json"
            install -d "$target_dir"
            install -m 0644 ${native-host-manifest} "$target_file"
            echo "Installed manifest to $target_file"
          '';
        };

        socket-echo = pkgs.writeShellApplication {
          name = "urlq-socket-echo";
          runtimeInputs = [ pkgs.python3 ];
          text = ''
            exec ${pkgs.python3}/bin/python3 ${./service/urlq_socket_echo.py} "$@"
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

        default = native-host-manifest-install;
      };

      apps.${system} = {
        default = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.native-host-manifest-install}";
        };

        socket-echo = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.socket-echo}";
        };
      };
    };
}
