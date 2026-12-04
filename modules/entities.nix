{ self, ... }:
{
  flake.commonModules.default = self.commonModules.entities;
  flake.commonModules.entities =
    { lib, ... }:
    let
      inherit (lib.attrsets)
        attrValues
        filterAttrs
        genAttrs
        mapAttrs
        ;
      inherit (lib.fixedPoints) fix;
      inherit (lib.lists) concatMap elem unique;
      inherit (lib.trivial) const;

      everyone = removeAttrs entities.people [ "self" ];

      entities = fix (entities: {
        people = {
          self = entities.people.plumjam;

          plumjam = fix (plumjam: {
            userName = "jam";
            fullName = "plumjam";
            domain = "plumj.am";
            email = "me@${plumjam.domain}";
            admin = true;
            extraGroups = [
              "grove-systems"
            ];
            git = {
              username = plumjam.fullName;
              email = "git@${plumjam.domain}";
            };
            sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA7WV4+7uhIWQVHEN/2K0jJPTaZ/HbG3W8OKSpzmPBI4 jam";
            radicleKey = "";
          });

          anamana = {
            userName = "anamana";
            fullName = "Anamana";
            admin = false;
            extraGroups = [
              "grove-systems"
            ];
            sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOnZeNqPD+w84UmI4EvQNcvmriL7bg0cf4qU86GzH62k anamana";
            radicleKey = "";
          };
        };

        machines = lib.hosts |> mapAttrs (_: host: { inherit (host) sshKey radicleKey; });

        sshKeys =
          (everyone |> mapAttrs (_: { sshKey, ... }: sshKey))
          // (entities.machines |> mapAttrs (_: { sshKey, ... }: sshKey));

        sshKeysAdmins =
          everyone
          |> filterAttrs (
            _:
            {
              admin ? false,
              ...
            }:
            admin
          )
          |> attrValues
          |> map ({ sshKey, ... }: sshKey);

        radicleKeys =
          (everyone |> mapAttrs (_: { radicleKey, ... }: radicleKey))
          // (entities.machines |> mapAttrs (_: { radicleKey, ... }: radicleKey));

        groveSystemsMembers =
          everyone
          |> filterAttrs (
            _:
            {
              extraGroups ? [ ],
              ...
            }:
            elem "grove-systems" extraGroups
          );

        groveSystemsUsernames =
          entities.groveSystemsMembers
          |> attrValues
          |> map ({ userName, ... }: userName);

        allExtraGroups =
          everyone
          |> attrValues
          |> concatMap (
            {
              extraGroups ? [ ],
              ...
            }:
            extraGroups
          )
          |> unique;
      });
    in
    {
      config.flake.entities = entities;

      config.users.groups = genAttrs entities.allExtraGroups (const { });
    };
}
