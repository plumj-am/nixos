{ self, ... }:
{
  flake.commonModules.default.imports = [
    self.commonModules.git
    self.commonModules.jujutsu
    self.commonModules.pijul

    self.commonModules.diff-formatter
    self.commonModules.jj-stack
    self.commonModules.jjui
    self.commonModules.mergiraf
    self.commonModules.watchman
  ];

  flake.commonModules.git =
    {
      pkgs,
      lib,
      config,
      inputs,
      ...
    }:
    let
      inherit (lib.constants) sshKeyFile;
      inherit (lib.meta) getExe;
      inherit (config.flake) entities;
    in
    {
      parrot.aliases.git-graph = ''git log --graph --full-history --pretty=format:"%h%  %d%x20%s"'';

      environment.systemPackages = [
        pkgs.gh
        pkgs.gitMinimal
        pkgs.difftastic
        pkgs.git-credential-oauth
      ];

      hjemModule = {
        xdg.config.files."git/ignore".text = # .gitignore
          ''
            .claude/
            mprocs.log
          '';

        xdg.data.files."gh/extensions/gh-stack".source = "${pkgs.gh-stack}/bin";

        xdg.config.files."git/config".text =
          (inputs.typed.lib.gitconfig.mkConfig {
            settings = {
              user.name = entities.people.self.git.username;
              user.email = entities.people.self.git.email;

              init.defaultBranch = "master";

              log.date = "iso";
              column.ui = "auto";

              alias = {
                patch = "push rad HEAD:refs/patches";
              };

              commit.verbose = true;

              status.branch = true;
              status.showStash = true;
              status.showUntrackedFiles = "all";

              push.autoSetupRemote = true;

              pull.rebase = true;
              rebase.autoStash = true;
              rebase.missingCommitsCheck = "warn";
              rebase.updateRefs = true;
              rerere.enabled = true;

              fetch.fsckObjects = true;
              receive.fsckObjects = true;
              transfer.fsckObjects = true;

              branch.sort = "-committerdate";
              tag.sort = "-taggerdate";

              core.compression = 9;
              core.preloadindex = true;
              core.editor = "${config.environment.variables.EDITOR}";
              core.longpaths = true;

              diff.algorithm = "histogram";
              diff.colorMoved = "default";
              diff.external = getExe pkgs.difftastic;
              diff.tool = "difftastic";
              difftool.difftastic.cmd = "${getExe pkgs.difftastic} $LOCAL $REMOTE";

              merge.conflictStyle = "zdiff3";

              commit.gpgSign = true;
              tag.gpgSign = true;
              gpg.format = "ssh";

              user.signingkey = "~/.ssh/${sshKeyFile}";

              core.sshCommand = "ssh -i ~/.ssh/${sshKeyFile}";

              url."ssh://git@github.com/".insteadOf = "gh:";
            };
            includes = [ "credentials" ];
          }).text;

        xdg.config.files."git/credentials".text = # ini
          ''
            [credential]
              helper=cache --timeout 21600
              helper=oauth
              helper=oauth -device
              helper=!gh auth git-credential
            [credential "https://git.${entities.people.self.domain}"]
              oauthClientId=a4792ccc-144e-407e-86c9-5e7d8d9c3269
              oauthAuthURL=/login/oauth/authorize
              oauthTokenURL=/login/oauth/access_token
          '';
      };
    };

  flake.commonModules.pijul =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) sshKeyFile;
      inherit (lib.lists) singleton;
      inherit (config.flake) entities;
    in
    {
      environment.systemPackages = singleton pkgs.pijul;

      hjemModule =
        { config, ... }:
        {
          xdg.config.files."pijul/config.toml" = {
            generator = pkgs.writers.writeTOML "pijul-config.toml";
            value = {
              colors = "always";
              pager = "auto";
              unrecord_changes = 1;

              author = {
                name = entities.people.self.fullName;
                full_name = entities.people.self.fullName;
                email = "pijul@${entities.people.self.domain}";
                key_path = "${config.directory}/.ssh/${sshKeyFile}.pub";
              };
            };
          };
        };
    };

  flake.commonModules.jujutsu =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) mapAttrs;
      inherit (lib.constants) sshKeyFile;
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkBefore mkDefault;
      inherit (lib.strings) splitString;
      inherit (config.flake) entities;

      jujutsu = inputs.jujutsu.packages.${pkgs.stdenv.hostPlatform.system}.jujutsu;
    in
    {
      environment.systemPackages = singleton jujutsu;

      hjemModule =
        { osConfig, config, ... }:
        {
          xdg.config.files."jj/config.toml" = {
            generator = pkgs.writers.writeTOML "jj-config.toml";
            # $schema = "https://docs.jj-vcs.dev/latest/config-schema.json"
            value = {
              user.name = entities.people.self.git.username;
              user.email = entities.people.self.git.email;

              signing.key = "${config.directory}/.ssh/${sshKeyFile}";
              signing.backend = "ssh";
              signing.behavior = "drop";

              ui.conflict-marker-style = "snapshot";
              ui.default-command = "lg";
              ui.diff-editor = ":builtin";
              ui.editor = osConfig.environment.variables.EDITOR;
              ui.graph.style = "curved";
              ui.movement.edit = true;
              ui.pager = mkDefault ":builtin";

              snapshot.auto-update-stale = true;
              snapshot.max-new-file-size = "10MiB";

              git = {
                executable-path = getExe pkgs.gitMinimal;
                subprocess = true;

                colocate = true;

                sign-on-push = true; # Sign in bulk on push.
                private-commits = "blacklist()"; # Prevent pushing WIP commits.
                write-change-id-header = true;
              };

              remotes.origin.auto-track-bookmarks = "glob:*";

              git.fetch = [ "origin" ];
              git.push = "origin";

              # Aliases split on spaces, so write revsets without spaces.
              aliases = mapAttrs (_: splitString " ") {
                ".." = "edit @-";
                ",," = "edit @+";

                a = "abandon";

                b = "bookmark";
                bs = "bookmark set";
                bc = "bookmark create";

                c = "commit";

                e = "edit";

                init = "git init --colocate";
                i = "git init --colocate";
                clone = "git clone --colocate";
                cl = "git clone --colocate";

                fetch = "git fetch";
                f = "git fetch";
                push = "git push";
                p = "git push";
                pb = "git push --bookmark";

                fr = "new trunk()";
                fresh = "new trunk()";

                r = "rebase";
                # Retrunk a series. Typically used as `jj retrunk -s ...`, and notably
                # can be used with open:
                # jj retrunk -s 'roots(open())'
                retrunk = "rebase --destination trunk()";
                # Retrunk the current stack of work.
                reheat = "rebase --destination trunk() --source roots(trunk()..stack())";

                res = "resolve";

                s = "split";
                sq = "squash";
                sqf = "squash --from";
                sqi = "squash --interactive";

                # Take content from any change, and move it into @.
                # jj consume xyz path/to/file`
                consume = "squash --into @ --from";
                # Eject content from @ into any other change.
                # - jj eject xyz --interactive
                eject = "squash --from @ --into";

                tug = "bookmark move --from closest(@-) --to closest_pushable(@)";
                t = "tug";

                sh = "show";
                d = "diff";
                ds = "diff --stat";

                l = "log";
                la = "log --revisions ::";
                ls = "log --summary";
                lsa = "log --summary --revisions ::";
                lp = "log --patch";
                lpa = "log --patch --revisions ::";
                lg = "log --summary --revisions current() --limit 4";
                # Get all open stacks of work.
                open = "log --revision open()";

                el = "evolog";
                ol = "op log";

                w = "workspace";
                wa = "workspace add";
                wf = "workspace forget";
                wl = "workspace list";
                wr = "workspace rename";
                wro = "workspace root";
                wu = "workspace update-stale";
              };

              revset-aliases = {
                "current()" = "ancestors(reachable(@, mutable()), 2)";
                "closest(to)" = "heads(::to & bookmarks())";
                "closest_pushable(to)" =
                  "heads(::to & ~description(exact:\"\") & (~empty() | merges()) & ~private())";

                "user(x)" = "author(x) | committer(x)";

                "wip()" = ''
                  description(glob:'wip:*') |
                  description(glob:'WIP:*') |
                  description(glob:'aba*') |
                  description(glob:'abandon*')
                '';
                "private()" = ''
                  description(glob:'private:*') |
                  description(glob:'PRIVATE:*') |
                  description('substring-i:"DO NOT MAIL"') |
                  conflicts() |
                  (empty() ~ merges())
                '';
                "pending()" = ".. ~ ::tags() ~ ::remote_bookmarks() ~ @ ~ private()";
                "blacklist()" = "wip() | private()";

                # Trunk, remote bookmarks and remote tags; exclude them in some repos.
                "immutable_heads()" =
                  ''(present(trunk()) | remote_bookmarks() | tags()) ~ bookmarks(glob:"change/*") ~ bookmarks(glob:"jj-stack/*")'';

                # Latest main/master remote bookmark; repos like nixpkgs need their own.
                "trunk()" = "latest((present(main) | present(master)) & remote_bookmarks())";

                # Collapsed trunk: strips ancestry.
                "trunk_head()" = "heads(trunk())";

                # All current open stacks of work
                "work()" = "mine() & mutable() & ~immutable_heads()";

                # As work(), plus parents for a readable UI.
                "work_ui()" = "work() | trunk_head()";

                # Current stack, linearized by @ ancestry.
                # "stack_members()" = "ancestors(@, 1000) & work()";
                # Handles detached commits; does not assume @ is in the stack.
                "stack_members()" = "ancestors(closest(work()), 1000) & work()";

                # Root of the current stack; ::@ enforces linearity so it cannot
                # be ambiguous.
                "stack_root()" = "roots(::@ & stack_members())";

                # Entire current stack
                "stack()" = "stack_members()";

                # Useful derived forms
                "stack_tip()" = "heads(stack())";

                # Open changes = current stack only
                "open()" = "stack()";

                # Ready to push
                "ready()" = "open() ~ blacklist()";
              };

              revsets.log = "present(@) | present(trunk()) | ancestors(remote_bookmarks().. | @.., 6)";
              # revsets.log = "work_ui()"; # Do this in per repo config.

              template-aliases."in_branch(commit)" = # python
                ''
                  commit.contained_in("immutable_heads()..bookmarks()")
                '';

              templates.log_node = # python
                ''
                  coalesce(
                    if(!self, label("elided", "~")),
                      label(
                        separate(" ",
                          if(current_working_copy, "working_copy"),
                          if(immutable, "immutable"),
                          if(conflict, "conflict"),
                        ),
                        coalesce(
                          if(current_working_copy, "◉"),
                          if(immutable, "◆"),
                          if(conflict, "×"),
                          if(self.contained_in("private()"), "◍"),
                          "○",
                        )
                      )
                  )
                '';

              templates.draft_commit_description = # python
                ''
                  concat(
                    coalesce(description, "\n"),
                    surround(
                      "\nJJ: This commit contains the following changes:\n", "",
                      indent("JJ:     ", diff.stat(72)),
                    ),
                    "\nJJ: ignore-rest\n",
                    diff.git(),
                  )
                '';

              # See ../jj-gerrit-config.toml for per-repo Gerrit config.
              templates.commit_trailers = # python
                ''
                  format_signed_off_by_trailer(self)
                '';

              templates.git_push_bookmark = # python
                ''
                  "patch/${entities.people.self.fullName}-" ++ change_id.short()
                '';
            };
          };

          xdg.config.files."nushell/config.nu".text =
            mkBefore
              # nu
              ''
                $env.config.hooks.env_change.PWD = (
                  $env.config.hooks.env_change.PWD? | default [] | append [
                    # For jj workspaces so git stuff still works.
                    {||
                      $env.GIT_DIR = match (${getExe jujutsu} git root | complete) {
                        {exit_code: 0, stdout: $out} => { $out | str trim }
                        _ => { hide-env --ignore-errors GIT_DIR }
                      }
                    }
                  ]
                )
              '';
        };
    };

  flake.commonModules.jj-stack =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkDefault;

      jjStack = inputs.jj-stack.packages.${pkgs.stdenv.hostPlatform.system}.jj-stack;
    in
    {
      environment.systemPackages = singleton jjStack;

      hjemModule = {
        # The skill ships inside the package; omp and hermes read `~/.agents/skills`
        # (`skills.enableAgentsUser`, `skills.external_dirs`).
        files.".agents/skills/jj-stack".source = "${jjStack}/share/skills/jj-stack/jj-stack";

        xdg.config.files."jj/config.toml" = {
          generator = mkDefault <| pkgs.writers.writeTOML "jj-config.toml";
          # $schema = "https://docs.jj-vcs.dev/latest/config-schema.json"
          value = {
            jj-stack.branch_prefix = "jj-stack";
            aliases.stack = [
              "util"
              "exec"
              "--"
              (getExe jjStack)
            ];

            aliases.restack = [
              "rebase"
              "--destination"
              "trunk()"
              "--source"
              ''roots(::bookmarks(glob:"jj-stack/*") & (trunk()..)) & mutable()''
            ];
          };
        };
      };
    };

  flake.commonModules.jjui =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (config) theme;
    in
    {
      environment.systemPackages = singleton pkgs.jjui;

      hjemModule = {
        xdg.config.files."jjui/config.toml" = {
          generator = pkgs.writers.writeTOML "jjui-config.toml";
          value = {
            preview = {
              position = "right";
              show_at_start = true;
            };

            ui = {
              mouse_support = false;
              auto_refresh_interval = 30;
              flash_message_display_seconds = 15;
              colors."selected".bg = "#${theme.colors.base01}";
            };

            revisions.revset = "all()";

            bookmark.interactive_bookmark_pane = true;

            actions = [
              {
                name = "tug";
                lua = # lua
                  ''
                    jj_async("tug")
                    revisions.refresh()
                  '';
              }
              {
                name = "gerrit-upload";
                lua = # lua
                  ''
                    local args = input({
                      title = "jj gerrit upload <args>",
                      prompt = "Arguments: "
                    })

                    if args ~= nil and args ~= "" then
                    local argv = {"gerrit", "upload"}
                      for arg in string.gmatch(args, "%S+") do
                        table.insert(argv, arg)
                      end

                      jj_async(argv)
                      revisions.refresh()
                    end

                  '';
              }
            ];

            bindings = [
              {
                key = singleton "T";
                action = "tug";
                scope = "revisions";
                desc = "tug";
              }
              {
                key = singleton "P";
                action = "ui.preview_toggle_bottom";
                scope = "revisions.details";
                desc = "toggle preview bottom/right";
              }
              {
                key = singleton "G";
                action = "gerrit-upload";
                scope = "revisions";
                desc = "gerrit upload";
              }
            ];
          };
        };
      };
    };

  flake.commonModules.diff-formatter =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (pkgs) hunk;
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;

      difft =
        pkgs.writeShellScriptBin "difft" # bash
          ''
            exec ${getExe pkgs.difftastic} --background ${if config.theme.isDark then "dark" else "light"} "$@"
          '';

      inherit (lib.modules) mkDefault;
    in
    {
      environment.systemPackages = [
        difft
        hunk
      ];

      hjemModule = {
        xdg.config.files."jj/config.toml" = {
          generator = mkDefault <| pkgs.writers.writeTOML "jj-config.toml";
          # $schema = "https://docs.jj-vcs.dev/latest/config-schema.json"
          value = {
            "--scope" = singleton {
              "--when".environments = singleton "JJUI";
              ui.diff-formatter = [
                (getExe difft)
                "--color"
                "always"
                "$left"
                "$right"
              ];
            };

            ui = {
              diff-formatter = ":git";
              pager = [
                (getExe hunk)
                "pager"
              ];
            };
          };
        };
      };
    };

  flake.commonModules.mergiraf =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkDefault;
    in
    {
      environment.systemPackages = singleton pkgs.mergiraf;

      hjemModule = {
        xdg.config.files."jj/config.toml" = {
          generator = mkDefault <| pkgs.writers.writeTOML "jj-config.toml";
          # $schema = "https://docs.jj-vcs.dev/latest/config-schema.json"
          value = {
            aliases = {
              resa = [ "resolve-ast" ];
              resolve-ast = [
                "resolve"
                "--tool"
                "mergiraf"
              ];
            };

            ui.merge-editor = "mergiraf";

            merge-tools.mergiraf.program = getExe pkgs.mergiraf;
          };
        };
      };
    };

  flake.commonModules.watchman =
    { pkgs, lib, ... }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.modules) mkDefault;
    in
    {
      environment.systemPackages = singleton pkgs.watchman;

      hjemModule = {
        xdg.config.files."watchman/watchman.json" = {
          generator = pkgs.writers.writeJSON "watchman-watchman.json";
          value = {
            ignore_dirs = [
              ".direnv"
              "node_modules"
              "target"
            ];
          };
        };

        xdg.config.files."jj/config.toml" = {
          generator = mkDefault <| pkgs.writers.writeTOML "jj-config.toml";
          # $schema = "https://docs.jj-vcs.dev/latest/config-schema.json"
          value = {
            fsmonitor = {
              backend = "watchman";
              watchman.register-snapshot-trigger = true;
            };
          };
        };
      };
    };
}
