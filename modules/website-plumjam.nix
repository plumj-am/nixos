{ lib, ... }:
let
  inherit (lib.constants) domain;
in
{
  publicVhosts.${domain} = [ "plum" ];

  flake.nixosModules.website-plumjam =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.modules) merge;
      inherit (config.networking) domain;

      fqdn = domain;

      normal = inputs.plumj-am.packages.${pkgs.system}.normal;

      siteRoot = "${normal}";

      scriptSources = "'self' 'unsafe-inline' ${domain} *.${domain}";
      csp =
        # kdl
        ''
          header -Content-Security-Policy
          header +Content-Security-Policy "script-src ${scriptSources}; script-src-elem ${scriptSources}; img-src 'self' data: https:;"
        '';

      # The normal site is static HTML: Ferron serves the files directly.
      staticVhost =
        # kdl
        ''
          ${config.services.ferron.headers}
          ${csp}
          ${config.services.ferron.goatCounterTemplate}

          root "${siteRoot}"
          index index.html
          error_page 404 "${siteRoot}/404.html"
        '';
    in
    {
      services.ferronVhosts = {
        # Redirect www to the apex host.
        "www.${fqdn}" = merge config.services.ferron.sslTemplate {
          config = # kdl
            ''
              status 301 {
                  location "https://${fqdn}{{request.uri}}"
              }

              ${config.services.ferron.headers}
            '';
        };

        ${fqdn} = merge config.services.ferron.sslTemplate {
          config = staticVhost;
        };
      };
    };
}
