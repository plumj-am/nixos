{ self, ... }:
{
  flake.commonModules.default = self.commonModules.env;
  flake.commonModules.env =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.attrsets) optionalAttrs;
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkAfter;
      inherit (lib.strings) concatMapStringsSep hasPrefix;

      # TODO: Make an option.
      variables = {
        EDITOR = "ms";
        SHELL = getExe pkgs.nushell;
        TERMINAL = "tern";
        TERM_PROGRAM = "tern";
      };
    in
    {
      config = {
        environment.variables = variables;

        hjemModule =
          {
            pkgs,
            osConfig,
            config,
            ...
          }:
          let
            sessionPath = map (
              entry: if hasPrefix "/" entry then entry else "${config.directory}/${entry}"
            ) osConfig.sessionPath;
          in
          {
            environment.sessionVariables = variables;

            xdg.config.files =
              optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
                # The user manager does not expand $ variables in
                # `Environment=`, so a socket path built from
                # `$XDG_RUNTIME_DIR` there reaches every process as a literal
                # string and names a socket that never exists. environment.d
                # expands ${...} against the environment the manager already
                # has, where pam_systemd set the runtime directory.
                "environment.d/10-ssh-agent.conf".text = "SSH_AUTH_SOCK=$XDG_RUNTIME_DIR/ssh-agent";
              }
              // {
                "nushell/config.nu".text =
                  mkAfter
                    # nu
                    ''
                      ${
                        concatMapStringsSep "\n" (
                          entry: # nu
                          ''
                            $env.PATH = ($env.PATH | append "${toString entry}")
                          ''
                        )
                        <| sessionPath
                      }
                    '';
              };
          };
      };
    };
}
