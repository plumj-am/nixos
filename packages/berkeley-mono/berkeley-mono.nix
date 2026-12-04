{
  perSystem =
    { pkgs, lib, ... }:
    let
      inherit (lib.attrsets) attrValues;
      inherit (lib.lists) singleton;

      # `head.fontRevision` of both faces: 131334 / 65536 = 2.004.
      version = "2.004";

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
        requireFile {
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
      packages.berkeley-mono =
        let
          drv = pkgs.stdenvNoCC.mkDerivation {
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
              platforms = lib.platforms.all;
              sourceProvenance = singleton lib.sourceTypes.binaryNativeCode;
            };
          };
        in
        drv
        // {
          meta = drv.meta // {
            license = lib.licenses.unfree;
          };
        };
    };
}
