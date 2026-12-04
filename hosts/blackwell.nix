{
  self,
  lib,
  ...
}:
let
  inherit (lib.lists) singleton;
in
{
  # Blackwell | server | x86_64-linux | NixOS
  imports =
    singleton
    <| lib.systems.nixosSystem "blackwell" {
      imports = with self.nixosModules; [
        server

        # distributed-builder
      ];

      systemInfo = {
        # distributedBuilder.speedFactor = 1;

        disks.swap.file = {
          path = "/swapfile";
          size = 1024 * 2;
        };
      };

      # hardware.facter.reportPath = ./facter/blackwell.json;
    };
}
