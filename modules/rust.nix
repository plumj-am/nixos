{ self, ... }:
{
  flake.commonModules.desktop = self.commonModules.rust;
  flake.commonModules.rust =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.constants) rustComponents;
    in
    {
      environment.variables.CARGO_NET_GIT_FETCH_WITH_CLI = "true";

      environment.systemPackages = [
        (inputs.fenix.packages.${pkgs.stdenv.hostPlatform.system}.complete.withComponents rustComponents)
        pkgs.bacon
        pkgs.cargo-binstall
        pkgs.cargo-careful
        pkgs.cargo-deny
        pkgs.cargo-generate
        pkgs.cargo-machete
        pkgs.cargo-nextest
        pkgs.cargo-outdated
        pkgs.cargo-workspaces
        pkgs.evcxr
        pkgs.kondo
      ];

      hjemModule = {
        environment.sessionVariables.CARGO_NET_GIT_FETCH_WITH_CLI = "true";

        xdg.config.files."rustfmt/rustfmt.toml" = {
          generator = pkgs.writers.writeTOML "rustfmt-rustfmt.toml";
          # $schema = "https://www.schemastore.org/rustfmt.json"
          value = {
            attr_fn_like_width = 80;
            condense_wildcard_suffixes = true;
            doc_comment_code_block_width = 100;
            edition = "2024";
            enum_discrim_align_threshold = 60;
            force_multiline_blocks = true;
            format_code_in_doc_comments = true;
            format_macro_matchers = true;
            format_strings = true;
            group_imports = "StdExternalCrate";
            hex_literal_case = "Upper";
            imports_granularity = "Crate";
            imports_layout = "Vertical";
            inline_attribute_width = 60;
            match_block_trailing_comma = true;
            max_width = 100;
            newline_style = "Unix";
            normalize_comments = true;
            normalize_doc_attributes = true;
            overflow_delimited_expr = true;
            struct_field_align_threshold = 60;
            style_edition = "2024";
            tab_spaces = 3;
            unstable_features = true;
            use_field_init_shorthand = true;
            use_try_shorthand = true;
            wrap_comments = true;
          };
        };
      };
    };

  flake.nixosModules.default = self.nixosModules.kondo;
  flake.nixosModules.kondo =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) optional;
      inherit (lib.meta) getExe;
      inherit (lib.strings) concatStringsSep;

      withHermes = config.services.hermes-agent.enable or false;
      withKeeper = config.services.keeper.enable or false;
      withRenovate = config.services.renovate.enable or false;

      dirs = [
        "/home"
        "/root"
      ]
      ++ optional withHermes config.services.hermes-agent.workingDirectory
      ++ optional withKeeper config.services.keeper.state_dir
      ++ optional withRenovate config.services.renovate.settings.baseDir;
    in
    {
      systemd-nix.units = {
        "kondo-wipe.service" = {
          Unit.Description = "Clean project build outputs with kondo";

          Service = {
            Type = "oneshot";
            Nice = 19;
            IOSchedulingClass = "idle";
            ExecStart = "${getExe pkgs.kondo} --all --same-filesystem --older 2d ${concatStringsSep " " dirs}";
          };
        };

        "kondo-wipe.timer" = {
          Unit.Description = "Run kondo on boot and weekly";

          Timer = {
            OnBootSec = "2min";
            OnCalendar = "Sun *-*-* 16:00:00";
            Persistent = true;
          };

          Install.WantedBy = "timers.target";
        };
      };
    };

  flake.darwinModules.desktop = self.darwinModules.rust;
  flake.darwinModules.rust =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.strings) makeLibraryPath;
    in
    {
      environment.variables.LIBRARY_PATH = makeLibraryPath <| singleton pkgs.libiconv;
    };
}
