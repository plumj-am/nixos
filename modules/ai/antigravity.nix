{ self, ... }:
{
  # Credit to RGBCube: https://github.com/RGBCube/ncc/blob/605974f285f1168c272e87595de8830440f4a9ec/modules/slop.mod.nix
  flake.commonModules.ai-agents = self.commonModules.antigravity;
  flake.commonModules.antigravity =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton unique;
      inherit (lib.meta) getExe';
      inherit (lib.strings) makeBinPath optionalString removeSuffix;
      inherit (config.ai.commands.bash) allow;

      mkExtraPath =
        package:
        pkgs.symlinkJoin {
          inherit (package) name;

          paths = singleton package;
          nativeBuildInputs = singleton pkgs.makeWrapper;

          postBuild = /* bash */ ''
            for binary in $out/bin/*; do
              wrapProgram "$binary" --suffix PATH : ${
                makeBinPath [
                  pkgs.diffutils
                  pkgs.findutils
                  pkgs.file
                  pkgs.gnused
                  pkgs.which
                  pkgs.gawk
                  pkgs.jq
                  pkgs.gnutar
                  pkgs.gzip
                  pkgs.ugrep
                  pkgs.bfs
                  pkgs.unzip
                  pkgs.ripgrep
                  pkgs.llvmPackages.llvm
                  pkgs.llvmPackages.clang
                ]
                + optionalString pkgs.stdenv.hostPlatform.isDarwin ":/usr/bin:/bin:/usr/sbin:/sbin:/usr/libexec"
              }
            done
          '';
        };

      variables = {
        AGY_CLI_DISABLE_AUTO_UPDATE = "true";
        AGY_CLI_AUTO_COMPACT_OVERRIDE = "400000";
      };
    in
    {
      parrot.aliases.agy = "agy --dangerously-skip-permissions --continue";

      unfree.allowedNames = singleton "antigravity-cli";

      environment.variables = variables;

      environment.systemPackages =
        singleton
        <|
          pkgs.runCommand "agy" { nativeBuildInputs = singleton pkgs.makeWrapper; } # bash
            ''
              makeWrapper ${getExe' (mkExtraPath pkgs.antigravity-cli) "agy"} "$out/bin/agy"
            '';

      hjemModule = { config, ... }: {
        environment.sessionVariables = variables;

        # XDG spec is dead I guess...
        files.".gemini/antigravity-cli/settings.json" = {
          type = "copy";
          generator = pkgs.writers.writeJSON "gemini-antigravity-cli-settings.json";
          value = {
            "$schema" = "https://antigravity.google/schemas/v1/settings.json";

            altScreenMode = "always";
            pickerGrouping = "grouped";
            hideActiveItems = false;

            model = "Gemini Neon (Medium)";

            agentMode = "auto";
            artifactReviewPolicy = "asks-for-review";
            allowNonWorkspaceAccess = true;
            trustedWorkspaces = [
              "${config.directory}/projects/*"
              "${config.directory}/nixos"
            ];

            permissions = {
              allow = [
                "read_file(/etc/profiles)"
                "read_file(/nix/store)"
              ]
              ++ (
                allow |> map (command: "command(${command |> removeSuffix "*" |> removeSuffix " "})") |> unique
              );

              deny = [
                "command(sops)"
                "read_file(~/.ssh)"
                "read_file(.env)"
              ];
            };

            verbosity = "high";
            notifications = true;
            useTerminalCursor = true;

            historySize = -1; # inf

            showFeedbackSurvey = false;
            showTips = false;
            useG1Credits = false;
          };
        };

        # xdg.config.files.".gemini/config/rules/main.md".text = # markdown
        # ''
        #   ---
        #   trigger: always_on
        #   ---
        #   ${instructions}
        # '';
      };
    };
}
