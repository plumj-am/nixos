{ self, ... }:
{
  flake.nixosModules.ferron = self.nixosModules.ferron-options;
  flake.nixosModules.ferron-options =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (lib.options) mkConst;
      inherit (config.networking) domain;

      profileDomain = lib.constants.domain;
    in
    {
      options.services.ferron.sslTemplate = mkConst {
        tls.cert = "/var/lib/acme/${domain}/fullchain.pem";
        tls.key = "/var/lib/acme/${domain}/key.pem";
      };

      # Injects the GoatCounter snippet into text/html response bodies.
      # When proxying, the proxy block MUST also send
      # `request_header -Accept-Encoding` so the upstream answers
      # uncompressed and `replace` is not skipped.
      options.services.ferron.goatCounterTemplate =
        mkConst
          # kdl
          ''
            replace "</head>" "<script data-goatcounter=\"https://analytics.${profileDomain}/count\" async src=\"//analytics.${profileDomain}/count.js\"></script></head>"
            replace_filter_types "text/html"
            replace_last_modified
            compressed false
            dynamic_compressed false
          '';

      options.services.ferron.headers =
        mkConst
          # kdl
          ''
            match cors_full_origin {
                request.header.origin ~ r"^https://(?:(?:.+\.)?${domain}|dr-radka\.pl|awesome-technologies\.github\.io)$"
            }

            match cors_el_origin {
                request.header.origin ~ r"^https://app\.element\.io$"
            }

            if cors_full_origin {
                header -Access-Control-Allow-Origin
                header +Access-Control-Allow-Origin "{{request.header.origin}}"
                header -Access-Control-Allow-Methods
                header +Access-Control-Allow-Methods "CONNECT, DELETE, GET, HEAD, OPTIONS, PATCH, POST, PUT, TRACE"
            }

            if cors_el_origin {
                header -Access-Control-Allow-Origin
                header +Access-Control-Allow-Origin "{{request.header.origin}}"
                header -Access-Control-Allow-Methods
                header +Access-Control-Allow-Methods "DELETE, GET, OPTIONS, POST, PUT"
            }

            ${config.services.ferron.headersNoAccessControlOrigin}
          '';

      options.services.ferron.securityHeaders =
        mkConst
          # kdl
          ''
            header -X-Frame-Options
            header +X-Frame-Options DENY
            header -X-Content-Type-Options
            header +X-Content-Type-Options nosniff
            header -X-XSS-Protection
            header +X-XSS-Protection "1; mode=block"
            header -Permissions-Policy
            header +Permissions-Policy "camera=(), geolocation=(), payment=(), usb=()"
          '';

      options.services.ferron.headersNoAccessControlOrigin =
        mkConst
          # kdl
          ''
            header -Strict-Transport-Security
            header +Strict-Transport-Security "max-age=31536000; includeSubdomains; preload"
            header -Content-Security-Policy
            header +Content-Security-Policy "script-src 'self' 'unsafe-inline' 'unsafe-eval' ${domain} *.${domain} kit.fontawesome.com https://cdn.tailwindcss.com https://unpkg.com/lucide@0.473.0; style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; font-src https://fonts.gstatic.com *.${domain}; object-src 'self' ${domain} *.${domain}; img-src 'self' blob: data: https:; base-uri 'self'; frame-ancestors 'self';"
            header -Referrer-Policy
            header +Referrer-Policy no-referrer
            ${config.services.ferron.securityHeaders}
            header +Permissions-Policy "interest-cohort=()"
          '';

      options.services.ferronVhosts = lib.mkOption {
        default = { };
        description = ''
          Ferron host blocks rendered into ferron.conf by the web-server
          aspect (same schema as the upstream `services.ferron.hosts`, which
          is bypassed; see the comment in modules/ferron.nix).
        '';
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              config = lib.mkOption {
                type = lib.types.lines;
                default = "";
                description = "Verbatim content appended at the end of the host block.";
              };

              root = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Web root (`root <path>`).";
              };

              index = lib.mkOption {
                type = lib.types.nullOr (lib.types.listOf lib.types.str);
                default = null;
                description = "Directory index files (`index <name>...`).";
              };

              proxy = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "Reverse-proxy upstream (`proxy <url>`).";
              };

              proxyExtraConfig = lib.mkOption {
                type = lib.types.lines;
                default = "";
                description = "Verbatim lines inside the `proxy <url> { ... }` block.";
              };

              tls = {
                enable = lib.mkOption {
                  type = lib.types.bool;
                  default = true;
                  description = "Set to false to render `tls false`.";
                };
                cert = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "TLS certificate path for manual TLS.";
                };
                key = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "TLS private key path for manual TLS.";
                };
              };

              httpsRedirect = lib.mkOption {
                type = lib.types.nullOr lib.types.bool;
                default = null;
                description = "Renders `https_redirect true|false` when set.";
              };

              spaFallback = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Single-page-app fallback rewrite for non-file, non-directory requests.";
              };

              fcgiPhp = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = "PHP-FPM backend (`fcgi_php <url>`).";
              };

              headers = {
                set = lib.mkOption {
                  type = lib.types.attrsOf lib.types.str;
                  default = { };
                  description = "Replace (set) response headers.";
                };
                add = lib.mkOption {
                  type = lib.types.attrsOf lib.types.str;
                  default = { };
                  description = "Append response headers (allows duplicates).";
                };
                unset = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Remove response headers.";
                };
              };

              cache = {
                enable = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Enables HTTP response caching for this host.";
                };
                litespeedOverrideCacheControl = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "LSCache compatibility (litespeed_override_cache_control).";
                };
                emitLitespeedHeaders = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Echo X-LiteSpeed-* headers on cache hits.";
                };
                vary = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Response partitioning dimensions (vary ...).";
                };
                varyCookies = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Cookie partitioning dimensions (vary_cookies ...).";
                };
                ignore = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Cache-control tokens to ignore (ignore ...).";
                };
                maxResponseSize = lib.mkOption {
                  type = lib.types.nullOr lib.types.int;
                  default = null;
                  description = "Largest cacheable response body in bytes.";
                };
              };
            };
          }
        );
      };
    };
}
