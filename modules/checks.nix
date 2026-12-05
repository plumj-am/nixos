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
      inherit (lib.lists) singleton;

      sys = pkgs.stdenv.hostPlatform.system;

      nixSources = toSource {
        root = ../.;
        fileset = fileFilter (file: file.hasExt "nix") ../.;
      };

      # Evaluate NixOS configurations matching the current system e.g. x86_64-linux as checks.
      nixosMachines =
        mapAttrs' (
          name: _: nameValuePair "nixos-${name}" self.nixosConfigurations.${name}.config.system.build.toplevel
        )
        <| filterAttrs (_: host: host.class == "nixos" && host.system == sys) lib.hosts;

      # Evaluate nix-darwin configurations matching the current system e.g. aarch64-darwin as checks.
      darwinMachines =
        mapAttrs' (
          name: _:
          nameValuePair "darwin-${name}" self.darwinConfigurations.${name}.config.system.build.toplevel
        )
        <| filterAttrs (_: host: host.class == "darwin" && host.system == sys) lib.hosts;

      # Evaluate packages as checks.
      packages = mapAttrs' (n: nameValuePair "package-${n}") <| self.packages.${sys} or { };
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
      // darwinMachines
      // packages;
    };
}
