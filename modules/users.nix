{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.users;
  flake.nixosModules.users =
    {
      pkgs,
      config,
      ...
    }:
    let
      inherit (config.flake) entities;

      userName = entities.people.self.userName;
    in
    {
      users.mutableUsers = false;
      environment.etc."shells".enable = false;

      users.users = {
        root = {
          shell = pkgs.nushell;
          hashedPasswordFile = config.sops.secrets.password.path;
          openssh.authorizedKeys.keys = entities.sshKeysAdmins;
        };

        ${userName} = {
          description = "Jam";
          isNormalUser = true;
          shell = pkgs.nushell;
          hashedPasswordFile = config.sops.secrets.password.path;
          openssh.authorizedKeys.keys = entities.sshKeysAdmins;
        };
      };

      hjem = {
        clobberByDefault = true;
        users = {
          root = {
            user = "root";
            directory = config.users.users.root.home;
          };
          ${userName} = {
            user = userName;
            directory = config.users.users.${userName}.home;
          };
        };
      };
    };

  flake.darwinModules.default = self.darwinModules.users;
  flake.darwinModules.users =
    { pkgs, config, ... }:
    let
      inherit (config.flake) entities;

      userName = entities.people.self.userName;
    in
    {
      system.primaryUser = userName;

      users.users = {
        ${userName} = {
          home = "/Users/${userName}";
          description = "Jam";
          shell = pkgs.nushell;
          openssh.authorizedKeys.keys = entities.sshKeysAdmins;
        };
      };

      hjem = {
        clobberByDefault = true;
        users.${config.system.primaryUser} = {
          user = config.system.primaryUser;
          directory = config.users.users.${userName}.home;
        };
      };
    };

  flake.nixosModules.users-grove-systems =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (config.flake) entities;
    in
    {
      users.users = {
        ${entities.people.anamana.userName} = {
          description = entities.people.anamana.fullName;
          isNormalUser = true;
          shell = pkgs.bash;
          openssh.authorizedKeys.keys = singleton entities.sshKeys.anamana ++ entities.sshKeysAdmins;
          extraGroups = entities.people.anamana.extraGroups;
        };
      };

      hjem.users = {
        ${entities.people.anamana.userName} = {
          user = entities.people.anamana.userName;
          directory = config.users.users.${entities.people.anamana.userName}.home;
          packages = [
            pkgs.gitMinimal
            pkgs.direnv
          ];
          systemd.enable = false;
        };
      };
    };
}
