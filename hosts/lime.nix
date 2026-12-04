{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  # Lime | Macbook | aarch64-darwin | nix-darwin
  imports =
    singleton
    <| lib.systems.darwinSystem "lime" {
      imports = with self.darwinModules; [
        desktop

        ai-agents
      ];
    };
}
