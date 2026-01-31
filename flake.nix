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
            home.stateVersion = "25.11";
            services.urlq = {
              enable = true;
              enableWorker = false;
              token = "test-token";
              dbPath = "/home/alice/.local/share/urlqueue/queue.db";
              serverPackage =
                self.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server;
              workerPackage =
                self.packages.${pkgs.stdenv.hostPlatform.system}.urlq-worker;
            };
          };

          environment.systemPackages = [ pkgs.curl pkgs.sqlite ];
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
            "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
            "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
            "systemctl --user restart urlq-ingest.service\""
          )
          machine.wait_for_unit("urlq-ingest.service", user="alice")

          # Reject missing token (wait for service readiness).
          machine.wait_until_succeeds(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--data '{\"url\":\"https://www.youtube.com/watch?v=unauth\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 401",
            timeout=30
          )
          # Reject non-YouTube URL even with valid token.
          machine.succeed(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--header 'Authorization: Bearer test-token' " +
            "--data '{\"url\":\"https://example.com/\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 400"
          )
          # DB stays empty after rejected ingest attempts.
          machine.succeed(
            "test \"$(sqlite3 -noheader -batch /home/alice/.local/share/urlqueue/queue.db " +
            "\"select count(*) from urlq_queue;\")\" -eq 0"
          )

          # Accept a YouTube URL.
          machine.succeed(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--header 'Authorization: Bearer test-token' " +
            "--data '{\"url\":\"https://www.youtube.com/watch?v=test\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200"
          )
          # Deduplicate identical URLs.
          machine.succeed(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--header 'Authorization: Bearer test-token' " +
            "--data '{\"url\":\"https://www.youtube.com/watch?v=test\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200"
          )
          # Confirm only one row exists.
          machine.succeed(
            "test \"$(sqlite3 -noheader -batch /home/alice/.local/share/urlqueue/queue.db " +
            "\"select count(*) from urlq_queue;\")\" -eq 1"
          )

          # Worker success path marks item done.
          machine.succeed(
            "su --login alice --command \"URLQ_DB=/home/alice/.local/share/urlqueue/queue.db " +
            "URLQ_COMMAND=${pkgs.coreutils}/bin/true " +
            "${self.packages.${system}.urlq-worker}/bin/urlq-worker\""
          )
          machine.succeed(
            "test \"$(sqlite3 -noheader -batch /home/alice/.local/share/urlqueue/queue.db " +
            "\"select status from urlq_queue order by id desc limit 1;\")\" = done"
          )

          # Worker failure path marks item failed.
          machine.succeed(
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST " +
            "--header 'Content-Type: application/json' " +
            "--header 'Authorization: Bearer test-token' " +
            "--data '{\"url\":\"https://www.youtube.com/watch?v=failure\"}' " +
            "http://127.0.0.1:17845/ingest)\" -eq 200"
          )
          machine.succeed(
            "su --login alice --command \"URLQ_DB=/home/alice/.local/share/urlqueue/queue.db " +
            "URLQ_COMMAND=${pkgs.coreutils}/bin/false " +
            "${self.packages.${system}.urlq-worker}/bin/urlq-worker\""
          )
          machine.succeed(
            "test \"$(sqlite3 -noheader -batch /home/alice/.local/share/urlqueue/queue.db " +
            "\"select status from urlq_queue order by id desc limit 1;\")\" = failed"
          )
        '';
      };
    in
    {
      lib.urlq = {
        homeManagerModule = import ./modules/home-manager.nix;
      };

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

        urlq-worker = pkgs.writeShellApplication {
          name = "urlq-worker";
          runtimeInputs = [ pkgs.python3 pkgs.yt-dlp ];
          text = ''
            export URLQ_SCHEMA=${./service/schema.sql}
            : "''${URLQ_COMMAND:=${pkgs.lib.getExe pkgs.yt-dlp} --cookies-from-browser firefox {url}}"
            exec ${pkgs.python3}/bin/python3 ${./service/urlq_worker.py} "$@"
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
            mkdir --parents $out
            cp --recursive dist $out/dist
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
          meta = { description = "Run the URL queue ingest server."; };
        };

        urlq-server-logged = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-server-logged}";
          meta = { description = "Run the URL queue ingest server with logging."; };
        };

        urlq-worker = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-worker}";
          meta = { description = "Run the URL queue worker."; };
        };

        urlq-query = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-query}";
          meta = { description = "Query the URL queue SQLite database."; };
        };
      };
      checks.${system}.urlq = urlqTest;
    };
}
