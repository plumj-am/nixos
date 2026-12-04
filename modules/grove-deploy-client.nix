{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.grove-deploy-client;
  flake.nixosModules.grove-deploy-client =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;

      grovePkgs = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      imports = singleton inputs.grove.nixosModules.deploy;

      # `eval_user = null` runs Nix as root, which reads the root-only
      # `access-tokens` for pinned-mode fetches of the private flake.
      services.deploy = {
        enable = true;
        package = grovePkgs.deploy;
        eval_user = null;
      };
    };
}
