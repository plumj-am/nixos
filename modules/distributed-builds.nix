{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.distributed-builds;
  flake.nixosModules.distributed-builds =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) buildMachinesFor rootSshKey;
      inherit (lib.lists) singleton;
      inherit (config.networking) hostName;
    in
    {
      config = {
        nix.distributedBuilds = true;
        nix.buildMachines = buildMachinesFor hostName;

        # Ensure mode is correct, otherwise OpenSSH ignores the key.
        typed.tmpfiles.rules = singleton {
          type = "z";
          path = rootSshKey;
          mode = "0600";
          user = "root";
          group = "root";
        };
      };
    };

  flake.nixosModules.distributed-builder =
    { lib, config, ... }:
    let
      inherit (lib.attrsets) mapAttrsToList;
      inherit (lib.constants) buildUser;
      inherit (lib.lists) singleton;
      inherit (config.flake) entities;
    in
    {
      config = {
        typed.openssh.settings = {
          AllowUsers = singleton buildUser;
          AllowGroups = singleton buildUser;
        };

        users.groups.${buildUser} = { };

        users.users.${buildUser} = {
          description = "Build";
          group = buildUser;
          isSystemUser = true;
          useDefaultShell = true;
          openssh.authorizedKeys.keys = mapAttrsToList (_: sshKey: sshKey) entities.sshKeys;
        };
      };
    };
}
