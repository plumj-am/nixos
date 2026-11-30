{
  perSystem =
    { pkgs, lib, ... }:
    let
      inherit (lib.attrsets) attrValues;
      inherit (lib.lists) elem singleton;
      inherit (lib.strings) getName;

      # `head.fontRevision` of both faces: 131334 / 65536 = 2.004.
      version = "2.004";

      # Flake packages build against the flake-level pkgs, not the host's, so
      # the host's `unfree.allowedNames` never reaches this derivation. The
      # gate binds at nixpkgs import time and `pkgs.extend` cannot open it, so
      # re-import with an allowlist for this package alone.
      unfreePkgs = import pkgs.path {
        hostPlatform = pkgs.stdenv.hostPlatform;
        inherit (pkgs.stdenv.hostPlatform) system;
        config = pkgs.config // {
          # `requireFile` marks itself unfree, and its name is the filename.
          allowUnfreePredicate =
            name:
            elem (getName name) [
              "berkeley-mono-nerd-font"
              "BerkeleyMonoNerdFont-Regular.ttf"
              "BerkeleyMonoNerdFont-Medium.ttf"
            ];
        };
      };

      # Berkeley Mono is a paid font from https://usgraphics.com and neither it
      # nor the Nerd Fonts patch may be redistributed. The owner adds each
      # download to the store; `requireFile` turns each one into a fixed-output
      # path.
      #
      # For a new release:
      #
      #   nix hash file --type sha256 --base64 ~/Downloads/<file>
      #   nix-store --add-fixed sha256 ~/Downloads/<file>
      #
      # then update its hash below.
      requireSource =
        { file, hash }:
        unfreePkgs.requireFile {
          name = file;
          inherit hash;
          message = ''
            ${file} ships with Berkeley Mono, a paid font.

            Buy it at https://usgraphics.com, then add the file to the store:

              nix-store --add-fixed sha256 ~/Downloads/${file}
          '';
        };

      sources = {
        regular = requireSource {
          file = "BerkeleyMonoNerdFont-Regular.ttf";
          hash = "sha256-xqJdOzvzZu2qSCzJC43HDBIgnMwtMbI7NFVs2cF4FKg=";
        };
        medium = requireSource {
          file = "BerkeleyMonoNerdFont-Medium.ttf";
          hash = "sha256-yWxq57l4nKQ0Hfve5au40ToPOtMzSXnau6K1OLhUC0g=";
        };
      };
    in
    {
      packages.berkeley-mono = unfreePkgs.stdenvNoCC.mkDerivation {
        pname = "berkeley-mono-nerd-font";
        inherit version;

        # Nothing to unpack: each source is already the TTF file itself.
        srcs = attrValues sources;
        dontUnpack = true;
        dontConfigure = true;
        dontBuild = true;

        installPhase = ''
          runHook preInstall

          install -Dm644 ${sources.regular} \
            "$out/share/fonts/truetype/BerkeleyMonoNerdFont-Regular.ttf"
          install -Dm644 ${sources.medium} \
            "$out/share/fonts/truetype/BerkeleyMonoNerdFont-Medium.ttf"

          runHook postInstall
        '';

        meta = {
          description = "Berkeley Mono Nerd Font (Regular and Medium)";
          homepage = "https://usgraphics.com/products/berkeley-mono";
          # A commercial licence covers the owner's machines only.
          license = lib.licenses.unfree;
          platforms = lib.platforms.all;
          sourceProvenance = singleton lib.sourceTypes.binaryNativeCode;
        };
      };
    };
}
