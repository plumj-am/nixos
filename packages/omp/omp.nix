{ inputs, ... }:
{
  # `omp` with env vars.
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.strings) escapeShellArg;

      system = pkgs.stdenv.hostPlatform.system;
      upstream = inputs.omp.packages.${system}.omp;
      bun2nix = inputs.omp.inputs.bun2nix.packages.${system}.bun2nix;

      # HACK: Upstream's committed `nix/bun.nix` is stale against its own `bun.lock`.
      rootPackageJson = lib.importJSON "${inputs.omp.outPath}/package.json";
      patchedDependencies = lib.mapAttrs (_: patch: "${inputs.omp.outPath}/${patch}") (
        rootPackageJson.patchedDependencies or { }
      );
      bunDeps = bun2nix.fetchBunDeps {
        bunNix = ./_bun.nix;
        overrides = bun2nix.patchedDependenciesToOverrides { inherit patchedDependencies; };
      };

      omp = upstream.overrideAttrs (_: {
        inherit bunDeps;
      });
    in
    {
      packages.omp-wrapped = pkgs.symlinkJoin {
        name = "omp";
        paths = singleton omp;
        nativeBuildInputs = singleton pkgs.makeWrapper;

        postBuild = /* bash */ ''
          wrapProgram $out/bin/omp \
            --set CARGO_BUILD_JOBS 2 \
            --suffix NIX_CONFIG $'\n' ${escapeShellArg "max-jobs = 2\ncores = 1"}
        '';

        meta.mainProgram = "omp";
      };
    };
}
