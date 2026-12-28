{ lib, ... }:
let
  inherit (lib.constants) domain;
in
{
  publicVhosts."analytics.${domain}" = [ "plum" ];

  flake.nixosModules.goatcounter =
    { lib, config, ... }:
    let
      inherit (config.networking) domain;

      fqdn = "analytics.${domain}";
      port = 8007;
      address = "127.0.0.1";
    in
    {
      config = {
        services.goatcounter = {
          inherit address port;

          enable = true;
          proxy = true;
        };

        services.ferronVhosts.${fqdn} = lib.ferron.proxyVhost config {
          proxy = "http://${address}:${toString port}";
        };
      };
    };
}
