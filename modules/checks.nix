{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.attrsets) filterAttrs mapAttrs' nameValuePair;
      inherit (lib.fileset) fileFilter toSource;
      inherit (lib.lists) elem singleton;

      sys = pkgs.stdenv.hostPlatform.system;

      nixSources = toSource {
        root = ../.;
        fileset = fileFilter (file: file.hasExt "nix") ../.;
      };

      # Evaluate NixOS configurations matching the current system e.g. x86_64-linux as checks.
      nixosMachines =
        mapAttrs' (
          name: nixosConfig: nameValuePair "nixos-${name}" nixosConfig.config.system.build.toplevel
        )
        <| filterAttrs (_: config: config.pkgs.stdenv.hostPlatform.system == sys) self.nixosConfigurations;

      # Evaluate packages as checks.
      # Need to fix IFD in rsh.
      blacklistPackages = [ ];
      packages =
        mapAttrs' (n: nameValuePair "package-${n}")
        <| filterAttrs (n: _: !(elem n blacklistPackages))
        <| self.packages.${sys} or { };
    in
    {
      checks = {
        statix =
          pkgs.runCommand "statix-check"
            {
              nativeBuildInputs = singleton pkgs.statix;
            }
            ''
              cat > statix.toml <<'EOF'
              disabled = [ "repeated_keys" ]
              EOF
              export STATIX_CONFIG=$(realpath statix.toml)
              statix check ${nixSources}
              touch $out
            '';

        deadnix =
          pkgs.runCommand "deadnix-check"
            {
              nativeBuildInputs = singleton pkgs.deadnix;
            }
            ''
              deadnix --fail ${nixSources}
              touch $out
            '';
      }
      // nixosMachines
      // packages;
    };
}
