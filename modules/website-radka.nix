{
  publicVhosts."dr-radka.pl" = [ "kiwi" ];

  flake.nixosModules.website-radka =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.modules) merge;
      inherit (config.networking) domain;
      inherit (config.sops) secrets;

      port = 8081;
    in
    {

      # The deploy unit is a `DynamicUser` and systemd reads `EnvironmentFile=`
      # as root before switching, so the secret needs no owner or group.
      sops.secrets."radka/environment" = {
        sopsFile = ../secrets/services/radka.yaml;
      };

      services.deploy.services.radka = {
        # Follow the default branch so radka tracks grove HEAD; the artifact
        # still carries the binary and assets from the store.
        flake = "github:grove-systems/grove";
        flake_path = lib.mkForce null;
        nixpkgs_path = lib.mkForce null;
        auto_update = {
          enable = true;
          interval = "hourly";
        };

        activation = "proxy";
        listen = "127.0.0.1:${toString port}";
        environment_files = singleton secrets."radka/environment".path;

        settings.host = "127.0.0.1";
      };

      services.ferronVhosts = {
        # Redirect www.dr-radka.pl to dr-radka.pl
        "www.${domain}" = merge config.services.ferron.sslTemplate {
          config = # kdl
            ''
              status 301 {
                  location "https://${domain}{{request.uri}}"
              }
            '';
        };

        ${domain} = merge config.services.ferron.sslTemplate {
          # TODO: fix goatcounter
          # The deploy listener binds IPv4 loopback only, so the proxy target
          # is spelled out rather than left to `localhost` resolution (`::1`).
          proxy = "http://127.0.0.1:${toString port}";

          config = # kdl
            ''
              # override csp for built app requirements and maintain security headers
              header -Content-Security-Policy
              header +Content-Security-Policy "script-src 'self' 'unsafe-inline' 'unsafe-eval' ${domain} *.${domain} cdn.jsdelivr.net unpkg.com *.posthog.com *.googletagmanager.com *.google-analytics.com analytics.plumj.am; object-src 'self' ${domain} *.${domain}; base-uri 'self'; frame-ancestors 'self'; form-action 'self' ${domain} *.${domain}; font-src 'self' ${domain} *.${domain} cdn.jsdelivr.net; connect-src 'self' ${domain} *.${domain} unpkg.com *.posthog.com *.googletagmanager.com *.google-analytics.com analytics.plumj.am https://api.github.com https://www.githubstatus.com; img-src 'self' ${domain} *.${domain} unpkg.com *.tile.openstreetmap.org www.googletagmanager.com data: https://*.githubusercontent.com;"
              header -X-Frame-Options
              header +X-Frame-Options DENY
              header -X-Content-Type-Options
              header +X-Content-Type-Options nosniff
              header -X-XSS-Protection
              header +X-XSS-Protection "1; mode=block"
              header -Permissions-Policy
              header +Permissions-Policy "camera=(), geolocation=(), payment=(), usb=()"
              header -Referrer-Policy
              header +Referrer-Policy strict-origin-when-cross-origin
            '';
        };
      };
    };
}
