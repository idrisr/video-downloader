{
  description = "URL Queue Capture browser extension";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/25.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-25.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      urlqServerHs = pkgs.haskellPackages.callPackage ./service/default.nix { };
      urlqTest = pkgs.testers.nixosTest {
        name = "urlq";
        nodes.machine = { pkgs, ... }: {
          imports = [ home-manager.nixosModules.home-manager ];
          users.users.alice = {
            isNormalUser = true;
            home = "/home/alice";
            extraGroups = [ "wheel" ];
          };
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.extraSpecialArgs = {
            urlq = self;
          };
          home-manager.users.alice = {
            imports = [ self.lib.urlq.homeManagerModule ];
            home.stateVersion = "25.05";
            services.urlq = {
              enable = true;
              serverPackage =
                self.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server;
            };
          };

          environment.systemPackages = [ pkgs.curl ];
        };

        testScript = ''
          machine.succeed("systemctl start home-manager-alice.service")
          machine.succeed("test -e /home/alice/.config/systemd/user/urlq-ingest.service")
          machine.succeed("loginctl enable-linger alice")
          machine.succeed("systemctl start user@1000.service")
          machine.succeed(
            "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
            "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
            "systemctl --user daemon-reload\""
          )
          machine.succeed(
            "cat > /tmp/yt-dlp <<'EOF'\n" +
            "#!/bin/sh\n" +
            "echo yt-dlp stub\n" +
            "exit 0\n" +
            "EOF"
          )
          machine.succeed("chmod 0755 /tmp/yt-dlp")
          machine.succeed(
            "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
            "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
            "systemctl --user set-environment PATH=/tmp:${pkgs.coreutils}/bin:${pkgs.yt-dlp}/bin\""
          )
          machine.succeed(
            "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
            "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
            "systemctl --user restart urlq-ingest.service\""
          )
          machine.wait_for_unit("urlq-ingest.service", user="alice")

          # Reject non-YouTube URL.
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"url\":\"https://example.com/\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 400",
            timeout=30
          )
          # Accept a YouTube URL.
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"url\":\"https://www.youtube.com/watch?v=test\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200",
            timeout=30
          )
          # Accept a batch of YouTube URLs.
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"urls\":[\"https://www.youtube.com/watch?v=test\",\"https://youtu.be/test2\"]}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200",
            timeout=30
          )
          # Accept a YouTube Shorts URL.
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"urls\":[\"https://www.youtube.com/shorts/test3\"]}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200",
            timeout=30
          )
          # Accept mixed batch (valid + invalid).
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"urls\":[\"https://example.com/\",\"https://www.youtube.com/watch?v=test\"]}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200",
            timeout=30
          )
          # Reject non-watch YouTube pages.
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"urls\":[\"https://www.youtube.com/feed/subscriptions\"]}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 400",
            timeout=30
          )
        '';
      };
    in
    {
      lib.urlq = {
        homeManagerModule = import ./modules/home-manager.nix;
      };

      packages.${system} =
        let
          ytDlpPath = pkgs.lib.makeBinPath [ pkgs.yt-dlp ];
        in
        rec {
          urlq-server = pkgs.writeShellScriptBin "urlq-server" ''
            export PATH="$PATH:${ytDlpPath}"
            exec ${urlqServerHs}/bin/urlq-server "$@"
          '';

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
              mkdir --parents $out
              cp --recursive dist $out/dist
              cp manifest.json $out/manifest.json
              cp background.html $out/background.html
              cp options.html $out/options.html
              cp --recursive icons $out/icons
              cp README.md $out/README.md
              runHook postInstall
            '';
          };

          default = browser-extension;
        };

      apps.${system} = rec {
        default = urlq-server;

        urlq-server = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-server}";
          meta = { description = "Run the URL queue ingest server."; };
        };
      };
      checks.${system} = {
        urlq = urlqTest;
        urlq-server = self.packages.${system}.urlq-server;
        browser-extension = self.packages.${system}.browser-extension;
        urlq-server-tests = urlqServerHs.overrideAttrs (_: { doCheck = true; });
      };
    };
}
