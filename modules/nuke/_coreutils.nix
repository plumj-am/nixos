{ self, ... }:
{
  flake.nixosModules.nuke = self.nixosModules.nuke-coreutils;
  flake.nixosModules.nuke-coreutils =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.filesystem) baseNameOf;
      inherit (lib.lists) head singleton;
      inherit (lib.strings) replicate stringLength;
      inherit (lib.trivial) flip;
    in
    {
      system.replaceDependencies.replacements =
        let
          candidates = [
            # Not ready for use yet: <https://github.com/uutils/acl>
            # {
            #   prev = pkgs.acl;
            #   final = pkgs.uutils-acl;
            #   finalName = "u-acl";
            # }
            {
              prev = pkgs.coreutils;
              final = pkgs.uutils-coreutils-noprefix;
              finalName = "u-coreutils";
            }
            {
              prev = pkgs.coreutils-full;
              final = pkgs.uutils-coreutils-noprefix;
              finalName = "u-coreutils";
            }
            {
              prev = pkgs.diffutils;
              final = pkgs.uutils-diffutils;
              finalName = "u-diffutils";
            }
            {
              prev = pkgs.findutils;
              final = pkgs.uutils-findutils;
              finalName = "u-findutils";
            }
            {
              prev = pkgs.gnused;
              final = pkgs.uutils-sed;
              finalName = "u-sed";
            }
            # {
            #   prev = pkgs.gnutar;
            #   final = pkgs.uutils-tar;
            #   finalName = "u-tar";
            # }
            {
              prev = pkgs.hostname;
              final = pkgs.uutils-hostname;
              finalName = "u-hostname";
            }
            {
              prev = pkgs.hostname-debian;
              final = pkgs.uutils-hostname;
              finalName = "u-hostname";
            }
            {
              prev = pkgs.procps;
              final = pkgs.uutils-procps;
              finalName = "u-procps";
            }
            # Waiting for nixpkgs uutils-shadow: <https://github.com/NixOS/nixpkgs/pull/546635>
            # {
            #   prev = pkgs.su;
            #   final = pkgs.uutils-shadow;
            #   finalName = "u-shadow";
            # }
            # {
            #   prev = pkgs.shadow;
            #   final = pkgs.uutils-shadow;
            #   finalName = "u-login";
            # }
            # Not ready for use yet: <https://github.com/uutils/util-linux>
            # {
            #   prev = pkgs.util-linux;
            #   final = pkgs.uutils-util-linux;
            #   finalName = "u-util-linux";
            # }
          ];
        in
        flip map candidates (
          {
            prev,
            final,
            finalName,
          }:
          let
            # Store path name without its hash.
            oldStorePathName =
              let
                base = baseNameOf prev.outPath; # e.g. "hash-util-linux-2.42.2-bin"
                match = lib.strings.match "^[^-]+-(.*)$" base;
              in
              assert match != null;
              head match;

            name =
              let
                padding = stringLength oldStorePathName - stringLength finalName;
              in
              assert padding >= 0;
              finalName + replicate padding "_";
          in
          {
            oldDependency = prev;
            newDependency = pkgs.symlinkJoin {
              inherit name;
              paths = singleton final;
            };
          }
        );

      nixpkgs.overlays = singleton (
        final: prev:
        let
          replaceCoreutils =
            program: rest:
            prev.${program}.override {
              coreutils = final.uutils-coreutils-noprefix;
            }
            // rest;
        in
        {
          alsa-ucm-conf = replaceCoreutils "alsa-ucm-conf" { };
          bash = replaceCoreutils "bash" { };
          mangohud = replaceCoreutils "mangohud" {
            # gnugrep = final.uutils-grep; # not in nixpkgs yet
            gnused = final.uutils-sed;
          };
          # networkmanager = replaceCoreutils "network-manager" {}; # Can't be done: leads to type mismatches.
          openresolv = replaceCoreutils "openresolv" { };
          systemd = replaceCoreutils "systemd" { }; # Uses coreutils for `${coreutils}/bin/false` lol...
          systemdMinimal = replaceCoreutils "systemdMinimal" { };
        }
      );
    };
}
