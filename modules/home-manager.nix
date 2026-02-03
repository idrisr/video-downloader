{ config, lib, pkgs, ... }:
let
  cfg = config.services.urlq;
  inherit (lib) mkEnableOption mkIf mkOption types;
in
{
  options.services.urlq = {
    enable = mkEnableOption "URL queue services";
    serverPackage = mkOption {
      type = types.package;
      default = pkgs.urlq-server;
      description = "Override package for urlq-server.";
    };
    transcribe = {
      enable = mkEnableOption "SRT transcription path service";
      watchDir = mkOption {
        type = types.str;
        default = "%h/videos";
        description = "Directory to watch for .srt files.";
      };
      scriptPackage = mkOption {
        type = types.package;
        default = pkgs.transcribe-parallel;
        description = "Override package for transcribe-parallel.";
      };
    };
  };

  config = lib.mkMerge [
    (mkIf cfg.enable {
      systemd.user.services.urlq-ingest = {
        Unit = {
          Description = "URL Queue Ingest Service";
          After = [ "network.target" ];
        };
        Service = {
          Type = "simple";
          ExecStart = lib.getExe cfg.serverPackage;
          Restart = "on-failure";
        };
        Install = { WantedBy = [ "default.target" ]; };
      };
    })
    (mkIf cfg.transcribe.enable {
      systemd.user.services.transcribe-srt = {
        Unit = {
          Description = "Transcribe new SRT files";
        };
        Service = {
          Type = "oneshot";
          WorkingDirectory = cfg.transcribe.watchDir;
          ExecStart = lib.getExe cfg.transcribe.scriptPackage;
        };
      };
      systemd.user.paths.transcribe-srt = {
        Unit = {
          Description = "Watch for new SRT files";
        };
        Path = {
          PathChanged = cfg.transcribe.watchDir;
          Unit = "transcribe-srt.service";
        };
        Install = { WantedBy = [ "default.target" ]; };
      };
    })
  ];
}
