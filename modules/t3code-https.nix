{ config, lib, ... }:
let
  cfg = config.my.t3code.tailscaleServe;
in
{
  options.my.t3code.tailscaleServe = {
    enable = lib.mkEnableOption "HTTPS for the local T3 Code server through Tailscale Serve";
    port = lib.mkOption {
      type = lib.types.port;
      default = 443;
      description = "Tailnet HTTPS port that Tailscale Serve publishes T3 Code on.";
    };
  };

  # Root owns the route, so T3 and its agents need no Tailscale operator
  # rights. T3 honors X-Forwarded-Proto, keeping its OAuth URLs on HTTPS.
  config = lib.mkIf cfg.enable {
    systemd.services.t3code-tailscale-serve = {
      description = "Publish T3 Code over HTTPS with Tailscale Serve";
      after = [ "tailscaled.service" ];
      wants = [ "tailscaled.service" ];
      wantedBy = [ "multi-user.target" ];
      # A foreground serve owns its route for the life of the process: it
      # refuses a port another route holds and drops its own on exit. It also
      # exits while tailscaled restarts or is not logged in, so keep retrying.
      startLimitIntervalSec = 0;
      serviceConfig = {
        ExecStart = "${lib.getExe config.services.tailscale.package} serve --https=${toString cfg.port} http://127.0.0.1:13773";
        Restart = "always";
        RestartSec = 10;
      };
    };
  };
}
