{ self, ... }:
{
  flake.commonModules.hjem = self.commonModules.hjem-options;
  flake.commonModules.hjem-options =
    { lib, ... }:
    let
      inherit (lib.options) mkOption;
      inherit (lib.types) deferredModule nullOr;
    in
    {
      options.hjemModule = mkOption {
        type = nullOr deferredModule;
        default = null;
        description = ''
          Single module evaluated for `hjem.users.jam` (and `hjem.users.root`
          on NixOS) without leaking dotfiles into non-admin users.
        '';
      };
    };
}
