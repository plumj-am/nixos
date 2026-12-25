{
  perSystem =
    {
      pkgs,
      ...
    }:
    let
      inherit (import ./_lib.nix) mkTernPlugin;
    in
    {
      packages.tern-custom-rail-style =
        let
          manifest = {
            schema = 1;
            id = "custom-rail-style";
            name = "tern-custom-rail-style";
            version = "0.1.0";
            description = "Drop the empty window-control band above the rail's tab strip and make tabs shorter.";

            window = "init.luau";
            styles = [ "tern-custom-rail-style.css" ];
          };

          entry =
            pkgs.writers.writeText "tern-custom-rail-style-init.luau" # luau
              ''
                -- The manifest's stylesheet does the work; no hook runs here but it's still needed.
              '';

          stylesheet =
            pkgs.writers.writeText "tern-custom-rail-style.css" # css
              ''
                html.lay-rail.tabs-v:not(.csd) {
                	--tn-rail-top: 0px;
                }
              '';
        in
        mkTernPlugin pkgs {
          derivation = "tern-custom-rail-style-plugin";
          manifestName = "custom-rail-style-plugin.toml";
          inherit entry manifest;
          files = {
            "tern-custom-rail-style.css" = stylesheet;
          };
        };
    };
}
