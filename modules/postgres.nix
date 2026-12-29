{
  flake.nixosModules.postgres =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) tailnet;
      inherit (lib.trivial) flip;
      inherit (config.networking) hostName;
    in
    {
      config.environment.systemPackages = [ config.services.postgresql.package ];

      config.typed.postgres = {
        settings.listen_addresses = "::,${hostName}.${tailnet}";
        hba = [
          {
            type = "local";
            database = "all";
            user = "all";
            method = "peer";
          }
          {
            type = "host";
            database = "all";
            user = "all";
            address = "::/0";
            method = "md5";
          }
        ];
      };

      config.services.postgresql = {
        enable = true;
        package = pkgs.postgresql_17;

        enableJIT = true;
        enableTCPIP = true;

        initdbArgs = [
          "--locale=C"
          "--encoding=UTF8"
        ];

        ensure = [
          "postgres"
          "root"
        ];

        ensureDatabases = config.services.postgresql.ensure;

        ensureUsers = flip map config.services.postgresql.ensure (name: {
          inherit name;

          ensureDBOwnership = true;

          ensureClauses = {
            login = true;
            superuser = name == "postgres" || name == "root";
          };
        });
      };
    };
}
