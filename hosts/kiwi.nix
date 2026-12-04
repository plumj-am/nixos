{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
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
    };
}
