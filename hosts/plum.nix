{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
  inherit (lib.modules) mkForce;
in
{
  # Plum | server | x86_64-linux | NixOS
  imports =
    singleton
    <| lib.systems.nixosSystem "plum" {
      imports = with self.nixosModules; [
        server
        web-server

        cinny
        distributed-builder
        forgejo
        forgejo-runner
        github-runner
        github-runner-ubuntu
        freshrss-server
        gerrit
        goatcounter
        hermes-grove
        inputs-gcroot
        keeper
        matrix
        opengist
        postgres
        radicle-explorer
        renovate
        tern
        uptime-kuma
        vine
        website-plumjam
      ];

      networking.domain = lib.constants.domain;

      # Nobody stays logged in here, and the remote Tern service must answer
      # before the first login: keep jam's user manager up from boot.
      tern.remote.linger = true;

      systemInfo.disks.swap.file.size = 1024 * 8;
      disko.devices.disk.disk1.device = "/dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_102788287";

      typed.nix-conf.settings = {
        min-free = "2G";
        max-free = "10G";
      };

      # Small server.
      nix.gc.dates = mkForce "daily";
    };
}
