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
            environment.sessionVariables =
              variables
              // optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
                SSH_AUTH_SOCK = "$XDG_RUNTIME_DIR/ssh-agent";
              };

            xdg.config.files."nushell/config.nu".text =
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
}
