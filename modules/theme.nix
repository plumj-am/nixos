{
  self,
  lib,
  ...
}:
let
  inherit (lib.attrsets)
    genAttrs
    mapAttrs
    ;

  gruvboxColors = {
    dark = {
      base00 = "1d2021";
      base01 = "3c3836";
      base02 = "504945";
      base03 = "665c54";
      base04 = "bdae93";
      base05 = "d5c4a1";
      base06 = "ebdbb2";
      base07 = "fbf1c7";
      base08 = "fb4934";
      base09 = "fe8019";
      base0A = "fabd2f";
      base0B = "b8bb26";
      base0C = "8ec07c";
      base0D = "83a598";
      base0E = "d3869b";
      base0F = "d65d0e";
    };
    light = {
      base00 = "f9f5d7";
      base01 = "ebdbb2";
      base02 = "d5c4a1";
      base03 = "bdae93";
      base04 = "665c54";
      base05 = "504945";
      base06 = "3c3836";
      base07 = "282828";
      base08 = "9d0006";
      base09 = "af3a03";
      base0A = "b57614";
      base0B = "79740e";
      base0C = "427b58";
      base0D = "076678";
      base0E = "8f3f71";
      base0F = "d65d0e";
    };
  };

  mkThemeConfig =
    {
      pkgs,
      variant,
    }:
    let
      isDark = variant == "dark";

      colors = gruvboxColors.${variant};

      palettes = mapAttrs (_: v: mapAttrs (_: c: "#${c}") v) gruvboxColors;

      fonts = {
        mono = {
          iosevka = {
            name = "Iosevka Nerd Font Mono";
            family = "Iosevka";
            package = pkgs.nerd-fonts.iosevka;
            weight = 400;
          };
          maple-mono = {
            name = "Maple Mono NF";
            family = "Maple Mono";
            package = pkgs.maple-mono.NF;
            weight = 300;
          };
          departure-mono = {
            name = "DepartureMono Nerd Font Mono";
            family = "Departure Mono";
            package = pkgs.nerd-fonts.departure-mono;
            weight = 400;
          };
          shure-tech-mono = {
            name = "Shure Tech Nerd Font Mono";
            family = "Shure Tech Mono";
            package = pkgs.nerd-fonts.shure-tech-mono;
            weight = 400;
          };
          hasklug = {
            name = "Hasklug Nerd Font Mono";
            family = "Hasklug";
            package = pkgs.nerd-fonts.hasklug;
            weight = 400;
          };
          fira-code = {
            name = "FiraCode Nerd Font Mono";
            family = "FiraCode";
            package = pkgs.nerd-fonts.fira-code;
            weight = 400;
          };
          berkeley-mono = {
            name = "BerkeleyMono Nerd Font";
            family = "Berkeley Mono";
            package = self.packages.${pkgs.stdenv.hostPlatform.system}.berkeley-mono;
            weight = 400;
          };
        };
        sans = {
          lexend = {
            name = "Lexend";
            family = "Lexend";
            package = pkgs.lexend;
            weight = 400;
          };
        };
      };

      designSystem = {
        font = {
          size = {
            tiny = 9;
            small = 10;
            normal = 12;
            medium = 14;
            big = 16;
          };

          mono = fonts.mono.berkeley-mono;
          monoFallback = fonts.mono.maple-mono;
          sans = fonts.sans.lexend;
        };

        radius = {
          tiny = 1;
          small = 2;
          normal = 4;
          big = 8;
        };

        border = {
          small = 2;
          normal = 4;
        };

        margin = {
          small = 4;
          normal = 8;
        };

        padding = {
          tiny = 2;
          small = 4;
          normal = 8;
        };
      };

      apps = {
        vivid = {
          dark = "gruvbox-dark";
          light = "gruvbox-light";
        };

        nushell = {
          dark = "dark-theme";
          light = "light-theme";
        };

        mitos = {
          dark = "gruvbox_dark_hard";
          light = "gruvbox_light_hard";
        };

        bat = {
          dark = "gruvbox-dark";
          light = "gruvbox-light";
        };

        gtk = {
          dark = {
            name = "Gruvbox-Dark";
            package = pkgs.gruvbox-dark-gtk;
          };
          light = {
            name = "Adwaita";
            package = pkgs.gnome-themes-extra;
          };
        };

        qt = {
          dark = {
            name = "adwaita-dark";
            platformTheme = "gnome";
          };
          light = {
            name = "adwaita";
            platformTheme = "gnome";
          };
        };

        icons = {
          dark = {
            name = "Gruvbox-Plus-Dark";
            package = pkgs.gruvbox-plus-icons;
          };
          light = {
            name = "Papirus-Light";
            package = pkgs.papirus-icon-theme;
          };
        };
      };

      getAppTheme = program: apps.${program}.${variant};
    in
    {
      inherit
        apps
        colors
        designSystem
        getAppTheme
        isDark
        palettes
        variant
        ;
    };
in
{
  flake.commonModules.default = self.commonModules.theme;
  flake.commonModules.theme =
    { pkgs, config, ... }:
    let
      theme = mkThemeConfig {
        inherit pkgs;
        variant = config.themeMode;
      };
      themedApps = [
        "icons"
        "vivid"
        "nushell"
        "mitos"
        "bat"
        "gtk"
        "qt"
      ];
    in
    {
      config = {
        theme =
          theme.designSystem
          // {
            inherit (theme)
              apps
              colors
              isDark
              palettes
              variant
              ;

            withHash = mapAttrs (_: v: "#${v}") theme.colors;
          }
          // genAttrs themedApps theme.getAppTheme;
      };
    };

  flake.nixosModules.desktop = self.nixosModules.theme-config;
  flake.nixosModules.theme-config =
    {
      lib,
      config,
      ...
    }:
    {
      imports = [
        self.nixosModules.theme-variants
        self.nixosModules.theme-extra-fonts
        self.nixosModules.theme-extra-scripts
      ];

      environment.systemPackages = lib.attrsets.collect lib.attrsets.isDerivation config.theme.apps;
    };

  flake.darwinModules.desktop = self.darwinModules.theme-extra-fonts;

  # The base system is the light variant; build dark as a specialisation so a
  # theme switch picks an already built system instead of rebuilding. `tt`
  # activates either with `rebuild --specialisation <mode>`; light resolves
  # to the base toplevel.
  flake.nixosModules.theme-variants =
    { lib, config, ... }:
    let
      inherit (lib.modules) mkForce;
      inherit (lib.strings) toJSON;
    in
    {
      # Runtime mirror of the active variant. Read by `theme`; being a
      # build output it always matches the running system.
      environment.etc."theme.json".text = toJSON {
        mode = config.themeMode;
        colors = config.theme.withHash;
      };

      specialisation.dark.configuration.themeMode = mkForce "dark";
    };

  flake.nixosModules.theme-extra-fonts =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (config.theme.font) mono monoFallback sans;
    in
    {
      console = {
        earlySetup = true;
        font = "Lat2-Terminus16";
        packages = singleton pkgs.terminus_font;
      };

      fonts.fontconfig.enable = true;

      fonts.packages = [
        sans.package

        mono.package
        monoFallback.package
        pkgs.nerd-fonts.symbols-only
        pkgs.noto-fonts
        pkgs.noto-fonts-cjk-sans
        pkgs.noto-fonts-lgc-plus
        pkgs.noto-fonts-color-emoji
      ];

      # The selected mono font may be absent or lack a requested glyph. The
      # alias keeps the primary family first and appends the fallback with the
      # same binding strength, so the fallback beats the weak DejaVu/Noto
      # families that 52-nixos-default-fonts prepends.
      fonts.fontconfig.aliases.${mono.name}.accept = singleton monoFallback.name;
    };

  flake.darwinModules.default = self.darwinModules.theme-extra-fonts;
  flake.darwinModules.theme-extra-fonts =
    { pkgs, config, ... }:
    {
      fonts.packages = [
        config.theme.font.mono.package
        config.theme.font.monoFallback.package
        config.theme.font.sans.package
        pkgs.noto-fonts
        pkgs.noto-fonts-cjk-sans
        pkgs.noto-fonts-lgc-plus
        pkgs.noto-fonts-color-emoji
      ];
    };

  flake.nixosModules.theme-extra-scripts =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        pkgs.awww
        self.packages.${pkgs.stdenv.hostPlatform.system}.pick-wallpaper
      ];
    };
}
