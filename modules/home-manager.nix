{ config, lib, pkgs, ... }@args:
let
  cfg = config.services.urlq;
  urlq = args.urlq or null;
  defaultServer =
    if urlq != null then urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-server else null;
  defaultWorker =
    if urlq != null then urlq.packages.${pkgs.stdenv.hostPlatform.system}.urlq-worker else null;
  serverPkg = if cfg.serverPackage != null then cfg.serverPackage else defaultServer;
  workerPkg = if cfg.workerPackage != null then cfg.workerPackage else defaultWorker;
  requirePkg = pkg: pkg != null;
  missingMsg = "Set services.urlq.serverPackage/workerPackage or pass urlq via extraSpecialArgs.";
  homeDir = config.home.homeDirectory;
  inherit (lib) mkEnableOption mkIf mkOption types optionalString escapeShellArg;

  ingestScript = pkgs.writeShellScript "urlq-ingest" ''
    export URLQ_DB=${escapeShellArg cfg.dbPath}
    export URLQ_HTTP_HOST=${escapeShellArg cfg.httpHost}
    export URLQ_HTTP_PORT=${escapeShellArg (toString cfg.httpPort)}
    ${optionalString (cfg.token != null && cfg.token != "") "export URLQ_TOKEN=${escapeShellArg cfg.token}\n"}
    ${optionalString cfg.log "export URLQ_LOG=1\n"}
    exec ${lib.getExe serverPkg}
  '';

  workerScript = pkgs.writeShellScript "urlq-worker" ''
    export URLQ_DB=${escapeShellArg cfg.dbPath}
    ${optionalString (cfg.workerCommand != null && cfg.workerCommand != "") "export URLQ_COMMAND=${escapeShellArg cfg.workerCommand}\n"}
    ${optionalString cfg.log "export URLQ_LOG=1\n"}
    exec ${lib.getExe workerPkg}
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

  workerService = {
    Unit = { Description = "URL Queue Worker Service"; };
    Service = {
      Type = "oneshot";
      ExecStart = workerScript;
    };
    Install = { WantedBy = [ "default.target" ]; };
  };

  workerTimer = {
    Unit = { Description = "Run URL Queue Worker periodically"; };
    Timer = {
      OnBootSec = "30s";
      OnUnitActiveSec = cfg.workerInterval;
      Unit = "urlq-worker.service";
    };
    Install = { WantedBy = [ "timers.target" ]; };
  };

in
{
  options.services.urlq = {
    enable = mkEnableOption "URL queue services";
    enableIngest = mkOption {
      type = types.bool;
      default = true;
      description = "Enable the ingest HTTP service.";
    };
    enableWorker = mkOption {
      type = types.bool;
      default = true;
      description = "Enable the periodic worker.";
    };
    httpHost = mkOption {
      type = types.str;
      default = "127.0.0.1";
      description = "Host to bind the ingest server.";
    };
    httpPort = mkOption {
      type = types.port;
      default = 17845;
      description = "Port to bind the ingest server.";
    };
    token = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Shared token for ingest authorization.";
    };
    log = mkOption {
      type = types.bool;
      default = false;
      description = "Enable request/worker logging.";
    };
    dbPath = mkOption {
      type = types.str;
      default = "${homeDir}/.local/share/urlqueue/queue.db";
      description = "SQLite DB path for the queue.";
    };
    workerInterval = mkOption {
      type = types.str;
      default = "1min";
      description = "Interval for the worker timer.";
    };
    workerCommand = mkOption {
      type = types.nullOr types.str;
      default = null;
      description = "Override the worker command (URLQ_COMMAND).";
    };
    serverPackage = mkOption {
      type = types.nullOr types.package;
      default = null;
      description = "Override package for urlq-server.";
    };
    workerPackage = mkOption {
      type = types.nullOr types.package;
      default = null;
      description = "Override package for urlq-worker.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      { assertion = requirePkg serverPkg; message = missingMsg; }
      { assertion = requirePkg workerPkg; message = missingMsg; }
    ];

    systemd.user.services.urlq-ingest = mkIf cfg.enableIngest ingestService;
    systemd.user.services.urlq-worker = mkIf cfg.enableWorker workerService;
    systemd.user.timers.urlq-worker = mkIf cfg.enableWorker workerTimer;
  };
}
