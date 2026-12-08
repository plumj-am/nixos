{
  self,
  inputs,
  lib,
  ...
}:
let
  inherit (lib.lists) singleton;
in
{
  flake.nixosModules.default = inputs.grove.nixosModules.parrot;
  flake.darwinModules.default = inputs.grove.darwinModules.parrot;

  flake.commonModules.default = self.commonModules.parrot;
  flake.commonModules.parrot =
    { pkgs, lib, ... }:
    let
      inherit (lib.meta) getExe;
    in
    {
      parrot = {
        enable = true;

        aliases = {
          mp = "mprocs";

          mk = "mkdir";

          ls = "eza";
          sl = "eza";
          ll = "eza -la";
          la = "eza -a";
          lsa = "eza -a";
          lsl = "eza -l -a";

          tree = "eza --tree --git-ignore --group-directories-first";

          less = "${getExe pkgs.bat} --plain";
        };
      };

      hjemModule =
        { osConfig, ... }:
        {
          imports = singleton inputs.grove.hjemModules.parrot;

          parrot = {
            enable = true;
            # The system modules cover bash, zsh, fish, tcsh, and xonsh.
            # Nushell and elvish read per-user configuration only, so give
            # them the system aliases too.
            aliases = osConfig.parrot.aliases or { };
          };
        };
    };
}
