{ config, lib, pkgs, ... }@args:
let
  cfg = config.services.urlq;
  urlq = args.urlq or null;
  defaultServer =
    if urlq != null then urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server else null;
  serverPkg = if cfg.serverPackage != null then cfg.serverPackage else defaultServer;
  requirePkg = pkg: pkg != null;
  missingMsg = "Set services.urlq.serverPackage or pass urlq via extraSpecialArgs.";
  inherit (lib) mkEnableOption mkIf mkOption types;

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

in
{
  options.services.urlq = {
    enable = mkEnableOption "URL queue services";
    serverPackage = mkOption {
      type = types.nullOr types.package;
      default = null;
      description = "Override package for urlq-server.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      { assertion = requirePkg serverPkg; message = missingMsg; }
    ];

    systemd.user.services.urlq-ingest = ingestService;
  };
}
