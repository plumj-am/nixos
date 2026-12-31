{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.syncthing;
  flake.nixosModules.syncthing =
    { lib, config, ... }:
    let
      inherit (lib.attrsets) attrNames filterAttrs mapAttrs;
      inherit (lib.constants) tailnet;
      inherit (lib.lists) singleton;

      userName = config.flake.entities.people.self.userName;
      userGroup = config.users.users.${userName}.group or "users";
      home = config.users.users.${userName}.home;

      mkDevice = hostName: host: {
        id = host.syncthingId;
        addresses = singleton "tcp://${hostName}.${tailnet}:22000";
      };

      devices = lib.hosts |> filterAttrs (_: host: host.syncthingId != null) |> mapAttrs mkDevice;

      mkFolder =
        {
          id,
          label,
          path,
          ignorePatterns ? null,
        }:
        {
          inherit
            id
            ignorePatterns
            label
            path
            ;
          devices = attrNames devices;
          type = "sendreceive";
          ignorePerms = true;
          versioning = {
            type = "staggered";
            params = {
              cleanInterval = "7200"; # 2h
              maxAge = "2592000"; # 30d
            };
          };
        };
    in
    {
      typed.tmpfiles.rules = [
        {
          type = "d";
          path = "${home}/.agents";
          mode = "0755";
          user = userName;
          group = userGroup;
        }
        {
          type = "d";
          path = "${home}/.agents/skills";
          mode = "0755";
          user = userName;
          group = userGroup;
        }
        {
          type = "d";
          path = "${home}/.omp";
          mode = "0755";
          user = userName;
          group = userGroup;
        }
        {
          type = "d";
          path = "${home}/.omp/agent";
          mode = "0700";
          user = userName;
          group = userGroup;
        }
        {
          type = "d";
          path = "${home}/.omp/agent/managed-skills";
          mode = "0755";
          user = userName;
          group = userGroup;
        }
      ];

      services.syncthing = {
        enable = true;
        user = userName;
        group = userGroup;
        dataDir = home;
        overrideDevices = true;
        overrideFolders = true;

        settings = {
          inherit devices;

          options = {
            relaysEnabled = true;
            localAnnounceEnabled = true;
            urAccepted = -1;
          };

          folders = {
            agent-skills = mkFolder {
              id = "jam-agent-skills";
              label = "Agent Skills";
              path = "${home}/.agents/skills";
              # Managed in `./ai/skills.nix`.
              ignorePatterns = singleton "jj-stack";
            };

            omp-managed-skills = mkFolder {
              id = "jam-omp-managed-skills";
              label = "OMP Managed Skills";
              path = "${home}/.omp/agent/managed-skills";
            };
          };
        };
      };
    };
}
