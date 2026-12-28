{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.systemd-nix;
  flake.nixosModules.systemd-nix =
    { inputs, lib, ... }:
    {
      imports = lib.lists.singleton inputs.systemd-nix.nixosModules.default;
    };
}
