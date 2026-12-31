{ self, lib, ... }:
let
  inherit (lib.constants) domain grove;
in
{
  publicVhosts."grove-keeper.${domain}" = [ "plum" ];

  flake.nixosModules.keeper =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) groveDeployService;
      inherit (lib.lists) findFirst singleton;
      inherit (config.networking) domain;

      stateDir = config.services.keeper.state_dir;

      fqdn = "grove-keeper.${domain}";

      port = 8026;

      # The agent runs as `keeper` with HOME inside the state directory, so it cannot see
      # the interactive user's `~/.omp`. Turns use one model, so the catalog carries only
      # the default small model from the vine provider.
      provider = config.ai.providers.vineProxy;
      modelId = config.ai.defaultModels.small;
      model = findFirst (entry: entry.id == modelId) null config.ai.models;

      inherit (import ./ai/_lib.nix lib) toOmpModel;

      keeperModels = pkgs.writers.writeYAML "keeper-agent-models.yml" {
        providers.${provider.name} = {
          inherit (provider) baseUrl;
        }
        // lib.optionalAttrs (provider ? apiKey) {
          inherit (provider) apiKey;
        }
        // {
          api = "openai-completions";
          models = singleton <| toOmpModel model;
        };
      };
    in
    {
      imports = [
        inputs.grove.nixosModules.keeper-deploy
      ];

      assertions = singleton {
        assertion = model != null;
        message = "keeper: ai.defaultModels.small (${modelId}) is missing from ai.models";
      };

      sops.secrets."keeper/environment" = {
        sopsFile = ../secrets/services/keeper.yaml;
        owner = "keeper";
        group = "keeper";
        mode = "0600";
        restartUnits = singleton "keeper.service";
      };

      services.keeper = {
        enable = true;
        package = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.keeper;
        state_dir = "/var/lib/keeper";
        environment_file = config.sops.secrets."keeper/environment".path;
        open_firewall = false;

        cpuWeight = null;
        ioWeight = null;
        nice = null;
        cpuAffinity = null;

        omp.package = self.packages.${pkgs.stdenv.hostPlatform.system}.omp-wrapped;

        agent.packages = with pkgs; [
          bash
          coreutils
          gitMinimal
          gnused
          jujutsu
          nix
        ];

        config = {
          listen = "127.0.0.1:${toString port}";
          log_level = "info";

          repos = singleton grove.repoRef;
          bot_login = "grove-keeper";

          # PAT mode uses KEEPER_GITHUB_TOKEN from the environment file.
          github_app_id = null;
          github_private_key_path = null;
          github_installation_id = null;
          github_api_url = "https://api.github.com";

          git_author_name = "Grove Keeper";
          git_author_email = "grove-keeper@${domain}";

          worker_concurrency = 2;
          task_timeout_seconds = 3600;
          question_autoclose_hours = 4;
          index_sync_seconds = 900;

          release_sentinel_enabled = false;
          release_commit_prefix = "release: bump version to ";
          release_max_rounds = 5;
          release_model = null;
        };
      };

      # The companion derives listen, activation and the settings from
      # `services.keeper`; follow the default branch so keeper tracks grove
      # HEAD instead of this host's pin.
      services.deploy.services.keeper = groveDeployService;

      typed.tmpfiles.rules = [
        {
          type = "d";
          path = "${stateDir}/home";
          mode = "0750";
          user = "keeper";
          group = "keeper";
        }
        {
          type = "d";
          path = "${stateDir}/home/.omp";
          mode = "0700";
          user = "keeper";
          group = "keeper";
        }
        {
          type = "d";
          path = "${stateDir}/home/.omp/agent";
          mode = "0700";
          user = "keeper";
          group = "keeper";
        }
        {
          type = "L";
          force = true;
          path = "${stateDir}/home/.omp/agent/models.yml";
          user = "keeper";
          group = "keeper";
          argument = keeperModels;
        }
      ];

      services.ferronVhosts.${fqdn} = lib.ferron.proxyVhost config {
        proxy = "http://127.0.0.1:${toString port}";
      };
    };
}
