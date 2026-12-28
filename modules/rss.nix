{
  flake.nixosModules.freshrss-server =
    { lib, config, ... }:
    let
      inherit (lib.constants) tailnet;
      inherit (config.networking) hostName;
      inherit (config.sops) secrets;

      port = 8083;

      tailnetFqdn = "${hostName}.${tailnet}";
    in
    {
      sops.secrets."rss-server/admin-password" = {
        sopsFile = ../secrets/services/rss.yaml;
        owner = config.services.freshrss.user;
        mode = "400";
      };

      services.freshrss = {
        enable = true;

        api.enable = true;

        database.type = "sqlite";

        virtualHost = tailnetFqdn;
        baseUrl = "http://${tailnetFqdn}:${toString port}";

        defaultUser = "admin";
        passwordFile = secrets."rss-server/admin-password".path;
      };

      # Tailnet only: bind all interfaces, but the firewall trusts only ts0
      # and this port is not in allowedTCPPorts.
      services.nginx.virtualHosts.${tailnetFqdn}.listen = [
        {
          addr = "0.0.0.0";
          inherit port;
        }
        {
          addr = "[::]";
          inherit port;
        }
      ];
    };
}
