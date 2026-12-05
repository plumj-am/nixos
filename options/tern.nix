{ self, ... }:
{
  flake.nixosModules.tern = self.nixosModules.tern-options;
  flake.nixosModules.tern-options =
    { lib, ... }:
    let
      inherit (lib.options) mkOption;
      inherit (lib.types) bool;
    in
    {
      options.tern.remote.linger = mkOption {
        type = bool;
        default = false;
        description = ''
          Start jam's systemd user manager at boot, so `tern remote serve`
          answers before anyone logs in. Off, the service starts at the first
          login -- an ssh session counts -- and stops when the last session
          ends.
        '';
      };
    };
}
