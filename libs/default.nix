lib:
let
  inherit (lib.attrsets) mapAttrs recursiveUpdate unionOfDisjoint;
  inherit (lib.lists) foldl' map;

  files = [
    ./constants.nix
    ./generators.nix
    ./hosts.nix
    ./modules.nix
    ./options.nix
    ./systems.nix
  ];
in
lib.extend (
  final: prev:
  files
  |> map (file: import file { self = final; })
  |> foldl' recursiveUpdate { }
  |> mapAttrs (name: unionOfDisjoint (prev.${name} or { }))
)
