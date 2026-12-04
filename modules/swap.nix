{ self, ... }:
{
  flake.nixosModules.server = self.nixosModules.swapfile;
  flake.nixosModules.swapfile =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) optionalAttrs;
      inherit (lib.lists) singleton;

      cfg = config.systemInfo.disks;
    in
    {
      boot.zswap.enable = true;

      swapDevices = singleton (
        {
          device = cfg.swap.file.path;
        }
        // optionalAttrs (cfg.swap.file.size != null) {
          size = cfg.swap.file.size;
        }
      );
    };

  flake.nixosModules.desktop = self.nixosModules.swap-partition;
  flake.nixosModules.swap-partition =
    { lib, config, ... }:
    let
      inherit (lib.lists) singleton;

      cfg = config.systemInfo.disks;
    in
    {
      config = {
        boot.zswap.enable = true;
        swapDevices = singleton {
          device = cfg.swap.partition.path;
        };
      };
    };
}
