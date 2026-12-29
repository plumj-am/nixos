{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
  inherit (lib.modules) mkAfter;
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

      hjemModule.xdg.config.files."niri/config.kdl".text =
        mkAfter
          # kdl
          ''
            output "ASUSTek COMPUTER INC VG259QM M1LMQS084030" {
              mode "1920x1080@279.857"
              position x=0 y=0
            }

            output "PNP(BNQ) BenQ xl2411t PAD00133SL0" {
              mode "1920x1080@60.000"
              position x=1920 y=0
            }

            workspace "games" {
              open-on-output "DP-2"
            }

            workspace "browser" {
              open-on-output "DP-1"
            }

            workspace "comms" {
              open-on-output "DP-1"
            }
          '';

      # No wifi use for yuzu. Blacklisting iwlwifi frees the AX211's shared
      # WLAN/BT antenna -> no coex contention.
      boot.blacklistedKernelModules = [
        "iwlwifi"
        "iwlmvm"
      ];

      typed.nix-conf.settings = {
        min-free = "20G";
        max-free = "40G";
      };
    };
}
