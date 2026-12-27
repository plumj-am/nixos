{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  # Date | laptop/server | x86_64-linux | NixOS
  imports =
    singleton
    <| lib.systems.nixosSystem "date" {
      imports = with self.nixosModules; [
        desktop

        ai-agents
        brave
        distributed-builder
        forgejo-runner
        github-runner
      ];

      systemInfo = {
        disks.swap.partition = {
          path = "/dev/disk/by-label/swap";
        };
      };

      # Nobody stays logged in here, and the remote Tern service must answer
      # before the first login: keep jam's user manager up from boot.
      tern.remote.linger = true;

      # Used as a server when not used as a laptop.
      services.logind.settings.Login = {
        HandleLidSwitch = "ignore";
        HandleLidSwitchDocked = "ignore";
        HandleLidSwitchExternalPower = "ignore";
        IdleAction = "ignore";
      };

      nix.settings = {
        min-free = "20G";
        max-free = "40G";
      };
    };
}
