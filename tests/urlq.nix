{ pkgs, self, home-manager }:
pkgs.testers.nixosTest {
  name = "urlq";
  nodes.machine = { pkgs, ... }:
    let
      stubFabric = pkgs.writeShellApplication {
        name = "fabric";
        text = ''
          cat > /dev/null
          echo "summary"
        '';
      };
      stubMdformat = pkgs.writeShellApplication {
        name = "mdformat";
        text = ''
          exit 0
        '';
      };
      stubTranscribe = pkgs.writeShellApplication {
        name = "transcribe-parallel";
        runtimeInputs = [ stubFabric stubMdformat pkgs.coreutils pkgs.findutils ];
        text = builtins.readFile (self + "/scripts/transcribe_parallel.sh");
      };
    in
    {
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
          transcribe = {
            enable = true;
            watchDir = "/home/alice/Downloads";
            scriptPackage = stubTranscribe;
          };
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
      "systemctl --user set-environment PATH=/tmp:/run/current-system/sw/bin:${pkgs.coreutils}/bin:${pkgs.yt-dlp}/bin\""
    )
    machine.succeed(
      "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
      "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
      "systemctl --user restart urlq-ingest.service\""
    )
    machine.wait_for_unit("urlq-ingest.service", user="alice")
    machine.succeed("su --login alice --command \"mkdir -p /home/alice/Downloads\"")
    machine.succeed(
      "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
      "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
      "systemctl --user enable --now transcribe-srt.path\""
    )
    machine.wait_for_unit("transcribe-srt.path", user="alice")

    import json

    def expect_status(payload, status):
        data = json.dumps(payload)
        cmd = (
            "test \"$(curl --silent --output /dev/null --write-out '%{http_code}' --request POST "
            "--header 'Content-Type: application/json' "
            "--data '" + data + "' "
            "http://127.0.0.1:17845/ingest)\" -eq " + str(status)
        )
        machine.wait_until_succeeds(cmd, timeout=30)

    # Reject non-YouTube URL.
    expect_status({"url": "https://example.com/"}, 400)
    # Accept a YouTube URL.
    expect_status({"url": "https://www.youtube.com/watch?v=test"}, 200)
    # Accept a batch of YouTube URLs.
    expect_status(
      {"urls": ["https://www.youtube.com/watch?v=test", "https://youtu.be/test2"]},
      200,
    )
    # Accept a YouTube Shorts URL.
    expect_status({"urls": ["https://www.youtube.com/shorts/test3"]}, 200)
    # Accept mixed batch (valid + invalid).
    expect_status(
      {"urls": ["https://example.com/", "https://www.youtube.com/watch?v=test"]},
      200,
    )
    # Reject non-watch YouTube pages.
    expect_status({"urls": ["https://www.youtube.com/feed/subscriptions"]}, 400)
    # Process SRT and emit summary.
    machine.succeed("su --login alice --command \"echo hello > /home/alice/Downloads/sample.srt\"")
    machine.wait_until_succeeds(
      "test -s /home/alice/Downloads/sample.md",
      timeout=30
    )
    machine.wait_until_succeeds(
      "su --login alice --command \"XDG_RUNTIME_DIR=/run/user/1000 " +
      "DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus " +
      "systemctl --user show -p Result --value transcribe-srt.service | grep -qx success\"",
      timeout=30
    )
  '';
}
