{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.sops;
  flake.nixosModules.sops =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) sshKeyFile;
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.sops.nixosModules.default;

      environment.systemPackages = singleton pkgs.sops;

      sops = {
        defaultSopsFile = ../secrets/shared.yaml;
        useSystemdActivation = true;
        age.sshKeyPaths = singleton "${config.users.users.root.home}/.ssh/${sshKeyFile}";
      };
    };

  flake.nixosModules.desktop = self.nixosModules.sops-desktop;
  flake.nixosModules.sops-desktop =
    { lib, config, ... }:
    let
      inherit (lib.constants) sshKeyFile;
      inherit (lib.lists) singleton;

      userName = config.flake.entities.people.self.userName;
    in
    {
      sops.age.sshKeyPaths = singleton "${config.users.users.${userName}.home}/.ssh/${sshKeyFile}";
    };

  flake.darwinModules.default = self.darwinModules.sops;
  flake.darwinModules.sops =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) sshKeyFile;
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.sops.darwinModules.default;

      environment.systemPackages = singleton pkgs.sops;

      sops = {
        defaultSopsFile = ../secrets/shared.yaml;
        age.sshKeyPaths = singleton "${
          config.users.users.${config.system.primaryUser}.home
        }/.ssh/${sshKeyFile}";
      };
    };
}
