{ self, ... }:
{
  flake.commonModules.window-manager = self.commonModules.window-manager-options;
  flake.commonModules.window-manager-options =
    { lib, ... }:
    let
      inherit (lib.options) mkOption;
      inherit (lib.types) lines;
    in
    {
      options.windowManager.niri.extraConfig = mkOption {
        type = lines;
        default = "";
        description = "Extra configuration for Niri.";
      };
    };
}
