{ self, lib, ... }:
let
  port = lib.constants.graph.port;
in
{
  flake.nixosModules.graph =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.grove.nixosModules.graph;

      services.graph = {
        enable = true;
        package = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.graph;

        host = "0.0.0.0";
        inherit port;
      };
    };

  flake.commonModules.default = self.commonModules.graph-client;
  flake.commonModules.graph-client =
    { lib, ... }:
    let
      inherit (lib.constants) graph tailnet;

      variables.GRAPH_LEDGER_URL = "http://${graph.host}.${tailnet}:${toString port}";
    in
    {
      environment.variables = variables;
      hjemModule.environment.sessionVariables = variables;
    };
}
