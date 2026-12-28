{ self, ... }:
{
  flake.commonModules.ai-agents = self.commonModules.ai-shared;
  flake.commonModules.ai-shared =
    { pkgs, lib, ... }:
    let
      inherit (lib.modules) mkForce;
    in
    {
      hjemModule = {
        # technically defined more than once
        xdg.config.files."caveman/config.json" = {
          generator = mkForce <| pkgs.writers.writeJSON "caveman-config.json";
          value.defaultMode = "ultracave";
        };
      };
    };

  flake.nixosModules.ai-agents = self.nixosModules.ai-shared-systemd;
  flake.nixosModules.ai-shared-systemd =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.meta) getExe;
      inherit (lib.strings) concatMapStringsSep;
      inherit (config.ai) skills;
      inherit (import ./_lib.nix lib) ghSkillInstall npmSkillInstall;

      userName = config.flake.entities.people.self.userName;

      cavemanSource = pkgs.fetchFromGitHub {
        owner = "JuliusBrussee";
        repo = "caveman";
        tag = "v5.1.0";
        hash = "sha256-T985t1rbKbHstrs1xBmtq82B/BQuDJfwtVyd2DZpQDA=";
      };
    in
    {
      systemd-nix.user.units = {
        "install-ai-plugins-skills.service" = {
          Unit.ConditionUser = userName;
          Service = {
            Type = "oneshot";
            TimeoutStartSec = "120s";
            Environment = {
              PYTHON = getExe pkgs.python3;
              PATH = lib.makeBinPath [
                pkgs.bash
                pkgs.gcc
                pkgs.gitMinimal
                pkgs.gnumake
                pkgs.nodejs
                pkgs.node-gyp
                self.packages.${pkgs.stdenv.hostPlatform.system}.omp-wrapped
              ];
            };
            ExecStart = toString (
              pkgs.writers.writeNu "install-ai-plugins-skills.nu" # nu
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
            );
          };
        };

        "install-ai-plugins-skills-trigger.service" = {
          Unit = {
            After = "nixos-activation.service";
            ConditionUser = userName;
          };
          Service = {
            Type = "oneshot";
            ExecStart = "${pkgs.systemd}/bin/systemctl --user start --no-block install-ai-plugins-skills.service";
          };
          Install.WantedBy = "default.target";
        };
      };
    };
}
