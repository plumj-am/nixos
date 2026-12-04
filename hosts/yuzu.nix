{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  # Yuzu | desktop | x86_64-linux | NixOS
  imports =
    singleton
    <| lib.systems.nixosSystem "yuzu" {
      imports = with self.nixosModules; [
        desktop

        ai-agents
        comfyui
        dynamic-mac-address
        games
        # gpu-unlock # WARN: Fails on boot, need to fix.
        llama-cpp
      ];

      systemInfo = {
        disks.swap.partition = {
          path = "/dev/disk/by-label/swap";
          size = "34G";
        };
      };

      # Large disk, and the host that runs the VM tests locally: keep a wide margin.
      nix.settings.min-free = "50G";
    };
}
