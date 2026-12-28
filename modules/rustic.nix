{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.rustic;
  flake.nixosModules.rustic =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) s3;
      inherit (lib.lists) singleton;
      inherit (lib.strings) optionalString;
      inherit (config.networking) hostName;

      inherit (config.s3.caches.garage)
        alias
        endpoint
        region
        ;

      cfg = config.services.rustic;
    in
    {
      imports = singleton self.serviceModules.rustic;

      sops.secrets."rustic/password".sopsFile = ../secrets/services/rustic.yaml;

      services.rustic = {
        inherit
          alias
          endpoint
          region
          ;
        # The garage cache bucket ("nix") is a shed binary
        # cache: shed evicts from cache_urls, so backups
        # written there would be silently dropped. Use the
        # dedicated "backups" bucket garage-bootstrap
        # provisions instead.
        bucket = s3.backupsBucket;
        credentialsFile = config.s3.credentialsFile;
        passwordFile = config.sops.secrets."rustic/password".path;
      };

      helpers.rustic.mkBackup =
        name: rest:
        {
          package = pkgs.rustic;
          environmentFile =
            toString
            <| pkgs.writeText "rustic-s3-env" ''
              RUSTIC_REPOSITORY="opendal:s3"
              ${optionalString (cfg.passwordFile != null) ''RUSTIC_PASSWORD_FILE="${cfg.passwordFile}"''}

              OPENDAL_BUCKET="${cfg.bucket}"
              OPENDAL_ROOT="/${hostName}/${name}"
              OPENDAL_ENDPOINT="http://${cfg.endpoint}"
              OPENDAL_REGION="${cfg.region}"

              AWS_PROFILE=${cfg.alias}
              ${optionalString (cfg.credentialsFile != null) "AWS_SHARED_CREDENTIALS_FILE=${cfg.credentialsFile}"}
              AWS_REGION=${cfg.region}
            '';
          initialize = true;
          pruneOpts = [
            "--keep-daily 8"
            "--keep-weekly 5"
            "--keep-monthly 3"
          ];
          runCheck = true;
        }
        // rest;
    };
}
