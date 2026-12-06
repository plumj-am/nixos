{ self, ... }:
let
  port = 8027;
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
      inherit (lib.constants) tailnet;

      variables.GRAPH_LEDGER_URL = "http://sloe.${tailnet}:${toString port}";
    in
    {
      environment.variables = variables;
      hjemModule.environment.sessionVariables = variables;
    };
}
