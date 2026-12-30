{ self, ... }:
let
  sudoDefaults = {
    pwfeedback = true;
    lecture = false;
    env_keep.add = [
      "DISPLAY"
      "EDITOR"
      "PATH"
    ];
  };
in
{
  flake.nixosModules.desktop = self.nixosModules.sudo-desktop;
  flake.nixosModules.sudo-desktop =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;

      userName = config.flake.entities.people.self.userName;

      package = pkgs.symlinkJoin {
        name = "sudo";
        paths = singleton pkgs.run0-sudo-shim;
        nativeBuildInputs = singleton pkgs.makeWrapper;
        postBuild = ''
          wrapProgram $out/bin/sudo --add-flags "--run0-extra-arg=--background="
        '';
      };
    in
    {
      environment.systemPackages = singleton package;

      users.users.${userName}.extraGroups = [ "wheel" ];

      security = {
        sudo.enable = false;
        polkit.enable = true;
        run0 = {
          enable = true;
          enableSudoAlias = true;
          sudo-shim = {
            enable = true;
            inherit package;
          };

          wheelNeedsPassword = false;
          persistentAuth.enable = true;
        };

        pam.services.systemd-run0 = {
          setLoginUid = true;
          pamMount = false;
        };
      };

      # Persistent auth for run0.
      services.dbus.implementation = "broker";
    };

  flake.darwinModules.desktop = self.darwinModules.sudo-desktop;
  flake.darwinModules.sudo-desktop = {
    typed.sudoers.defaults = sudoDefaults;

    security.pam.services.sudo_local = {
      enable = true;
      touchIdAuth = true;
    };
  };

  flake.nixosModules.server = self.nixosModules.sudo-server;
  flake.nixosModules.sudo-server =
    { inputs, config, ... }:
    {
      users.users.${config.flake.entities.people.self.userName}.extraGroups = [ "wheel" ];

      security.sudo-rs = {
        enable = true;
        execWheelOnly = true;
        wheelNeedsPassword = true;
        extraConfig =
          (inputs.typed.lib.sudoers.mkConfig {
            defaults = sudoDefaults // {
              timestamp_timeout = 0;
            };
          }).text;
      };
    };
}
