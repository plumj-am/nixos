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
        systemd.tmpfiles.rules = singleton "z ${rootSshKey} 0600 root root -";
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
        services.openssh.settings = {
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
