{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.typed;
  flake.nixosModules.typed =
    { inputs, lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.typed.nixosModules.default;

      typed.fstab.checkExisting = true;
      typed.tmpfiles.checkExisting = true;
    };

  flake.darwinModules.default = self.darwinModules.typed;
  flake.darwinModules.typed =
    { inputs, lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.typed.darwinModules.default;
    };
}
