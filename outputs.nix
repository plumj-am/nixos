inputs:
let
  inherit (inputs.nixpkgs) lib;
  inherit (lib.attrsets)
    filterAttrs
    mapAttrs'
    nameValuePair
    removeAttrs
    ;
  inherit (lib.filesystem) listFilesRecursive readDir;
  inherit (lib.lists) filter;
  inherit (lib.strings) hasInfix hasSuffix removeSuffix;

  extendedLib = import ./libs inputs.nixpkgs.lib;

  importTree = path: {
    imports =
      filter (f: hasSuffix ".nix" (toString f) && !hasInfix "/_" (toString f)) <| listFilesRecursive path;
  };

  readFlakeParts =
    dir:
    readDir dir
    |> filterAttrs (name: _: hasSuffix ".nix" name)
    |> mapAttrs' (name: _: nameValuePair (removeSuffix ".nix" name) "${dir}/${name}");
in
(import "${inputs.flake-parts}/lib.nix" {
  lib = extendedLib;

  # We never use `debug` or any other extras.
  builtinModules = removeAttrs (readFlakeParts "${inputs.flake-parts}/modules") [ "debug" ];
  extraModules = { };
}).mkFlake
  { inherit inputs; }
  {
    systems =
      extendedLib.hosts
      |> extendedLib.attrValues
      |> builtins.map (host: host.system)
      |> extendedLib.unique;

    imports = [
      (importTree ./hosts)
      (importTree ./options)
      (importTree ./modules)
      (importTree ./packages)
      (importTree ./services)
    ];
  }
