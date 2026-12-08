{ self, ... }:
{
  flake.commonModules.nushell = self.commonModules.nushell-aliases;
  flake.commonModules.nushell-aliases =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
    in
    {
      config.hjemModule =
        {
          osConfig,
          config,
          ...
        }:
        let
          inherit (osConfig) theme;
        in
        {
          # Aliases that need the user's home directory, or only parse in
          # nushell, stay per-user. Generic aliases live in `modules/parrot.nix`.
          parrot.aliases = {
            todo = "ms ${config.directory}/notes/todo.md";
            notes = "ms ${config.directory}/notes";
            random = "ms ${config.directory}/notes/random.md";

            # These re-invoke the command they shadow. Nushell binds the body
            # before the alias exists, so that is safe there; fish, tcsh,
            # xonsh, and elvish recurse.
            rm = {
              command = "rm --recursive --verbose";
              shells = singleton "nushell";
            };
            cp = {
              command = "cp --recursive --verbose --progress";
              shells = singleton "nushell";
            };
            mv = {
              command = "mv --verbose";
              shells = singleton "nushell";
            };

            oops = {
              command = "nix run nixpkgs#sqlite -- ${config.xdg.config.directory}/nushell/history.sqlite3 'DELETE FROM history WHERE rowid IN (SELECT rowid FROM history ORDER BY rowid DESC LIMIT 5);'";
              shells = singleton "nushell";
            };

            nu-config-reference = {
              command = "nu -c 'config nu --doc | nu-highlight | bat'";
              shells = singleton "nushell";
            };
          };

          xdg.config.files."nushell/config.nu".text =
            # nu
            ''
              ${
                # Nushell aliases are parsed once, so `cat` has to be a
                # definition to follow the live theme (`$env.THEME_BAT` is set
                # by nushell-prompt.nu).
                lib.optionalString (!(config.parrot.aliases ? cat)) ''
                  def --wrapped cat [...args] { ${getExe pkgs.bat} --theme ($env.THEME_BAT? | default "${
                    if theme.isDark then "gruvbox-dark" else "gruvbox-light"
                  }") ...$args }
                ''
              }
            '';
        };
    };
}
