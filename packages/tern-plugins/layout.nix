{
  perSystem =
    {
      pkgs,
      ...
    }:
    let
      inherit (import ./_lib.nix) ideLayout mkTernPlugin;
    in
    {
      # plugin.toml and the entry it names are written into one store path
      packages.tern-ide-plugin =
        let
          manifest = {
            schema = 1;
            id = "ide";
            name = "tern-ide";
            version = "0.1.0";
            description = "IDE-like four-cell workspace layout with explicit split ratios.";

            window = "init.luau";
          };

          entry =
            pkgs.writers.writeText "tern-ide-init.luau" # luau
              ''
                --!nonstrict
                ${ideLayout}

                tern.command({
                  id = "layout",
                  title = "IDE layout (four cells)",
                  icon = "layout",
                  group = "tern-ide",
                  run = function(cx)
                    local pane = ide_layout_pane(cx)
                    if pane == nil then
                      return
                    end
                    ide_layout_apply(cx, pane)
                  end,
                })

                -- tern drops a plugin bind whose chord the keymap preset owns
                tern.bind("ctrl+alt+shift+f9", "plugin.ide.layout")
              '';
        in
        mkTernPlugin pkgs {
          derivation = "tern-ide-plugin";
          manifestName = "tern-ide-plugin.toml";
          inherit entry manifest;
        };
    };
}
