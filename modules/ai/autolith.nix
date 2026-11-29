{ self, ... }:
{
  flake.commonModules.ai-agents = self.commonModules.autolith;
  flake.commonModules.autolith =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) attrNames;
      inherit (lib.lists) singleton;
      inherit (lib.strings) concatMapStringsSep escapeShellArg replicate;
      inherit (config.ai) defaultModels models providers;

      modelSpec = model: ''(:name "${model.id}" :context-window ${toString model.context})'';

      # Continuation plists align under the first one: the form indents two
      # spaces, `:models` is seven, its padding is twenty-three, then `'(`.
      lispModels = concatMapStringsSep "\n${replicate 34 " "}" modelSpec models;

      autolith-unwrapped = inputs.autolith.packages.${pkgs.stdenv.hostPlatform.system}.autolith;

      # NOTE: The compaction threshold assumes a 1M context window.
      autolithEnv = {
        AUTOLITH_TELEMETRY = "off";
        AUTOLITH_VINE_KEY = providers.vineProxy.apiKey;
        AUTOLITH_MODEL = defaultModels.small;
        AUTOLITH_MODEL_PROVIDER = providers.vineProxy.name;
        AUTOLITH_REASONING_EFFORT = "high";
        AUTOLITH_COMPACTION_THRESHOLD = "40";
      };

      autolithFlags =
        concatMapStringsSep " " (name: "--set ${name} ${escapeShellArg autolithEnv.${name}}")
        <| attrNames autolithEnv;

      autolith = pkgs.runCommand "autolith-wrapped" { nativeBuildInputs = [ pkgs.makeWrapper ]; } ''
        mkdir --parents $out/bin
        makeWrapper ${autolith-unwrapped}/bin/autolith $out/bin/autolith ${autolithFlags}
      '';
    in
    {
      environment.systemPackages = singleton autolith;

      hjemModule = {
        xdg.config.files."autolith/init.lisp".text = # lisp
          ''
            (register-openai-compatible-provider
              :name                         "${providers.vineProxy.name}"
              :endpoint                     "${providers.vineProxy.baseUrl}/chat/completions"
              :models                       '(${lispModels})
              :reasoning-parameter          "reasoning_effort"
              :api-key-environment-variable "AUTOLITH_VINE_KEY"
              :stream-usage-p               nil)

          '';
      };
    };
}
