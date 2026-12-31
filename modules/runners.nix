{ lib, ... }:
let
  inherit (lib.constants) domain grove rustComponents;

  workflowPackages =
    { inputs, pkgs }:
    [
      (inputs.fenix.packages.${pkgs.stdenv.hostPlatform.system}.complete.withComponents rustComponents)
      pkgs.bash
      pkgs.curl
      pkgs.docker
      pkgs.docker-compose
      pkgs.forgejo-cli
      pkgs.gcc
      pkgs.gitMinimal
      pkgs.gzip
      pkgs.jq
      pkgs.just
      pkgs.nix
      pkgs.nix-fast-build
      pkgs.nodejs
      pkgs.nushell
      pkgs.opencode
      pkgs.openssl
      pkgs.pkg-config
      pkgs.ripgrep
      pkgs.sccache
      pkgs.sqlx-cli
      pkgs.uutils-tar
      pkgs.which
      pkgs.xz
    ];

  # UUIDs of the registered runners, taken from each host's
  # `/var/lib/gitea-runner/<host>/.runner`. forgejo-runner 13 needs a
  # uuid/token pair per connection; the token is read from that file at
  # activation, the uuid has to be pinned here.
  runnerUuids = {
    date = "690bb48d-96d7-4d13-9923-2a09f220e3ad";
    plum = "5cbf19b2-8021-445e-8c72-466a7a947697";
    sloe = "9f88bda0-d509-4789-b915-88fadd1eca12";
  };

  runnerHost =
    { lib, config, ... }:
    {
      virtualisation.docker.enable = true;

      systemd-nix.units = {
        "docker-network-prune.service".Service = {
          Type = "oneshot";
          ExecStart = "${lib.getExe config.virtualisation.docker.package} network prune --force";
        };

        "docker-network-prune.timer" = {
          Timer.OnCalendar = "daily";
          Install.WantedBy = "timers.target";
        };
      };
    };
in
{
  flake.nixosModules.forgejo-runner =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (config.networking) hostName;
    in
    {
      imports = singleton runnerHost;

      # The instance's jobs need the same restricted settings as the GitHub
      # runner's: the graft substituter and its key, `keep-derivations`,
      # `keep-outputs`, `builders-use-substitutes` reach the daemon as
      # client-specified settings, and an untrusted user loses them.
      nix.settings.trusted-users = [ "forgejo-runner-${hostName}" ];

      # `.runner` stays the source of truth for registration: the token is
      # copied into a systemd credential at activation instead of being
      # decrypted into the Nix store.
      system.activationScripts."forgejo-runner-token" = ''
        install -d -m 0700 /run/forgejo-runner
        if test -e /var/lib/gitea-runner/${hostName}/.runner; then
          ${getExe pkgs.jq} -r .token /var/lib/gitea-runner/${hostName}/.runner \
            > /run/forgejo-runner/${hostName}-token
          chmod 0600 /run/forgejo-runner/${hostName}-token
        else
          echo "forgejo-runner: ${hostName} has no .runner; no token credential provisioned" >&2
        fi
      '';

      services.forgejo-runner = {
        package = pkgs.forgejo-runner;
        instances.${hostName} = {
          enable = true;
          settings = {
            server.connections.default = {
              url = "https://git.${domain}";
              uuid =
                runnerUuids.${hostName}
                  or (throw "register a forgejo runner for ${hostName} and add its uuid to runnerUuids");
            };
            runner = {
              labels = [
                "self-hosted:host"
                "${hostName}:host"
                "${grove.org}:host"
                "ubuntu-latest:docker://docker.gitea.com/runner-images:ubuntu-latest"
              ];
              timeout = "6h";
              cache.enabled = true;
            };
          };
          secrets.server.connections.default.token_url = "/run/forgejo-runner/${hostName}-token";
          hostPackages = workflowPackages { inherit inputs pkgs; };
        };
      };
    };

  flake.nixosModules.github-runner =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (config.networking) hostName;

      runnerUser = "github-runner-${hostName}";
    in
    {
      imports = singleton runnerHost;

      # `DynamicUser` (the module default) bind-mounts the state directory
      # `nosuid,nodev,noexec,idmapped`, so `HOME` inside it cannot hold
      # executables: cargo writes `build_script_build` and test binaries there
      # and `execve` fails with `Permission denied (os error 13)`. A static user
      # keeps the directory plain and executable, and keeps the uid stable so
      # cached artifacts stay usable between jobs.
      users.groups.${runnerUser} = { };

      users.users.${runnerUser} = {
        extraGroups = singleton "docker";
        group = runnerUser;
        isSystemUser = true;
      };

      # Grove CI accepts the flake `nixConfig` (`--accept-flake-config`), whose
      # restricted settings (the graft substituter, `keep-derivations`,
      # `keep-outputs`, `builders-use-substitutes`) the daemon refuses for an
      # untrusted client.
      nix.settings.trusted-users = [ runnerUser ];

      sops.secrets."github-runner/token".sopsFile = ../secrets/services/github-runner.yaml;

      services.github-runners.${hostName} = {
        enable = true;
        name = hostName;
        url = "https://github.com/${grove.org}";
        tokenFile = config.sops.secrets."github-runner/token".path;
        replace = true;
        ephemeral = false;
        user = runnerUser;
        group = runnerUser;
        extraLabels = [
          hostName
          grove.org
          "nixos"
        ];
        extraPackages = workflowPackages { inherit inputs pkgs; };
        # The module defaults `HOME` to `workDir`, which is the `/run` tmpfs
        # (1.9-3.9G per host) that checkouts and `_temp` already share. The state
        # directory is on disk and exists before the service starts, which
        # `actions/checkout` needs because it writes git's global config.
        extraEnvironment.HOME = "/var/lib/github-runner/${hostName}";
      };
    };

  # A second runner that tries to emulate GitHub's hosted runners.
  flake.nixosModules.github-runner-ubuntu =
    { lib, config, ... }:
    let
      inherit (lib.modules) mkForce;
      inherit (config.networking) hostName;

      name = "github-runner-ubuntu";
    in
    {
      virtualisation.docker.enable = true;
      virtualisation.oci-containers.backend = "docker";

      sops.secrets."github-runner/token".sopsFile = ../secrets/services/github-runner.yaml;

      # The image takes the PAT as an environment variable.
      sops.templates."github-runner-ubuntu-env" = {
        content = ''
          ACCESS_TOKEN=${config.sops.placeholder."github-runner/token"}
        '';
      };

      virtualisation.oci-containers.containers.${name} = {
        image = "myoung34/github-runner:ubuntu-noble";
        environmentFiles = [ config.sops.templates."github-runner-ubuntu-env".path ];
        environment = {
          RUNNER_NAME = "${hostName}-ubuntu";
          RUNNER_SCOPE = "org";
          ORG_NAME = grove.org;
          LABELS = "ubuntu-latest,ubuntu-24.04";
          # Hosted runners run steps as `runner` with passwordless sudo.
          RUN_AS_ROOT = "false";
          EPHEMERAL = "false";
          DISABLE_AUTO_UPDATE = "true";
          UNSET_CONFIG_VARS = "true";
        };
      };

      # A cleanly exited listener must come back; the default is on-failure.
      systemd.services."docker-${name}".serviceConfig.Restart = mkForce "always";
    };
}
