{ self, ... }:
{
  flake.commonModules.ai-agents = self.commonModules.ai-shared;
  flake.commonModules.ai-shared =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkForce;
      inherit (lib.strings) concatMapStringsSep;
      inherit (config.ai) skills;
      inherit (import ./_lib.nix lib) ghSkillInstall npmSkillInstall;

      cavemanSource = pkgs.fetchFromGitHub {
        owner = "JuliusBrussee";
        repo = "caveman";
        tag = "v5.1.0";
        hash = "sha256-T985t1rbKbHstrs1xBmtq82B/BQuDJfwtVyd2DZpQDA=";
      };
    in
    {
      hjemModule = {
        systemd.services.install-ai-plugins-skills = {
          serviceConfig = {
            Type = "oneshot";
            TimeoutStartSec = "120s";
          };

          path = [
            pkgs.bash
            pkgs.gcc
            pkgs.gitMinimal
            pkgs.gnumake
            pkgs.nodejs
            pkgs.node-gyp
            self.packages.${pkgs.stdenv.hostPlatform.system}.omp-wrapped
          ];
          environment.PYTHON = getExe pkgs.python3;
          script = "${pkgs.writers.writeNu "install-ai-plugins-skills.nu" # nu
            (
              ''
                print "installing omp plugins..."
                cd ~/.omp/plugins
                rm --force --recursive bun.lock node_modules/
                ${getExe pkgs.bun} install --force --refresh
                print "installing caveman plugins..."
                node ${cavemanSource}/installer/install.js --only omp --only opencode --non-interactive

              ''
              + (
                if skills.npmInstalled != [ ] then
                  ''
                    print "installing npm skills..."
                    ${concatMapStringsSep "\n" (npmSkillInstall pkgs) skills.npmInstalled}
                  ''
                else
                  ''
                    print "no npm skills to install"
                  ''
              )
              + (
                if skills.ghInstalled != [ ] then
                  ''
                    print "installing gh skills..."
                    ${concatMapStringsSep "\n" (ghSkillInstall pkgs) skills.ghInstalled}
                  ''
                else
                  ''
                    print "no gh skills to install"
                  ''
              )
              + ''
                print "installing rtk extension..."
                # rtk 0.45.0 has no `--agent omp`: the pi extension is the same file OMP
                # loads through legacy-pi-compat, and PI_CODING_AGENT_DIR redirects the
                # install into OMP's agent directory.
                with-env { PI_CODING_AGENT_DIR: ($env.HOME | path join ".omp/agent") } {
                  ${getExe pkgs.rtk} init --agent pi --global --auto-patch
                }

                print "installing opencode plugin..."
                # One file, no config side effects: ~/.config/opencode/plugins/rtk.ts
                ${getExe pkgs.rtk} init -g --opencode --auto-patch
              ''
            )
          }";
        };

        systemd.services.install-ai-plugins-skills-trigger = {
          after = singleton "nixos-activation.service";
          wantedBy = singleton "default.target";

          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.systemd}/bin/systemctl --user start --no-block install-ai-plugins-skills.service";
          };
        };

        # technically defined more than once
        xdg.config.files."caveman/config.json" = {
          generator = mkForce <| pkgs.writers.writeJSON "caveman-config.json";
          value.defaultMode = "ultracave";
        };
      };
    };
}
