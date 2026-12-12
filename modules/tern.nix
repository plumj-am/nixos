{ self, ... }:
{
  # Tern, a closed-beta Stencil Labs multiplexer. Its tarball is x86_64-linux
  # only, so darwin hosts get no build.
  flake.nixosModules.desktop = self.nixosModules.tern;
  flake.nixosModules.tern =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) attrNames optionalAttrs;
      inherit (lib.lists) filter singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkBefore;
      inherit (lib.strings) concatLines;
      inherit (config) theme;

      prefix = "ctrl+g";

      flakePackages = self.packages.${pkgs.stdenv.hostPlatform.system};

      monoFont = "${theme.font.mono.name},${theme.font.monoFallback.name}";
      monoFontBold = "${theme.font.mono.name} Medium,${theme.font.monoFallback.name} Medium";
    in
    {
      # No unfree allowlist: the package opens its own gate, since a host's
      # `unfree.allowedNames` never reaches a flake-level derivation.
      #
      environment.systemPackages = singleton flakePackages.tern;

      # Tern learns the login environment by probing `$SHELL` (see
      # packages/tern/tern.nix), and it links its own ~/.local/bin/tern and
      # desktop entries to the binary it runs, so launches skip the package
      # wrapper. Give the session the login shell itself: modules/env.nix
      # already sets SHELL for PAM sessions, and the user manager needs its
      # own copy, because niri (a user service) takes its environment from
      # there, so every process it starts -- Tern included -- answers the
      # probe.
      systemd.user.settings.Manager.DefaultEnvironment = [ "SHELL=${getExe pkgs.nushell}" ];

      # The remote service can only answer before anyone logs in if jam's user
      # manager runs from boot, and that is a host's decision: a server nobody
      # logs into wants it (hosts/sloe.nix), a desktop has a session whenever
      # it is used. Off, the manager -- and the service with it -- starts at
      # the first login and stops when the last session ends. Set explicitly,
      # not with mkIf: `false` is what makes the activation switch lingering
      # off, and an unset option leaves it as `loginctl` left it.
      users.users.jam.linger = config.tern.remote.linger;

      hjemModule =
        { osConfig, config, ... }:
        {
          # `tern remote serve` is the network face of the session daemon: a
          # Tern on another machine logs in with a key from
          # /etc/ssh/authorized_keys.d/<user> and attaches to the sessions this
          # machine keeps, so its panes outlive the window and the screen.
          #
          # `tern remote install --user` writes this unit by hand, pinning a
          # store path that `nix store gc` can collect; declare it here so a
          # package bump carries the unit with it.
          #
          # Only for a user with a user manager: root's hjem user exists for
          # dotfiles and has no session to serve, and a host with another hjem
          # user (sloe's anamana) turns its manager off.
          systemd.services = optionalAttrs (config.user != "root" && config.systemd.enable) {
            tern-remote = {
              wantedBy = singleton "default.target";

              unitConfig = {
                Description = "Tern remote sessions (this user)";
                StartLimitIntervalSec = 60;
                StartLimitBurst = 10;
              };

              serviceConfig = {
                # Tern itself is the main process (the wrapper execs it), so a
                # stop signals it and it closes its sockets; the session daemon
                # it started keeps its panes.
                Type = "exec";
                # No --listen: UDP 8376 on every interface, which only the
                # tailnet reaches, because the firewall trusts ts0 alone.
                # --relay none keeps the endpoint id off Stencil's relay:
                # every client reaches this host over the tailnet instead.
                # NixOS writes a user's keys to
                # /etc/ssh/authorized_keys.d/<user>, not to
                # ~/.ssh/authorized_keys, and the user-mode policy only lists
                # keys from the file it is given: without the flag, every
                # login is refused at hello.
                #
                # No --state-dir either: its default is the config directory,
                # where the host key clients pin already lives, and
                # `tern remote doctor --host` reads this line and cannot expand
                # a specifier.
                ExecStart = "${getExe flakePackages.tern} remote serve --user --relay none --authorized-keys /etc/ssh/authorized_keys.d/${config.user}";
                Restart = "on-failure";
                RestartSec = 2;
                # Bad arguments do not fix themselves by restarting.
                RestartPreventExitStatus = 2;
                KillMode = "process";
                TimeoutStopSec = 10;
              };
            };
          };

          # Tern builds a session's first pane, and every pane it restores,
          # before its login-environment capture is known, and starts them with
          # the libc default PATH. Its login probe meets the same PATH.
          # Nushell answers the probe (`printf` is an external program), and
          # both the pane and the probe need the profile directories, so put
          # them back when they are missing -- before carapace.nu (sourced by
          # modules/nushell/completions.nix) reads $env.PATH.
          xdg.config.files."nushell/config.nu".text =
            mkBefore
              # nu
              ''
                let path = $env.PATH? | default []
                if ("/run/current-system/sw/bin" not-in $path) {
                  $env.PATH = $path | append [
                    "/run/wrappers/bin"
                    $"/etc/profiles/per-user/($nu.home-dir | path basename)/bin"
                    "/nix/var/nix/profiles/default/bin"
                    "/run/current-system/sw/bin"
                  ]
                }
              '';

          xdg.config.files."tern/settings.json" = {
            generator = pkgs.writers.writeJSON "tern-settings.json";
            type = "copy";
            value = {
              auto_update = false;
              desktop_integration = true;

              theme = "System";
              theme_dark = "dark-gruvbox";
              theme_light = "light-honeycomb"; # gruvbox is ass, way too yellow
              reduce_motion = "system";
              contrast = "Off"; # automatic contrast correction
              material = "Glass";
              opacity = 70;
              blur = 0;
              padding_x = 6;
              padding_y = 6;

              antialias = true;
              msaa = "off";
              sync_to_display = false;
              frames_queued = 1;

              layout = "Rail";
              status_bar = true;
              density = "Compact";
              pane_headers = "Never";
              system_title_bar = true;

              widget_look = "plain";
              widgets = [
                {
                  id = "cwd";
                  style = "path";
                }
                { id = "status"; } # plugins
                { id = "spacer"; }
                { id = "run"; }
                { id = "lines"; }
                { id = "size"; }
              ];

              native_surfaces = true;
              surface_headings = null;
              surface_diffs = "Split";
              surface_fold = false;
              surface_fold_thinking = true;
              surface_chat = "Reader";
              keep_composer_open = true;

              native_completion = true;
              native_editing = true;

              native_prompt = true;
              prompt_style = "lean";
              prompt_parts = {
                char = "lambda";
                icons = false;
                clock = "h24";
              };

              tabs = "Vertical";
              tabs_autohide = false;

              cursor.shape = null;
              cursor.blink = false;
              cursor.programs = true;

              carly.model = "@smol";
              carly.heartbeat = 10;

              clawdi = true;

              font_family = monoFont;
              font_family_bold = monoFontBold;
              font_family_italic = monoFont;
              font_family_bold_italic = monoFontBold;
              code_font = monoFont;
              browse_font = monoFont;
              editor_font = monoFont;
              ui_font = theme.font.sans.name;
              font_size = theme.font.size.normal + 1;
              font_weight = theme.font.mono.weight;

              scrollback_lines = 200000;

              copy_on_select = true;
              smooth_scroll = true;
              overscroll = true;

              link_click = "Command"; # open links with ctrl+click
              link_target = "Browser"; # open in external browser
              hyperlinks = "allow";

              clipboard_write = "allow";

              notifications = true;
              notification_filters = [ ];

              paste = {
                quote_urls_at_prompt = true;
                confirm = true;
                confirm_if_large = false;
                replace_dangerous_control_codes = false;
                replace_newline = false;
              };

              confirm_close = "running_programs";

              shell = "${getExe pkgs.nushell}";
              agent_command = "${getExe flakePackages.omp-wrapped}";

              command_lenses = false; # Disable native views for supported commands.
              program_colors = false; # Use Tern palette.
              composer_text = "Markdown";
              new_tabs = "Focused";
              new_blocks = "Shell";
              agent_placement = "split";
              cross_session_click = "switch";
              reconnect_hosts = true;
              # Serve this machine's sessions to remote clients; off, they still
              # connect but get sessions of their own.
              share_sessions = true;
              ask_to_move = true;
              prefs_width = 440;

              agents = {
                auto_acp = false;
                summon_needs_attention = true;
                notify_needs_attention = true;
                notify_turn_finished = true;
              };

              files = {
                markdown_rendered = true;
                wrap_code = false;
                wrap_prose = true;
                line_numbers = true;
                tab_width = 4;
                auto_save = "off";
                attachments = "";
              };
              file_tree = {
                open = false;
                width = 256;
                hidden = true;
                ignored = true;
                search_ignored = false;
                compact = true;
                reveal = true;
                preview_click = false;
              };
              git = {
                auto_fetch_minutes = 0;
                auto_prune = true;
                default_branch_name = "master";
                pull_mode = "FastForward";
                initial_commits = 500;
                lazy_load_commits = true;
                profiles = [ ];
                profile = null;
                use_local_ssh_agent = true;
                ssh_private_key = "~/.ssh/id";
                ssh_public_key = "~/.ssh/id.pub";
                external_editor = "${getExe pkgs.steelix}";
                gpg_program = "";
                gpg_key_id = "";
                sign_commits_by_default = true;
                sign_tags_by_default = true;
                notify_operation_success = true;
                notify_operation_failure = true;
                use_git_executable = true;
                git_executable = "${getExe pkgs.gitMinimal}";
                show_commit_author = false;
                show_commit_date = true;
                show_commit_sha = true;
                encoding = "Utf8";
                sidebar_folded = [ ];
                ref_column_width = 180.0;
                graph_column_width = null;
                message_column_width = 420.0;
                inspector_width = 360.0;
                diff_split = true;
                diff_file_view = false;
                diff_hunk_view = false;
                diff_wrap = false;
                diff_whitespace = "Exact";
                path_tree = false;
                ai_model = "";
              };

              sqlite = { };

              notebook = { };

              keymap = "tmux";
              keymap_prefix = prefix;
              swap_ctrl_cmd = false;
              option_as_alt = "auto";
              keybinds = {
                "${prefix}>left" = [ ];
                "ctrl+alt+shift+left" = [ ];
                "alt+h" = "focus_pane:left";
                "${prefix}>down" = [ ];
                "ctrl+alt+shift+down" = [ ];
                "alt+j" = "focus_pane:down";
                "${prefix}>up" = [ ];
                "ctrl+alt+shift+up" = [ ];
                "alt+k" = "focus_pane:up";
                "${prefix}>right" = [ ];
                "ctrl+alt+shift+right" = [ ];
                "alt+l" = "focus_pane:right";

                "ctrl+alt+h" = "move_pane:left";
                "ctrl+alt+j" = "move_pane:down";
                "ctrl+alt+k" = "move_pane:up";
                "ctrl+alt+l" = "move_pane:right";

                "ctrl+alt+shift+h" = "resize_pane:left";
                "ctrl+alt+shift+j" = "resize_pane:down";
                "ctrl+alt+shift+k" = "resize_pane:up";
                "ctrl+alt+shift+l" = "resize_pane:right";

                "${prefix}>z" = [ ];
                "ctrl+shift+r" = [ ];
                "alt+f" = "zoom";

                "alt+shift+=" = "increase_font_size";
                "alt+shift+-" = "decrease_font_size";
                "ctrl+=" = "increase_font_size";
                "ctrl+shift+-" = "decrease_font_size";
                "ctrl+shift+delete" = "reset_font_size";

                "${prefix}>p" = [ ];
                "ctrl+shift+left" = [ ];
                "alt+shift+k" = "previous_tab_across_sessions";

                "${prefix}>n" = [ ];
                "ctrl+shift+right" = [ ];
                "alt+shift+j" = "next_tab_across_sessions";

                "${prefix}>ctrl+d" = "split_down";
                "${prefix}>ctrl+r" = "split_right";
                "${prefix}>x" = "close_pane";

                "${prefix}>shift+r" = "rename_tab";
                "${prefix}>b" = "toggle_sidebar";
                "${prefix}>shift+X" = "close_tab";

                "alt+ctrl+h" = "move_pane:left";
                "alt+ctrl+j" = "move_pane:down";
                "alt+ctrl+k" = "move_pane:up";
                "alt+ctrl+l" = "move_pane:right";

                "${prefix}>ctrl+p" = "palette";
                "ctrl+shift+p" = "palette";
                "${prefix}>:" = "palette";

                "${prefix}>i" = "inbox";
                "ctrl+shift+i" = "inbox";

                "${prefix}>a" = "plugin.jj.open";
                "${prefix}>shift+a" = "plugin.jj.create";
                "${prefix}>alt+a" = "plugin.jj.remove";

                "${prefix}>l" = "plugin.ide.layout";

                "${prefix}>g" = "plugin.tools.jjui";
                "${prefix}>d" = "plugin.tools.hunk";
                "${prefix}>c" = "plugin.tools.copse";
              };
            };
          };

          # The hosts `tern remote` offers to attach to: every other host with
          # `tern = true` in `libs/hosts.nix`, avoiding cross-host evaluation.
          xdg.config.files."tern/hosts".text =
            concatLines
            <| filter (name: name != osConfig.networking.hostName && lib.hosts.${name}.tern)
            <| attrNames lib.hosts;

          xdg.config.files."tern/clawdi/settings.json" = {
            generator = pkgs.writers.writeJSON "tern-clawdi-settings.json";
            value = {
              petPosition = {
                x = 1700.0;
                y = -90.0;
              };
              petSize = 20;
              skin = "cat";
              stretchIntervalMin = 9999; # idk how to turn it off
              taskCompleteSoundVolume = 0.0;
            };
          };

          xdg.config.files."tern/clawdi/pattern.json" = {
            generator = pkgs.writers.writeJSON "tern-clawdi-pattern.json";
            value = {
              baseColor = "#1A1A1A";
              body = [ ];
              earL = [ ];
              earR = [ ];
              eyeBgColor = "#FFFFFF";
              eyeColor = "#1A1A1A";
              eyeColorLeft = "#1A1A1A";
              eyeColorRight = "#1A1A1A";
              head = [ ];
              legFl = [ ];
              legFr = [ ];
              legRl = [ ];
              legRr = [ ];
              oddEye = false;
              outlineColor = "#FFFFFF";
              selectedPresetId = "black-cat";
              tail = [ ];
            };
          };

          xdg.config.files."tern/carly/HEARTBEAT.md".text = # markdown
            ''
              - Tell me if a pane shows a build failure, say which.
              - If an agent has stopped but has unread advisor notices, tell it to check them.
              - If an agent has stopped due to an error, tell it to "continue", say which. If the
                error occurs >3 times consecutively with no progress made, notify me.
            '';

          # tern reads ~/.config/tern/plugins/<id>/ for a plugin.toml plus the
          # entries it names; the directory comes from the key, not the source.
          xdg.config.files."tern/plugins/ide/plugin.toml".source =
            "${flakePackages.tern-ide-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/ide/init.luau".source = "${flakePackages.tern-ide-plugin}/init.luau";

          xdg.config.files."tern/plugins/jj/plugin.toml".source =
            "${flakePackages.tern-jj-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/jj/init.luau".source = "${flakePackages.tern-jj-plugin}/init.luau";

          xdg.config.files."tern/plugins/jj/window.luau".source =
            "${flakePackages.tern-jj-plugin}/window.luau";

          xdg.config.files."tern/plugins/tools/plugin.toml".source =
            "${flakePackages.tern-tools-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/tools/init.luau".source =
            "${flakePackages.tern-tools-plugin}/init.luau";

          xdg.config.files."tern/plugins/links/plugin.toml".source =
            "${flakePackages.tern-links-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/links/init.luau".source =
            "${flakePackages.tern-links-plugin}/init.luau";

          xdg.config.files."tern/plugins/tab-status/plugin.toml".source =
            "${flakePackages.tern-tab-status-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/tab-status/init.luau".source =
            "${flakePackages.tern-tab-status-plugin}/init.luau";

          xdg.config.files."tern/plugins/agent-status/plugin.toml".source =
            "${flakePackages.tern-agent-status-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/agent-status/init.luau".source =
            "${flakePackages.tern-agent-status-plugin}/init.luau";

          xdg.config.files."tern/plugins/copse-status/plugin.toml".source =
            "${flakePackages.tern-copse-status-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/copse-status/init.luau".source =
            "${flakePackages.tern-copse-status-plugin}/init.luau";

          xdg.config.files."tern/plugins/custom-rail-style/plugin.toml".source =
            "${flakePackages.tern-custom-rail-style}/plugin.toml";

          xdg.config.files."tern/plugins/custom-rail-style/init.luau".source =
            "${flakePackages.tern-custom-rail-style}/init.luau";

          xdg.config.files."tern/plugins/custom-rail-style/tern-custom-rail-style.css".source =
            "${flakePackages.tern-custom-rail-style}/tern-custom-rail-style.css";

          xdg.config.files."tern/plugins/chime/plugin.toml".source =
            "${flakePackages.tern-chime-plugin}/plugin.toml";

          xdg.config.files."tern/plugins/chime/sounds.toml" = {
            generator = pkgs.writers.writeTOML "tern-plugins-chime-sounds.toml";
            value = {
              only_unfocused = false;
              min_seconds = 30; # for shell command notifications

              alert = "sounds/alert.wav";
              yield = "sounds/yield.wav";
              done = "sounds/done.wav";
            };
          };

          xdg.config.files."tern/plugins/chime/src/window.luau".source =
            "${flakePackages.tern-chime-plugin}/src/window.luau";

          xdg.config.files."tern/plugins/chime/scripts/play.vbs".source =
            "${flakePackages.tern-chime-plugin}/scripts/play.vbs";

          xdg.config.files."tern/plugins/chime/sounds/alert.wav".source =
            "${flakePackages.tern-chime-plugin}/sounds/alert.wav";

          xdg.config.files."tern/plugins/chime/sounds/done.wav".source =
            "${flakePackages.tern-chime-plugin}/sounds/done.wav";

          xdg.config.files."tern/plugins/chime/sounds/yield.wav".source =
            "${flakePackages.tern-chime-plugin}/sounds/yield.wav";
        };
    };
}
