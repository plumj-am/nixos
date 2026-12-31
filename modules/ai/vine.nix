{
  flake.nixosModules.vine =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) genAttrs;
      inherit (lib.constants) groveDeployService vine;
      inherit (lib.filesystem) baseNameOf;
      inherit (lib.lists) singleton;
      inherit (config) sops;

      tailscaleInterface = config.services.tailscale.interfaceName;
    in
    {

      ai.secrets = true;

      # Vine is the tailnet-facing endpoint. The generation binds loopback and
      # the proxy socket binds every interface, so the firewall opens the vine
      # port on the Tailscale interface alone.
      networking.firewall.extraCommands = ''
        iptables -A nixos-fw -i ${tailscaleInterface} -p tcp --dport ${toString vine.port} -j nixos-fw-accept
        ip6tables -A nixos-fw -i ${tailscaleInterface} -p tcp --dport ${toString vine.port} -j nixos-fw-accept
      '';

      sops.templates."vine-env".content = ''
        VINE_UPSTREAMS_COMMANDCODE__API_KEYS=${sops.placeholder."commandcode-2-key"}
        VINE_UPSTREAMS_COMMANDCODE_DECISION__API_KEYS=${sops.placeholder."commandcode-2-key"}
        VINE_UPSTREAMS_TYPESAFE_DECISION__API_KEYS=${sops.placeholder."typesafe-1-key"}
        VINE_UPSTREAMS_OPENDESIGN__API_KEYS=${sops.placeholder."opendesign-1-key"}
        VINE_UPSTREAMS_HMS__API_KEYS=${sops.placeholder."hms-1-key"}
      '';

      services.deploy.services.vine = groveDeployService // {
        # A push to the default branch deploys: every run resolves this
        # reference with `nix flake metadata`, so the artifact follows HEAD
        # instead of the revision this host pins. The fetch is HTTPS with the
        # root-readable `access-tokens` entry; that PAT must be authorized for
        # the `grove-systems` org, because `git+ssh` refs cannot carry the
        # `narHash` that `deploy` locks them with.
        activation = "proxy";
        listen = "0.0.0.0:${toString vine.port}";
        environment_files = singleton sops.templates."vine-env".path;

        settings = {
          cooldown_secs = 60;
          log_level = "info";
          # The unit declares `StateDirectory = vine`, so the dynamic user
          # owns this file.
          usage_log = "/var/lib/vine/usage.jsonl";

          upstreams = {
            commandcode = {
              url = "https://api.commandcode.ai/provider/v1";
              order = 10;
              # Vine ranks model-mapped upstreams above the rest, then by
              # order. Without a map entry commandcode is only a fallback.
              model_map."deepseek/deepseek-v4.1-flash" = "deepseek/deepseek-v4.1-flash";
              skip_models = singleton "typesafe/jev";
            };
            commandcode_decision = {
              # Vine joins the client path onto this base with segment
              # overlap: base ".../provider/v1" + path "/v1/systemone"
              # gives ".../provider/v1/systemone", the route the API
              # answers. Keeping "/systemone" in the base doubles it.
              url = "https://api.commandcode.ai/provider/v1";
              # Fallback only: the TypeSafe route is the verified one.
              order = 25;
              model_map."typesafe/jev" = "jev-latest";
              only_models = singleton "typesafe/jev";
            };
            typesafe_decision = {
              url = "https://api.typesafe.ai/v1/systemone";
              order = 20;
              model_map."typesafe/jev" = "jev-latest";
              only_models = singleton "typesafe/jev";
            };
            opendesign = {
              url = "https://amr-link.open-design.ai/v1";
              order = 30;
              # What model is sent and what the upstream calls it.
              model_map =
                genAttrs [
                  "z-ai/glm-5.3-flash"
                  "xiaomi/mimo-v2.6-flash"
                  "xiaomi/mimo-v2.6-pro"
                ] baseNameOf
                // {
                  "deepseek/deepseek-v4.1-flash" = "deepseek-v4.1-flash-1214";
                };

              # client-sent ids this upstream does not serve; exact match
              skip_models = [
                "inclusionai/ling-3.1-flash-1019:free"
                "minimax/minimax-m3.1-flash:free"
                "reflection/beam:free"
                "typesafe/jev"
              ];
            };
            hms = {
              url = "https://100milionseek.top/v1";
              order = 5; # testing
              # Vine ranks model-mapped upstreams above the rest, then by
              # order. Without a map entry commandcode is only a fallback.
              model_map."deepseek/deepseek-v4.1-flash" = "deepseek-v4.1-flash-free";
              skip_models = singleton "typesafe/jev";
            };
          };
        };
      };
    };
}
