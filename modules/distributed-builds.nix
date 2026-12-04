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
      inherit (lib.attrsets) mapAttrsToList;
      inherit (lib.lists) filter;
    in
    {
      config = {
        nix.distributedBuilds = true;
        nix.buildMachines =
          lib.hosts
          |> mapAttrsToList (
            name: host: {
              inherit name host;
            }
          )
          |> filter (
            # deadnix: skip
            { name, host }:
            name != config.networking.hostName && host.speedFactor != null
          )
          |> map (
            { name, host }:
            {
              hostName = name;
              maxJobs = host.threads;
              protocol = "ssh-ng";
              sshUser = "build";
              sshKey = "/root/.ssh/id";
              speedFactor = host.speedFactor;
              supportedFeatures = [
                "auto-allocate-uids"
                "benchmark"
                "big-parallel"
                "ca-derivations"
                "cgroups"
                "kvm"
                "nixos-test"
                "recursive-nix"
                "uid-range" # For nspawn vm tests.
              ];
              system = host.system;
            }
          );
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
