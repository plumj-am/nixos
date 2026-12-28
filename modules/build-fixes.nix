{ lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  flake.commonModules.default = {
    nixpkgs.overlays = singleton (
      _final: prev:
      let
        # Cargo 1.100 writes integration test binaries to
        # `target/<triple>/release/build/<package>/<hash>/out`, while uutils'
        # suite derives the helper path from `current_exe()`. Link the helper
        # where the suite looks, so its `-exec` tests can run.
        findutilsCheck = ''
          runHook preCheck

          target=$(rustc -vV | sed --silent 's|^host: ||p')
          cargo test --no-run -j "$NIX_BUILD_CORES" --profile release --target "$target" --offline
          for out_dir in target/*/release/build/findutils/*/out; do
            [[ -d $out_dir ]] || continue
            ln --symbolic --force ../../../../testing-commandline "$out_dir/testing-commandline"
          done
          cargo test -j "$NIX_BUILD_CORES" --profile release --target "$target" --offline -- $checkFlags

          runHook postCheck
        '';
      in
      {
        uutils-findutils = prev.uutils-findutils.overrideAttrs (_: {
          checkPhase = findutilsCheck;
        });
      }
    );
  };
}
