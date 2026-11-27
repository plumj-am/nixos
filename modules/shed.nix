{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.shed;
  flake.nixosModules.shed =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.fixedPoints) fix;
      inherit (lib.lists) length;
      inherit (config.s3.caches) garage;

      s3SharedArgs = "&priority=43&multipart-upload=true&multipart-threshold=50M&multipart-chunk-size=10M";
      garageS3Cache = "s3://${garage.bucket}?endpoint=http://${garage.endpoint}&profile=${garage.alias}&region=${garage.region}${s3SharedArgs}";
    in
    {
      imports = [
        inputs.grove.nixosModules.shed-deploy
      ];

      # Shed runs `nix copy --to s3://...?profile=<alias>`. Nix resolves the
      # profile via $AWS_SHARED_CREDENTIALS_FILE - the shared file is
      # materialised by the `s3` aspect (s3-credentials.service). The companion
      # defaults `flake_path` to the host flake; shed deploys the grove tree this
      # host already pins.
      services.deploy.services.shed = {
        flake_path = inputs.grove.outPath;
        settings = {
          environment.AWS_SHARED_CREDENTIALS_FILE = config.s3.credentialsFile;
          supplementary_groups = [ "s3" ];
          after = [ "s3-credentials.service" ];
        };
      };

      services.shed = {
        enable = true;
        package = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.shed;

        state_dir = "/var/lib/shed";

        # Shed owns the post-build hook: every locally built store path lands in
        # its queue.
        build_hook.enable = true;

        config = fix (config: {
          cache_urls = [
            garageS3Cache
          ];
          scan_interval_secs = 6 * 3600;
          min_size_bytes = 10240;
          min_caches_to_evict = length config.cache_urls;
        });
      };
    };
}
