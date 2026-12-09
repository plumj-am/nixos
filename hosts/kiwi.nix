{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
  inherit (lib.modules) mkForce;
in
{
  # Kiwi | server | x86_64-linux | NixOS
  imports =
    singleton
    <| lib.systems.nixosSystem "kiwi" {
      imports = with self.nixosModules; [
        server
        web-server

        hermes-radka
        website-radka
      ];

      networking.domain = "dr-radka.pl";

      systemInfo = {
        disks.swap.file = {
          path = "/swapfile";
          size = 1024 * 2;
        };
      };

      # Deploy builds need several GB, kiwi only has 37G. The default unbounded
      # max-free made the daemon GC wipe build inputs mid-run.
      #
      # Disable local builds so every build goes to the distributed builders instead.
      nix.settings = {
        min-free = "1G";
        max-free = "4G";
        max-jobs = mkForce 0;
      };
    };
}
