{ self, ... }:
{
  flake.nixosModules.rustic = self.nixosModules.rustic-options;
  flake.nixosModules.rustic-options =
    { lib, ... }:
    let
      inherit (lib.options) mkOption;
      inherit (lib.types)
        anything
        attrsOf
        nullOr
        str
        ;
    in
    {
      options.services.rustic = {
        passwordFile = mkOption {
          type = nullOr str;
          default = null;
          description = "Path to a file containing the rustic repository password.";
        };

        credentialsFile = mkOption {
          type = nullOr str;
          default = null;
          description = "Path to an AWS shared credentials file.";
        };

        bucket = mkOption {
          type = str;
          default = "backups";
          description = "S3 bucket used for backups.";
        };

        endpoint = mkOption {
          type = str;
          description = "S3 endpoint host (without scheme).";
        };

        region = mkOption {
          type = str;
          description = "S3 region.";
        };

        alias = mkOption {
          type = str;
          description = "AWS profile alias used to look up credentials.";
        };
      };

      options.helpers.rustic = mkOption {
        type = attrsOf anything;
        default = { };
        description = "Rustic backup creation helpers";
      };
    };
}
