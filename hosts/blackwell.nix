{
  self,
  lib,
  ...
}:
let
  inherit (lib.lists) singleton;
  inherit (lib.modules) mkForce;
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

      systemInfo.disks.swap.file.size = 1024 * 2;

      # hardware.facter.reportPath = ./facter/blackwell.json;

      # Small server.
      nix.gc.dates = mkForce "daily";
    };
}
