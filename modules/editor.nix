{ self, ... }:
{
  flake.commonModules.default = self.commonModules.mitos;

  flake.nixosModules.default = self.nixosModules.disable-nano;
  flake.nixosModules.disable-nano = {
    programs.nano.enable = false;
  };

  flake.commonModules.mitos =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets)
        attrValues
        mapAttrs
        optionalAttrs
        ;
      inherit (lib.lists)
        elem
        findFirst
        singleton
        unique
        ;
      inherit (lib.trivial) importTOML;
      inherit (config) theme;

      oxfmtJsTsLanguages = {
        JavaScript = "js";
        JSX = "jsx";
        TSX = "tsx";
        TypeScript = "ts";
      };

      oxfmtConfigFile = pkgs.writers.writeJSON ".oxfmtrc.json" {
        "$schema" =
          "https://raw.githubusercontent.com/oxc-project/oxc/refs/heads/main/npm/oxfmt/configuration_schema.json";

        bracketSameLine = true;
        printWidth = 100;
        proseWrap = "always";
        semi = true;
        tabWidth = 3;
        useTabs = true;
      };

      oxfmtArgs = [
        "--config"
        "${oxfmtConfigFile}"
      ];

      astGrepLanguageServer = {
        name = "ast-grep";
        only-features = [
          "diagnostics"
          "code-action"
        ];
      };

      # Until this is merged: https://github.com/mitos-editor/mitos/pull/1365
      mitosLanguages = importTOML (inputs.mitos.outPath + "/languages.toml");
      starlarkFileTypes =
        let
          starlark = findFirst (language: language.name == "starlark") {
            file-types = [ ];
          } mitosLanguages.language;
        in
        unique (starlark.file-types ++ singleton "sky");

      # nixpkgs' Rust build hook sets AWS_LC_SYS_USE_SYSTEM=1, but upstream's
      # derivation does not list the AWS-LC system library.
      mitosPackage = inputs.mitos.packages.${pkgs.stdenv.hostPlatform.system}.mitos.overrideAttrs (old: {
        buildInputs = (old.buildInputs or [ ]) ++ [ pkgs.aws-lc ];
        # aws-lc-sys finds the system library through pkg-config, which
        # upstream's derivation does not include.
        nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.pkg-config ];
      });
    in
    {
      parrot.aliases.hx = "ms";

      environment.systemPackages = singleton mitosPackage;

      hjemModule = { config, ... }: {
        xdg.config.files = {
          "mitos/config.toml" = {
            generator = pkgs.writers.writeTOML "mitos-config.toml";
            value = {
              theme = if theme.isDark then "gruvbox_dark_hard" else "gruvbox_light_hard";

              editor = {
                border-style = "plain";
                breadcrumb = {
                  enable = true;
                  path = "full";
                };
                bufferline = "multiple";
                command-line.show = "auto";
                completion-timeout = 5;
                completion-replace = true;
                completion-trigger-len = 1;
                cursorline = true;
                file-picker.hidden = false;
                idle-timeout = 0;
                shell = [
                  "nu"
                  "--commands"
                ];
                trim-trailing-whitespace = true;
                true-color = true;
                statusline = {
                  mode.color = true;

                  left = [
                    "mode"
                    "spinner"
                    "debug-session"
                    "branch"
                    "file-name"
                    "read-only-indicator"
                    "file-modification-indicator"
                  ];
                  right = [
                    "code-action-hint"
                    "diagnostics"
                    "selections"
                    "register"
                    "primary-selection-length"
                    "search-position"
                    "position-percentage"
                    "position"
                    "file-encoding"
                  ];

                  diagnostics = [
                    "hint"
                    "info"
                    "warning"
                    "error"
                  ];
                };
                lsp.display-inlay-hints = true;
                inline-diagnostics = {
                  cursor-line = "hint";
                  other-lines = "disable";
                };
                end-of-line-diagnostics = "hint";
                jump-label-alphabet = "jfkdls;aurieowpqnvmcxz";
                cursor-shape = {
                  normal = "block";
                  select = "underline";
                  insert = "bar";
                };
                indent-guides = {
                  character = "▏";
                  render = true;
                };
                whitespace = {
                  characters.tab = "→";
                  render.tab = "all";
                };
                workspace-trust.trusted = singleton "~/projects/*";
              };

              keys =
                let
                  shared = {
                    # Move lines up and down. Use `z` register to avoid clobbering system or primary clipboard.
                    "C-j" = ''@X"zd"zp'';
                    "C-k" = ''@X"zdk"zP'';

                    "q" = "record_macro";
                    "@" = "replay_macro";

                    "C-x" = "select_line_above";

                    "D" = "extend_to_line_end";

                    space."B" = "vcs_blame_line";

                    space."f" = "file_picker_in_current_working_directory";
                    space."F" = "file_picker";

                    space."e" = "file_explorer_in_current_working_directory";
                    space."E" = "file_explorer";
                  };
                in
                {
                  select = shared // {
                    "A-w" = "extend_next_sub_word_start";
                    "A-b" = "extend_previous_sub_word_start";
                    "A-e" = "extend_next_sub_word_end";
                  };
                  normal = shared // {
                    "A-w" = "move_next_sub_word_start";
                    "A-b" = "move_previous_sub_word_start";
                    "A-e" = "move_next_sub_word_end";

                    "'" = {
                      label = "File Management";
                      t = {
                        label = "Touch";
                        command = "@:sh touch <C-r>%";
                      };
                      r = {
                        label = "Remove";
                        command = "@:sh rm <C-r>%";
                      };
                      k = {
                        label = "Make directory";
                        command = "@:sh mkdir <C-r>%";
                      };
                      m = {
                        label = "Move";
                        command = "@:sh mv <C-r>% <C-r>%";
                      };
                      c = {
                        label = "Copy";
                        command = "@:sh cp <C-r>% <C-r>%";
                      };
                    };
                  };

                  picker = {
                    "C-d" = "preview_scroll_down";
                    "C-u" = "preview_scroll_up";
                  };
                };
            };
          };
          "mitos/languages.toml" = {
            generator = pkgs.writers.writeTOML "mitos-languages.toml";
            value = {
              language =
                let
                  languageConfig =
                    name: ext:
                    let
                      javascript = elem ext (attrValues oxfmtJsTsLanguages);

                      languageServers =
                        if ext == "js" then
                          [
                            "deno"
                            astGrepLanguageServer
                          ]
                        else if ext == "css" then
                          [
                            "vscode-css-language-server"
                            astGrepLanguageServer
                          ]
                        else if ext == "yaml" then
                          [
                            "yaml-language-server"
                            astGrepLanguageServer
                          ]
                        else if javascript then
                          singleton "deno"
                        else
                          [ ];
                    in
                    {
                      inherit name;
                      auto-format = true;
                      formatter.command = "oxfmt";
                      formatter.args = oxfmtArgs ++ [
                        "--stdin-filepath"
                        "%{buffer_name}"
                      ];
                    }
                    // optionalAttrs (languageServers != [ ]) {
                      language-servers = languageServers;
                    };

                  oxfmtLanguages =
                    {
                      css = "css";
                      javascript = "js";
                      json = "json";
                      jsonc = "jsonc";
                      jsx = "jsx";
                      scss = "scss";
                      tsx = "tsx";
                      typescript = "ts";
                      yaml = "yaml";
                    }
                    |> mapAttrs languageConfig
                    |> attrValues;

                  baseLanguages = [
                    {
                      name = "rust";
                      auto-format = true;
                      language-servers = [
                        # {
                        #   name = "rust-analyzer";
                        #   except-features = singleton "inlay-hints";
                        # }
                        {
                          name = "rust-glancer";
                          except-features = singleton "inlay-hints";
                        }
                        astGrepLanguageServer
                      ];
                      indent = {
                        tab-width = 3;
                        unit = "   ";
                      };
                    }
                    {
                      name = "haskell";
                      auto-format = true;
                      indent = {
                        tab-width = 3;
                        unit = "   ";
                      };
                      formatter = {
                        command = "stylish-haskell";
                        args = singleton "--in-place";
                      };
                    }
                    {
                      name = "nix";
                      auto-format = true;
                      language-servers = [
                        "nil"
                        "schemix"
                        astGrepLanguageServer
                      ];
                      formatter = {
                        command = "organix";
                        args = singleton "-";
                      };
                    }
                    {
                      name = "toml";
                      auto-format = true;
                      formatter.command = "taplo";
                      formatter.args =
                        let
                          # $schema = "https://www.schemastore.org/taplo.json"
                          configFile = pkgs.writers.writeTOML "taplo.toml" {
                            formatting = {
                              align_entries = true;
                              column_width = 100;
                              compact_arrays = false;
                              reorder_inline_tables = true;
                              reorder_keys = true;
                            };

                            rule = [
                              {
                                include = [ "**/Cargo.toml" ];
                                keys = [ "package" ];
                                formatting.reorder_keys = false;
                              }
                            ];
                          };
                        in
                        [
                          "fmt"
                          "--config"
                          "${configFile}"
                          "-"
                        ];
                    }
                    {
                      name = "markdown";
                      auto-format = true;
                      formatter.command = "oxfmt";
                      formatter.args = oxfmtArgs ++ [
                        "--stdin-filepath"
                        "%{buffer_name}"
                      ];
                      language-servers = [
                        "markdown-oxide"
                        astGrepLanguageServer
                      ];
                    }
                    {
                      name = "bash";
                      language-servers = [
                        "bash-language-server"
                        astGrepLanguageServer
                      ];
                    }
                    {
                      name = "html";
                      language-servers = [
                        {
                          alternatives = [
                            "vscode-html-language-server"
                            "superhtml"
                          ];
                        }
                        astGrepLanguageServer
                      ];
                    }
                    {
                      name = "python";
                      language-servers = [
                        {
                          alternatives = [
                            "ty"
                            "basedpyright"
                            "pyright"
                            "pylsp"
                            "jedi"
                            "zuban"
                          ];
                        }
                        {
                          name = "ruff";
                          only-features = [
                            "diagnostics"
                            "code-action"
                            "format"
                          ];
                        }
                        astGrepLanguageServer
                      ];
                    }
                    {
                      name = "just";
                      formatter.command = "just-formatter";
                    }
                    {
                      name = "nu";
                      auto-format = true;
                      formatter.command = "nufmt";
                      formatter.args = [
                        "--config"
                        "${config.directory}/.config/nufmt/config.nuon"
                        "--stdin"
                      ];
                      language-servers = [
                        "nu-lsp"
                        "nu-lint"
                      ];
                      indent = {
                        tab-width = 3;
                        unit = "   ";
                      };
                    }
                    {
                      name = "lang";
                      scope = "source.lang";
                      file-types = [ "lang" ];
                      comment-tokens = [ "#" ];
                      indent = {
                        tab-width = 3;
                        unit = "   ";
                      };
                    }
                    {
                      name = "starlark";
                      file-types = starlarkFileTypes;
                    }
                  ];
                in
                oxfmtLanguages ++ baseLanguages;

              language-server = {
                nil = {
                  command = "nil";
                  config.nil = {
                    maxMemoryMB = 8192;
                    flake = {
                      autoArchive = true;
                      autoEvalInputs = true;
                    };
                    nixpkgsInputName = "nixpkgs";
                  };
                };
                schemix = {
                  command = "schemix";
                  args = singleton "lsp";
                };
                ast-grep = {
                  command = "ast-grep";
                  args = singleton "lsp";
                  required-root-patterns = [
                    "sgconfig.yml"
                    "sgconfig.yaml"
                  ];
                };

                deno = {
                  command = "deno";
                  args = singleton "lsp";

                  config.javascript = {
                    enable = true;
                    lint = true;
                    unstable = true;

                    suggest.imports.hosts."https://deno.land" = true;

                    inlayHints = {
                      enumMemberValues.enabled = true;
                      functionLikeReturnTypes.enabled = true;
                      parameterNames.enabled = "all";
                      parameterTypes.enabled = true;
                      propertyDeclarationTypes.enabled = true;
                      variableTypes.enabled = true;
                    };
                  };
                };

                rust-analyzer = {
                  config = {
                    cargo.features = "all";
                    procMacro.enable = true;
                    check.command = "clippy";
                    diagnostics = {
                      experimental.enable = true;
                      styleLints.enable = true;
                    };
                    completion = {
                      callable.snippets = "add_parentheses";

                      # <https://zed.dev/docs/languages/rust>
                      snippets.custom = {
                        "Arc::new" = {
                          postfix = "arc";
                          body = [ "Arc::new(\${receiver})" ];
                          requires = "std::sync::Arc";
                          scope = "expr";
                        };
                        "Some" = {
                          postfix = "some";
                          body = [ "Some(\${receiver})" ];
                          scope = "expr";
                        };
                        "Ok" = {
                          postfix = "ok";
                          body = [ "Ok(\${receiver})" ];
                          scope = "expr";
                        };
                        "Rc::new" = {
                          postfix = "rc";
                          body = [ "Rc::new(\${receiver})" ];
                          requires = "std::rc::Rc";
                          scope = "expr";
                        };
                        "Box::pin" = {
                          postfix = "boxpin";
                          body = [ "Box::pin(\${receiver})" ];
                          requires = "std::boxed::Box";
                          scope = "expr";
                        };
                        "vec!" = {
                          postfix = "vec";
                          body = [ "vec![\${receiver}]" ];
                          description = "vec![]";
                          scope = "expr";
                        };
                      };
                    };
                  };
                };

                rust-glancer = {
                  command = "rust-glancer";
                  args = singleton "lsp";
                  config = {
                    cargo = {
                      allFeatures = true;
                      noDefaultFeatures = false;
                      features = [ ];
                      overrides = [ ];
                    };
                    cfg = {
                      test = true;
                      atoms = [ ];
                    };
                    diagnostics = {
                      onStartup = true;
                      onSave = true;
                      command = "clippy";
                      cargoArguments = singleton "--workspace";
                      extraEnv = { };
                    };
                    sysroot.discovery = "auto";
                  };
                };

                haskell-language-server = {
                  config.haskell = {
                    plugin = {
                      hlint.globalOn = true;
                    };
                    cabalFormattingProvider = "cabal-fmt";
                    formattingProvider = "fourmolu";
                  };
                };
              };
            };
          };

          # Hard gruvbox variants from Helix.
          "mitos/themes/gruvbox_dark_hard.toml".text = # toml
            ''
              inherits = "gruvbox"

              "ui.cursor.primary" = { modifiers = ["reversed"] }
              "ui.cursor.match"   = { bg = "bg2" }
              "diagnostic.error"  = { underline = { color = "red0", style = "curl" } }

              [palette]
              bg0 = "#1d2021" # main background
            '';

          "mitos/themes/gruvbox_light_hard.toml".text = # toml
            ''
              inherits = "gruvbox_light"

              [palette]
              bg0 = "#f9f5d7" # main background
            '';

          "nufmt/config.nuon".text = # nuon
            ''
              {
                indent: 3
                indent_char: "space"
                line_length: 100
                margin: 1
              }
            '';

          "nu-lint.toml" = {
            generator = pkgs.writers.writeTOML "nu-lint.toml";
            value = {
              max_pipeline_length = 60;
              pipeline_placement = "start";
              explicit_optional_access = true;

              rules = {
                check_typed_flag_before_use = "off";
                print_and_return_data = "off";
                max_function_body_length = "off";
                error_make_for_non_fatal = "off";
                exit_only_in_main = "off";
                dont_mix_different_effects = "off";
                redundant_ignore = "off";
                string_may_be_bare = "off";
                max_positional_params = "off";
              };
            };
          };
        };
      };
    };

  flake.commonModules.desktop = self.commonModules.editor-extra;
  flake.commonModules.editor-extra =
    {
      inputs,
      pkgs,
      ...
    }:
    {
      environment.systemPackages = [
        # Structural linting
        pkgs.ast-grep

        # Rust
        # rust-analyzer is in commonModules/rust.nix
        inputs.rust-glancer.packages.${pkgs.stdenv.hostPlatform.system}.rust-glancer
        pkgs.lldb
        pkgs.leptosfmt

        # Assembler
        pkgs.asm-lsp

        # TypeScript etc.
        # deno kept for its LSP; formatting goes through oxfmt.
        pkgs.deno
        pkgs.oxfmt

        # Nix
        pkgs.nil
        inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.organix
        inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.schemix

        # YAML
        pkgs.yaml-language-server

        # JSON
        pkgs.vscode-json-languageserver

        # TOML
        pkgs.taplo

        # Svelte
        pkgs.svelte-language-server

        # SQL
        pkgs.sqruff

        # Markdown
        pkgs.markdown-oxide

        # Just
        pkgs.just-lsp

        # Haskell
        pkgs.fourmolu
        pkgs.stylish-haskell
        pkgs.haskell-language-server

        # Nushell
        pkgs.nu-lint
        pkgs.nufmt
      ];
    };

  flake.nixosModules.desktop = self.nixosModules.mitos-reload;
  flake.nixosModules.mitos-reload =
    { pkgs, lib, ... }:
    let
      inherit (lib.meta) getExe';
    in
    {
      systemd.services."hjem-activate@".postStart = ''
        ${getExe' pkgs.uutils-procps "pkill"} --signal USR1 --exact ms || true
      '';
    };
}
