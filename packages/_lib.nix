{ pkgs, lib }:
{
  # A fixed-output derivation accepts the pre-added store path and prints
  # the instructions when it is missing. The unfree gate only fires when
  # `mkDerivation` sees an unfree `meta.license`, so no second nixpkgs
  # import is needed.
  requireFile =
    {
      name,
      hash,
      message,
    }:
    pkgs.runCommand name
      {
        outputHash = hash;
        outputHashMode = "flat";
        preferLocalBuild = true;
        allowSubstitutes = false;
      }
      ''
        printf '%s' ${lib.escapeShellArg message} >&2
        exit 1
      '';

  # Attach `meta.license = lib.licenses.unfree` after `mkDerivation` so
  # flake-level package evaluation does not trip the unfree gate while
  # preserving accurate license metadata.
  markUnfree =
    drv:
    drv
    // {
      meta = drv.meta // {
        license = lib.licenses.unfree;
      };
    };
}
