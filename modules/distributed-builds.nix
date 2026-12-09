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
      inherit (lib.constants) buildMachinesFor;
      inherit (lib.lists) singleton;
      inherit (config.networking) hostName;
    in
    {
      config = {
        nix.distributedBuilds = true;
        nix.buildMachines = buildMachinesFor hostName;

        # Ensure mode is correct, otherwise OpenSSH ignores the key.
        systemd.tmpfiles.rules = singleton "z /root/.ssh/id 0600 root root -";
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
