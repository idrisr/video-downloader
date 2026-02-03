{ config, lib, pkgs, ... }@args:
let
  cfg = config.services.urlq;
  urlq = args.urlq or null;
  defaultServer =
    if urlq != null
    then urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server
    else pkgs.haskellPackages.callPackage ../service/default.nix { };
  serverPkg = if cfg.serverPackage != null then cfg.serverPackage else defaultServer;
  requirePkg = pkg: pkg != null;
  missingMsg = "Set services.urlq.serverPackage or pass urlq via extraSpecialArgs.";
  inherit (lib) mkEnableOption mkIf mkOption types;
  defaultTranscribe =
    if urlq != null
    then urlq.packages.${pkgs.stdenv.hostPlatform.system}.transcribe-parallel
    else
      pkgs.callPackage ../scripts/transcribe-parallel.nix { };
  transcribePkg =
    if cfg.transcribe.scriptPackage != null
    then cfg.transcribe.scriptPackage
    else defaultTranscribe;

  ingestScript = pkgs.writeShellScript "urlq-ingest" ''
    exec ${lib.getExe serverPkg}
  '';

  ingestService = {
    Unit = {
      Description = "URL Queue Ingest Service";
      After = [ "network.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = ingestScript;
      Restart = "on-failure";
    };
    Install = { WantedBy = [ "default.target" ]; };
  };

  transcribeService = {
    Unit = {
      Description = "Transcribe new SRT files";
    };
    Service = {
      Type = "oneshot";
      WorkingDirectory = cfg.transcribe.watchDir;
      ExecStart = lib.getExe transcribePkg;
    };
  };

  transcribePath = {
    Unit = {
      Description = "Watch for new SRT files";
    };
    Path = {
      PathExistsGlob = "${cfg.transcribe.watchDir}/*.srt";
      Unit = "transcribe-srt.service";
    };
    Install = { WantedBy = [ "default.target" ]; };
  };

in
{
  options.services.urlq = {
    enable = mkEnableOption "URL queue services";
    serverPackage = mkOption {
      type = types.nullOr types.package;
      default = null;
      description = "Override package for urlq-server.";
    };
    transcribe = {
      enable = mkEnableOption "SRT transcription path service";
      watchDir = mkOption {
        type = types.str;
        default = "%h/Downloads";
        description = "Directory to watch for .srt files.";
      };
      scriptPackage = mkOption {
        type = types.nullOr types.package;
        default = null;
        description = "Override package for transcribe-parallel.";
      };
    };
  };

  config = lib.mkMerge [
    (mkIf cfg.enable {
      assertions = [
        { assertion = requirePkg serverPkg; message = missingMsg; }
      ];

      systemd.user.services.urlq-ingest = ingestService;
    })
    (mkIf cfg.transcribe.enable {
      assertions = [
        { assertion = requirePkg transcribePkg; message = "Set services.urlq.transcribe.scriptPackage or pass urlq via extraSpecialArgs."; }
      ];

      systemd.user.services.transcribe-srt = transcribeService;
      systemd.user.paths.transcribe-srt = transcribePath;
    })
  ];
}
