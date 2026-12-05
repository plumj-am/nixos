{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.hjem;
  flake.nixosModules.hjem =
    {
      inputs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) optional singleton;

      userImports = optional (config.hjemModule != null) config.hjemModule;
    in
    {
      imports = singleton inputs.hjem.nixosModules.default;

      hjem.users = {
        jam.imports = userImports;
        root.imports = userImports;
      };
    };

  flake.darwinModules.default = self.darwinModules.hjem;
  flake.darwinModules.hjem =
    {
      inputs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) optional singleton;
    in
    {
      imports = singleton inputs.hjem.darwinModules.default;

      hjem.users.jam.imports = optional (config.hjemModule != null) config.hjemModule;
    };
}
