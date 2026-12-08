{ self, ... }:
{
  flake.commonModules.default = self.commonModules.shell-tools;
  flake.commonModules.shell-tools =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) attrNames;
      inherit (lib.meta) getExe;
      inherit (lib.strings) toJSON;
      inherit (config) theme;

      bat = getExe pkgs.bat;
      batTheme = if theme.isDark then "gruvbox-dark" else "gruvbox-light";
      less = getExe pkgs.less;
      pager = "${bat} --plain --theme ${batTheme}";

      variables = {
        MANPAGER = pager;
        PAGER = pager;
        BAT_PAGER = "${less} --quit-if-one-screen --RAW-CONTROL-CHARS";
      };
    in
    {
      parrot.aliases = {
        jq = "jaq";
        btop = "btm";
        fzf = "sk";
      };

      environment.variables = variables;

      environment.systemPackages = [
        pkgs.bat
        pkgs.bottom
        pkgs.eza
        pkgs.fd
        pkgs.skim
        pkgs.jaq
        pkgs.less
        pkgs.ripgrep
        pkgs.vivid

        inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.quadrat
        inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.rustle
        inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.trix
      ];

      hjemModule = { osConfig, config, ... }: {
        environment.sessionVariables = variables // {
          # can't use `config.directory` - infinite recursion.
          RIPGREP_CONFIG_PATH = "${osConfig.users.users.${config.user}.home}/.config/ripgrep/ripgreprc";
        };
        xdg.config.files."ripgrep/ripgreprc".text = ''
          --line-number
          --smart-case
        '';

        xdg.config.files."nushell/config.nu".text = "source ${
          pkgs.writeText "nix-run.nu" # nu
            ''
              def ">?" []: string -> string {
                if ($in | str contains "#") or ($in | str contains ":") {
                  $in
                } else if $in in ${toJSON <| attrNames self.packages.${osConfig.nixpkgs.hostPlatform.system}} {
                  "path:${self}#" + $in
                } else {
                  "path:${inputs.nixpkgs}#" + $in
                }
              }

              # Examples:
              # `, nix-tree /run/current-system/sw` -> `nix run nixpkgs#nix-tree -- /run/current-system/sw`
              # `, nodejs/npx cowsay "lol"`         -> `nix shell nixpkgs#nodejs --command npx cowsay "lol"`
              def --wrapped "," [program: string = "", ...rest] {
                if ($program | str contains "/") {
                  let split = $program | split column "/" "program" "command"
                  nix shell ($split.program.0 | >?) --command $split.command.0 ...$rest
                } else {
                  nix run ($program | >?) -- ...$rest
                }
              }

              def --wrapped ">" [...rest: string] {
                nix shell ...($rest | each { >? })
              }
            ''
        }";
      };
    };

  flake.nixosModules.shell-tools =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) filterAttrs mapAttrsToList;
      inherit (lib.meta) getExe;
      inherit (lib.strings) toJSON;
    in
    {
      system.activationScripts.bat-cache.text = "${pkgs.writers.writeNu "bat-cache.nu" # nu
        ''
          print "refreshing bat cache..."

          let users = r###'${
            config.users.users
            |> filterAttrs (_: user: user.isNormalUser)
            |> mapAttrsToList (name: _: name)
            |> toJSON
          }'### | from json

          for user in $users {
            ^${pkgs.util-linux}/bin/runuser --user $user -- ${getExe pkgs.bat} cache --build
          }
        ''
      }
      ";
    };

  flake.darwinModules.shell-tools =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.meta) getExe;
    in
    {
      system.activationScripts.postActivation.text = "${pkgs.writers.writeNu "bat-cache.nu" /* nu */ ''
        print "refreshing bat cache..."
        ^/usr/bin/sudo --set-home --user r###'${config.system.primaryUser}'### -- ${getExe pkgs.bat} cache --build
      ''}";
    };
}
