{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
  inherit (lib.modules) mkForce;
in
{
  # Sloe | server | x86_64-linux | NixOS
  imports =
    singleton
    <| lib.systems.nixosSystem "sloe" {
      imports = with self.nixosModules; [
        server
        web-server

        ai-agents
        distributed-builder
        forgejo-runner
        github-runner
        garage
        graft
        graph
        graphics
        inputs-gcroot
        home-assistant
        hermes-plumjam
        mealie
        nextcloud
        openssh-grove-systems
        rustfs
        tend
        tern
        users-grove-systems
      ];
      networking.domain = "plumj.am";

      systemInfo = {
        disks.swap.file = {
          path = "/swapfile";
          size = 1024 * 32;
        };
      };
      disko.devices.disk.disk1.device = "/dev/disk/by-id/wwn-0x5001b448b89708e0";

      # Nobody stays logged in here, and the remote Tern service must answer
      # before the first login: keep jam's user manager up from boot.
      tern.remote.linger = true;

      # Very large disk, can hold on to things for longer. The wide margin
      # matters here because garbage is only collected every two weeks.
      nix.gc = {
        options = mkForce "--delete-older-than 14d";
        dates = mkForce "*-*-01/14 00:00:00"; # Every 2 weeks.
      };
      nix.settings = {
        min-free = "20G";
        max-free = "40G";
      };
    };
}
