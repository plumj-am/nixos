{ self, ... }:
{
  flake.nixosModules.desktop = self.nixosModules.yubikey;
  flake.nixosModules.yubikey =
    {
      pkgs,
      config,
      ...
    }:
    {
      sops.secrets."u2f/keys" = {
        sopsFile = ../secrets/all/u2f.yaml;
        key = "keys";
      };

      environment.systemPackages = [
        pkgs.yubikey-personalization
        pkgs.age-plugin-yubikey
        pkgs.pam_u2f
      ];

      services.udev.packages = [
        pkgs.yubikey-personalization
      ];

      security.pam = {
        u2f.settings = {
          cue = true;
          origin = "pam://nixos";
          authfile = config.sops.secrets."u2f/keys".path;
        };

        services = {
          login = {
            u2f.enable = true;
            enableGnomeKeyring = true;
          };
          polkit-1.u2f.enable = true;
          sudo.u2f.enable = true;
          su.u2f.enable = true;
          sshd.u2f.enable = true;
        };
      };

      services.pcscd.enable = true;
      programs.yubikey-manager.enable = true;
    };
}
