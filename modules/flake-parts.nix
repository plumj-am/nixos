{
  lib,
  config,
  ...
}:
let
  inherit (lib.lists) singleton;
in
{
  imports =
    singleton
      # NOTE: We do NOT import inputs.parts.flakeModules.modules.
      # We define the module outputs ourselves (in options/flake-parts.nix) so
      # that one flat set of `commonModules` can feed both `nixosModules` and
      # `darwinModules`.
      {
        perSystem =
          { inputs', ... }:
          {
            _module.args.pkgs = inputs'.nixpkgs.legacyPackages;
          };
      };

  config.flake.nixosModules = config.flake.commonModules or { };
  config.flake.darwinModules = config.flake.commonModules or { };
}
