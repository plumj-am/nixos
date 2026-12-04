{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  # Pear | WSL | x86_64-linux | NixOS-WSL
  imports =
    singleton
    <| lib.systems.nixosSystem "pear" {
      imports = with self.nixosModules; [
        sudo-desktop
        wsl
      ];

      # hardware.facter.reportPath = ./facter/pear.json;
    };
}
