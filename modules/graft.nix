{ self, ... }:
{
  flake.nixosModules.graft =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) tailnet;
      inherit (lib.lists) filter foldl' singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) merge mkForce;
      inherit (config.networking) domain hostName;
      inherit (config.sops) secrets;

      cfg = config.services.graft;

      graftCacheServeConfig = pkgs.writers.writeJSON "tailscale-serve-graft-cache.json" {
        version = "0.0.1";
        # Portless URL: `http://graft-cache.${tailnet}`, a plain-HTTP handler
        # on the Service VIP (the target protocol selects the handler type).
        endpoints."tcp:80" = "http://127.0.0.1:${toString config.services.nix-serve.port}";
      };

      remote_builders_all =
        let
          mkRemoteBuilder =
            {
              hostName,
              maxJobs,
              speedFactor,
              system,
              ...
            }:
            singleton {
              inherit
                hostName
                maxJobs
                speedFactor
                system
                ;
              protocol = "ssh-ng";
              sshUser = "build";
              sshKey = "/root/.ssh/id";
              supportedFeatures = [
                "auto-allocate-uids"
                "benchmark"
                "big-parallel"
                "ca-derivations"
                "cgroups"
                "kvm"
                "nixos-test"
                "uid-range"
              ];
            };
        in
        mkRemoteBuilder {
          hostName = "sloe";
          maxJobs = 12;
          speedFactor = 5;
          system = "x86_64-linux";
        }
        ++ mkRemoteBuilder {
          hostName = "date";
          maxJobs = 12;
          speedFactor = 4;
          system = "x86_64-linux";
        }
        ++ mkRemoteBuilder {
          hostName = "plum";
          maxJobs = 4;
          speedFactor = 3;
          system = "x86_64-linux";
        };
      remote_builders = remote_builders_all |> filter (b: b.hostName != hostName);
    in
    {
      imports = [
        inputs.grove.nixosModules.graft-deploy
      ];

      sops.secrets.graft-environment.sopsFile = ../secrets/services/graft.yaml;
      sops.secrets."graft/grove_github/secret" = {
        sopsFile = ../secrets/services/graft.yaml;
        group = "graft";
        mode = "0440";
      };
      sops.secrets."graft/api/token" = {
        sopsFile = ../secrets/services/graft.yaml;
        group = "graft";
        mode = "0440";
      };
      sops.secrets."graft/cache/secret_key".sopsFile = ../secrets/services/graft.yaml;
      sops.secrets."graft-ssh" = {
        sopsFile = ../secrets/services/graft-ssh.yaml;
        group = "graft";
        mode = "0440";
      };

      services.graft = {
        enable = true;
        package = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.graft-server;

        state_dir = "/var/lib/graft";

        environment_file = secrets.graft-environment.path;

        config = {
          http = {
            host = "127.0.0.1";
            port = 8019;
            dashboard_url = "https://graft.plumj.am";
            checks_api_enabled = true;

            incrementalize = true;
            cache_url = "http://graft-cache.${tailnet}";

            api_token_file = secrets."graft/api/token".path;
            api_scope = "write";
          };

          database.path = "ci.db";

          projects = {
            nixos = {
              display_name = "NixOS";
              forge = "forgejo";
              clone_uri = "https://git.plumj.am/plumjam/nixos";
              flake_ref = ".#checks";
              systems = [ "x86_64-linux" ];
              build_timeout_secs = 3600;
              poll_interval_millis = 30000;
              users = [ "plumjam" ];
            };

            fff_hx = {
              display_name = "fff.hx";
              forge = "forgejo";
              clone_uri = "https://git.plumj.am/plumjam/fff.hx";
              flake_ref = ".#checks";
              systems = [ "x86_64-linux" ];
              build_timeout_secs = 3600;
              poll_interval_millis = 30000;
              users = [ "plumjam" ];
            };

            grove_forgejo = {
              display_name = "Grove";
              forge = "forgejo";
              clone_uri = "https://git.plumj.am/grove-systems/grove";
              flake_ref = ".#checks";
              systems = [ "x86_64-linux" ];
              build_timeout_secs = 3600;
              poll_interval_millis = 30000;
              graph_mode = "skip";
              users = [
                "plumjam"
                "antteheatta"
              ];
            };

            grove_github = {
              display_name = "Grove [GitHub]";
              forge = "github";
              clone_uri = "https://github.com/grove-systems/grove.git";
              flake_ref = ".#checks";
              systems = [ "x86_64-linux" ];
              build_timeout_secs = 3600;
              poll_interval_millis = 30000;
              users = [
                "plumjam"
                "antteheatta"
              ];
              github_app_id = 4843741;
              github_app_installation_id = 159367374;
              github_app_private_key_file = secrets."graft/grove_github/secret".path;
              graph_mode = "skip";
            };

            grove = {
              display_name = "Grove [Gerrit Archive]";
              forge = "gerrit";
              clone_uri = "https://gerrit.plumj.am/grove";
              flake_ref = ".#checks";
              systems = [ "x86_64-linux" ];
              build_timeout_secs = 3600;
              poll_interval_millis = 604800000;
              users = [
                "plumjam"
                "antteheatta"
              ];
              gerrit_username = "graft";
              # The Gerrit project name is the last path segment of the clone
              # URI, but graft derives only the base URL from that URI and
              # queries `project:` for the name. Without this the query is
              # `project:` and matches no project, so the archive is never
              # polled.
              gerrit_sub_projects = [
                {
                  name = "grove";
                  branch = "master";
                }
              ];
            };
          };

          oauth = {
            provider = "forgejo";
            # TODO: This needs to be done better, it's used for determining
            # which commits to run on as well.
            allowed_users = [
              "plumjam" # Forgejo
              "plumj-am" # GitHub
              "antteheatta" # Forgejo + GitHub
            ];
            forgejo = {
              client_id = "78af9c96-2e61-4ab8-a3fd-5834020e6c73";
              redirect_url = "https://graft.plumj.am/auth/callback";
            };
          };

          nix = {
            bin = pkgs.nixVersions.latest;
            extra_args = [
              "--accept-flake-config"
              "--fallback"
            ];

            cache_dir = "file:///nix/cache/graft";
            cache_public_key = "graft-cache-1:cJVyGZWQ+v4vG6ajYspWHD5NFvOhJAk7cFbxh/hmSiI=";
            cache_secret_key_file = secrets."graft/cache/secret_key".path;
          };

          nodes.max_retries = 3;

          # Sum of the builders actually forwarded to `nix.buildMachines` (the
          # host itself is not a dispatch target). The executor probes these
          # hosts and derives a dynamic headroom from the same list, so the
          # static cap and the dynamic total agree.
          builder.max_concurrent = foldl' (acc: b: acc + b.maxJobs) 0 remote_builders;
        };

        inherit remote_builders;
      };

      systemd.services.nix-serve.serviceConfig = {
        User = mkForce "graft";
        Group = mkForce "graft";
        # nsrs soft fd limit defaults to 1024; substituter storms trip EMFILE.
        LimitNOFILE = "524288:524288";
      };
      services.nix-serve = {
        enable = true;
        package = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.nsrs;

        port = 8024;

        secretKeyFile = secrets."graft/cache/secret_key".path;

        extraParams = "--store ${cfg.config.nix.cache_dir} --priority 42";
      };

      nix.settings = {
        extra-substituters = singleton "http://graft-cache.${tailnet}";
        trusted-public-keys = singleton "graft-cache-1:cJVyGZWQ+v4vG6ajYspWHD5NFvOhJAk7cFbxh/hmSiI=";
      };

      services.tailscale.extraUpFlags = singleton "--advertise-tags=tag:server,tag:cache";

      systemd.services.tailscale-serve-graft-cache = {
        description = "Advertise svc:graft-cache via Tailscale Serve";
        wantedBy = singleton "multi-user.target";
        wants = [
          "tailscaled.service"
          "tailscaled-autoconnect.service"
          "nix-serve.service"
        ];
        after = [
          "tailscaled.service"
          "tailscaled-autoconnect.service"
          "nix-serve.service"
        ];
        # The Service may not exist in the console yet, and tags land with
        # tailscaled-autoconnect: retry instead of failing the boot.
        startLimitIntervalSec = 0;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          Restart = "on-failure";
          RestartSec = "5s";
        };
        script = ''
          ${getExe pkgs.tailscale} serve set-config --service=svc:graft-cache ${graftCacheServeConfig}
          ${getExe pkgs.tailscale} serve advertise svc:graft-cache
        '';
      };

      services.ferronVhosts = {
        # Old subdomain to avoid breaking links.
        "gerrix.${domain}" = merge config.services.ferron.sslTemplate {
          config = # kdl
            ''
              ${config.services.ferron.headers}
              status 301 {
                  location "https://graft.plumj.am{{request.uri}}"
              }
            '';
        };

        "graft.${domain}" = merge config.services.ferron.sslTemplate {
          proxy = "http://127.0.0.1:${toString cfg.config.http.port}";

          config = # kdl
            ''
              ${config.services.ferron.headers}
            '';
        };
      };

      # The deploy unit runs with `ProtectSystem=false`, so `/run/secrets`
      # stays readable and the ssh key needs no bind mount. Follow the default
      # branch so graft tracks grove HEAD, not this host's pin.
      services.deploy.services.graft = {
        flake = "github:grove-systems/grove";
        flake_path = mkForce null;
        nixpkgs_path = mkForce null;
        auto_update = {
          enable = true;
          interval = "hourly";
        };
        settings = {
          environment = {
            GIT_SSH_COMMAND = "${pkgs.openssh}/bin/ssh -i ${
              config.sops.secrets."graft-ssh".path
            } -o StrictHostKeyChecking=accept-new";
            # The cache probe (nix path-info --store) runs as graft and
            # needs AWS creds to read the S3 binary caches. The shared file is
            # materialised by the `s3` aspect (s3-credentials.service).
            AWS_SHARED_CREDENTIALS_FILE = config.s3.credentialsFile;
          };
          supplementary_groups = [
            "graft"
            "s3"
          ];
        };
      };
    };

  flake.commonModules.desktop = self.commonModules.graftctl;
  flake.commonModules.graftctl =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (config.sops) secrets;
    in
    {
      sops.secrets."graft/cli/config" = {
        sopsFile = ../secrets/services/graft.yaml;
        owner = "jam";
        mode = "0440";
      };

      environment.systemPackages =
        singleton
          inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.graft;

      hjemModule = {
        xdg.config.files."graft/config.toml".source = secrets."graft/cli/config".path;
      };
    };

}
