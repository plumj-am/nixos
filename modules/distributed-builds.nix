{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.distributed-builds;
  flake.nixosModules.distributed-builds =
    {
      lib,
      config,
      ...
    }:
    {
      config = {
        nix.distributedBuilds = true;
        nix.buildMachines = lib.constants.buildMachinesFor config.networking.hostName;
      };
    };

  flake.nixosModules.distributed-builder =
    { lib, config, ... }:
    let
      inherit (lib.attrsets) mapAttrsToList;
      inherit (lib.lists) singleton;
      inherit (config.flake) entities;
    in
    {
      config = {
        services.openssh.settings = {
          AllowUsers = singleton "build";
          AllowGroups = singleton "build";
        };

        users.groups.build = { };

        users.users.build = {
          description = "Build";
          group = "build";
          isSystemUser = true;
          useDefaultShell = true;
          openssh.authorizedKeys.keys = mapAttrsToList (_: sshKey: sshKey) entities.sshKeys;
        };
      };
    };
}
