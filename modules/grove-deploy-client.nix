{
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

      # Direct mode: the host evaluates the grove tree it already pins, so root
      # needs no fetch credential and the generations follow the same pin.
      services.deploy = {
        enable = true;
        package = grovePkgs.deploy;
        eval_user = null;
      };

      # `toJSON` in source drops the context of a path, so the trees `deploy`
      # reads have to stay in the system closure. Flake input values already
      # carry that context.
      system.extraDependencies = [
        inputs.grove.outPath
        inputs.nixpkgs.outPath
      ];
    };
}
