{
  flake.nixosModules.website-plumjam =
    {
      inputs,
      lib,
      config,
      pkgs,
      ...
    }:
    let
      inherit (lib.modules) merge;
      inherit (config.networking) domain;

      fqdn = domain;

      normal = inputs.plumj-am.packages.${pkgs.system}.normal;
      siteRoot = "${normal}/share/normal/generated";

      scriptSources = "'self' 'unsafe-inline' 'unsafe-eval' ${domain} *.${domain}";
      csp =
        # kdl
        ''
          header -Content-Security-Policy
          header +Content-Security-Policy "script-src ${scriptSources}; script-src-elem ${scriptSources}; img-src 'self' data: https: ghchart.rshah.org;"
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
        # Redirect www.plumj.am to plumj.am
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
