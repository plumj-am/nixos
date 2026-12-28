{ self, ... }:
{
  flake.nixosModules.rustfs = self.nixosModules.rustfs-options;
  flake.nixosModules.rustfs-options =
    { lib, ... }:
    let
      inherit (lib.options) mkEnableOption mkOption;
      inherit (lib.types)
        bool
        listOf
        path
        port
        str
        ;
    in
    {
      options.rustfs = {
        enable = mkEnableOption "RustFS, as an alternative to the Garage S3 backend";

        accessKeyFile = mkOption {
          type = path;
          default = "/run/secrets/rustfs-access-key";
          description = ''
            File with the RustFS root access key. This module does not create
            or decrypt it: render it with sops-nix or another secret mechanism.
          '';
        };

        secretKeyFile = mkOption {
          type = path;
          default = "/run/secrets/rustfs-secret-key";
          description = ''
            File with the RustFS root secret key. This module does not create
            or decrypt it: render it with sops-nix or another secret mechanism.
          '';
        };

        apiPort = mkOption {
          type = port;
          default = lib.constants.s3.rustfsApiPort;
          description = "S3 API port. Distinct from Garage's 8015 so both can run.";
        };

        consolePort = mkOption {
          type = port;
          default = 9016;
          description = "Console port. Bound to loopback.";
        };

        consoleEnable = mkOption {
          type = bool;
          default = false;
          description = "Enable the RustFS web console on loopback.";
        };

        volume = mkOption {
          type = path;
          default = "/var/lib/rustfs";
          description = "Data directory owned by the RustFS service user.";
        };

        buckets = mkOption {
          type = listOf str;
          default = [
            lib.constants.s3.nixBucket
            lib.constants.s3.backupsBucket
          ];
          description = "Buckets created by the bootstrap service.";
        };
      };
    };
}
