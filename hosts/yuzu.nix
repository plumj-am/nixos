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
        };
      };

      # No wifi use for yuzu. Blacklisting iwlwifi frees the AX211's shared
      # WLAN/BT antenna -> no coex contention.
      boot.blacklistedKernelModules = [
        "iwlwifi"
        "iwlmvm"
      ];

      # Large disk, and the host that runs the VM tests locally: keep a wide margin.
      nix.settings.min-free = "50G";
    };
}
