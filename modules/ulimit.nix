{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.ulimit;
  flake.nixosModules.ulimit =
    { lib, ... }:
    let
      inherit (lib.lists) singleton;

      nofileLimit = "65536";
    in
    {
      # TTY, ssh, display manager login, etc.
      security.pam.loginLimits = singleton {
        domain = "*";
        type = "soft";
        item = "nofile";
        value = nofileLimit;
      };

      # everything started by the systemd user manager (most terminals on a desktop).
      systemd.user.settings.Manager.DefaultLimitNOFILE = nofileLimit;
    };
}
