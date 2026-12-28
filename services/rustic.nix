{
  flake.serviceModules.rustic =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets)
        filterAttrs
        mapAttrs'
        mapAttrsToList
        nameValuePair
        optionalAttrs
        ;
      inherit (lib.lists) head optional;
      inherit (lib.meta) getExe;
      inherit (lib.options) mkOption mkPackageOption;
      inherit (lib.strings) concatStringsSep escapeShellArg optionalString;
      inherit (lib.types)
        anything
        attrsOf
        bool
        listOf
        nullOr
        str
        submodule
        ;

      cfg = config.services.rustic;
    in
    {
      options.services.rustic = {
        backups = mkOption {
          type =
            attrsOf
            <| submodule (
              { config, ... }:
              {
                options = {
                  package = mkPackageOption pkgs "rustic" { };

                  environmentFile = mkOption {
                    type = nullOr str;
                    default = null;
                    description = "EnvironmentFile providing RUSTIC_REPOSITORY, RUSTIC_PASSWORD_FILE, OPENDAL_* etc.";
                  };

                  paths = mkOption {
                    type = listOf str;
                    description = "Paths to back up, passed to rustic as positional source args.";
                  };

                  exclude = mkOption {
                    type = listOf str;
                    default = [ ];
                    description = "Glob patterns to exclude (written to an --exclude-file).";
                  };

                  extraBackupArgs = mkOption {
                    type = listOf str;
                    default = [ ];
                    description = "Extra arguments passed to `rustic backup`.";
                  };

                  initialize = mkOption {
                    type = bool;
                    default = false;
                    description = "Run `rustic init` if the repository doesn't exist yet.";
                  };

                  pruneOpts = mkOption {
                    type = listOf str;
                    default = [ ];
                    description = "Options for `rustic forget --prune`, run after backup.";
                    example = [
                      "--keep-daily 8"
                      "--keep-weekly 5"
                      "--keep-monthly 3"
                    ];
                  };

                  runCheck = mkOption {
                    type = bool;
                    default = config.checkOpts != [ ];
                    description = "Whether to run `rustic check` after backup/prune.";
                  };

                  checkOpts = mkOption {
                    type = listOf str;
                    default = [ ];
                    description = "Options for `rustic check`.";
                  };

                  user = mkOption {
                    type = str;
                    default = "root";
                  };

                  timerConfig = mkOption {
                    type = nullOr <| attrsOf anything;
                    default = {
                      OnCalendar = "daily";
                      Persistent = true;
                    };
                  };
                };
              }
            );
          default = { };
          description = "Periodic backups to create with rustic.";
        };
      };

      config = {
        assertions = mapAttrsToList (name: backup: {
          assertion = backup.paths != [ ] || backup.pruneOpts != [ ] || backup.checkOpts != [ ];
          message = "services.rustic.backups.${name} has nothing to do (no paths, pruneOpts, or checkOpts).";
        }) cfg.backups;

        systemd-nix.units =
          mapAttrs' (
            name: backup:
            let
              rusticCmd = getExe backup.package;
              excludeFile = optional (backup.exclude != [ ]) (
                pkgs.writeText "rustic-exclude-${name}" (concatStringsSep "\n" backup.exclude)
              );
              excludeFlags = optional (backup.exclude != [ ]) "--glob-file=${head excludeFile}";
              pathsQuoted = map escapeShellArg backup.paths;
              doBackup = backup.paths != [ ];
              cacheFlag = "--cache-dir \"$CACHE_DIRECTORY\"";
              pruneCmd = optional (
                backup.pruneOpts != [ ]
              ) "${rusticCmd} ${cacheFlag} forget --prune ${concatStringsSep " " backup.pruneOpts}";
              checkCmd = optional backup.runCheck "${rusticCmd} ${cacheFlag} check ${concatStringsSep " " backup.checkOpts}";
              # `cat config` fails both when the repository is absent and when the
              # backend cannot read it. Running `init` on the second case replaces
              # the key file and turns every stored snapshot into undecryptable
              # garbage, so a repository that this host has already seen is never
              # re-initialised, no matter what the backend reports.
              initScript = pkgs.writeShellApplication {
                name = "rustic-init-${name}";
                runtimeInputs = [
                  pkgs.uutils-coreutils-noprefix
                  pkgs.findutils
                ];
                text = ''
                  if ${rusticCmd} ${cacheFlag} cat config > /dev/null; then
                    touch "$CACHE_DIRECTORY/repository-initialised"
                  elif [ -e "$CACHE_DIRECTORY/repository-initialised" ] \
                    || [ -n "$(find "$CACHE_DIRECTORY" -mindepth 1 -maxdepth 1 -type d -print -quit)" ]; then
                    echo "rustic: the repository is not readable and already holds data; refusing to re-initialise it. If the endpoint changed, clear $CACHE_DIRECTORY to start a new repository." >&2
                    exit 1
                  else
                    ${rusticCmd} init
                    touch "$CACHE_DIRECTORY/repository-initialised"
                  fi
                '';
              };
            in
            nameValuePair "rustic-backups-${name}.service" {
              Unit = {
                Wants = "network-online.target";
                After = "network-online.target";
                X-RestartIfChanged = false;
              };
              Service = {
                Type = "oneshot";
                User = backup.user;
                RuntimeDirectory = "rustic-backups-${name}";
                CacheDirectory = "rustic-backups-${name}";
                CacheDirectoryMode = "0700";
                PrivateTmp = true;
                ExecStart =
                  optional doBackup "${rusticCmd} ${cacheFlag} backup ${
                    concatStringsSep " " (backup.extraBackupArgs ++ excludeFlags ++ pathsQuoted)
                  }"
                  ++ pruneCmd
                  ++ checkCmd;
              }
              // optionalAttrs backup.initialize {
                ExecStartPre = getExe initScript;
              }
              // optionalAttrs (backup.environmentFile != null) {
                EnvironmentFile = backup.environmentFile;
              };
            }
          ) cfg.backups
          // mapAttrs' (
            name: backup:
            nameValuePair "rustic-backups-${name}.timer" {
              Timer = backup.timerConfig;
              Install.WantedBy = "timers.target";
            }
          ) (filterAttrs (_: b: b.timerConfig != null) cfg.backups);

        environment.systemPackages = mapAttrsToList (
          name: backup:
          pkgs.writeShellScriptBin "rustic-${name}" ''
            set -a
            ${optionalString (backup.environmentFile != null) "source ${backup.environmentFile}"}
            set +a
            exec ${getExe backup.package} "$@"
          ''
        ) cfg.backups;
      };
    };
}
