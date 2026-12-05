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
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.sops.nixosModules.default;

      environment.systemPackages = singleton pkgs.sops;

      sops = {
        defaultSopsFile = ../secrets/shared.yaml;
        useSystemdActivation = true;
        age.sshKeyPaths = singleton "${config.users.users.root.home}/.ssh/id";
      };
    };

  flake.nixosModules.desktop = self.nixosModules.sops-desktop;
  flake.nixosModules.sops-desktop =
    { lib, config, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      sops.age.sshKeyPaths = singleton "${config.users.users.jam.home}/.ssh/id";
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
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton inputs.sops.darwinModules.default;

      environment.systemPackages = singleton pkgs.sops;

      sops = {
        defaultSopsFile = ../secrets/shared.yaml;
        age.sshKeyPaths = singleton "${config.users.users.jam.home}/.ssh/id";
      };
    };
}
