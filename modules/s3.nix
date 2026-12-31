{ self, ... }:
let
  cachePriority = 43;
in
{
  flake.nixosModules.default.imports = [
    self.nixosModules.s3
    self.nixosModules.s3-upload
  ];

  flake.nixosModules.s3 =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) tailnet;
      inherit (lib.lists) singleton;

      userName = config.flake.entities.people.self.userName;

      caches = {
        garage = {
          alias = "plumjam-garage";
          bucket = lib.constants.s3.nixBucket;

          # Garage and RustFS run side by side for comparison on distinct
          # ports; the shared constants keep the endpoint selection honest.
          endpoint =
            "${lib.constants.s3.host}.${tailnet}:"
            + toString (
              if config.s3.backend == "rustfs" then
                lib.constants.s3.rustfsApiPort
              else
                lib.constants.s3.garageApiPort
            );

          region = "garage";
        };
      };

      s3SharedArgs = "&priority=${toString cachePriority}&multipart-upload=true&multipart-threshold=50M&multipart-chunk-size=10M";
      garageS3Cache = "s3://${caches.garage.bucket}?endpoint=http://${caches.garage.endpoint}&profile=${caches.garage.alias}&region=${caches.garage.region}${s3SharedArgs}";

      # aws CLI profile for Garage/RustFS. `endpoint_url`, path-style addressing
      # and SigV4 are mandatory because Garage is not AWS. The checksum settings
      # stop awscli2 from sending optional `x-amz-checksum-*` headers and
      # `x-amz-checksum-mode`, which Garage does not use.
      awsConfigFile = pkgs.writeText "aws-s3-config" ''
        [profile ${caches.garage.alias}]
        region = ${caches.garage.region}
        endpoint_url = http://${caches.garage.endpoint}
        s3 =
            addressing_style = path
        signature_version = s3v4
        request_checksum_calculation = when_required
        response_checksum_validation = when_required
      '';
    in
    {
      config = {
        s3 = {
          inherit caches;
          cacheUrls = singleton garageS3Cache;
          cacheCredentials = [
            "s3-garage-access-key:${config.sops.secrets."s3/garage/access-key".path}"
            "s3-garage-secret-key:${config.sops.secrets."s3/garage/secret-key".path}"
          ];

          # Rendered by sops-nix under /run/secrets/rendered;
          # group-readable so every S3 consumer can share one file.
          credentialsFile = config.sops.templates."s3-credentials".path;
          configFile = toString awsConfigFile;
        };

        users.groups.s3 = { };
        users.users.${userName}.extraGroups = singleton "s3";

        sops.secrets = {
          "s3/garage/access-key".sopsFile = ../secrets/all/s3.yaml;
          "s3/garage/secret-key".sopsFile = ../secrets/all/s3.yaml;
        };

        sops.templates."s3-credentials" = {
          content = ''
            [${caches.garage.alias}]
            aws_access_key_id=${config.sops.placeholder."s3/garage/access-key"}
            aws_secret_access_key=${config.sops.placeholder."s3/garage/secret-key"}
            region=${caches.garage.region}
          '';
          group = "s3";
          mode = "0440";
        };
      };
    };

  flake.nixosModules.s3-upload =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) optionalAttrs;
      inherit (lib.lists) singleton;
      inherit (config.sops) secrets;

      userName = config.flake.entities.people.self.userName;
      userGroup = config.users.users.${userName}.group or "users";
    in
    {
      environment.systemPackages = singleton pkgs.awscli2;

      # Declaratively link the rendered S3 config and sops credentials into
      # root's and jam's ~/.aws directories instead of copying them at boot.
      typed.tmpfiles.rules = [
        {
          type = "d";
          path = "${config.users.users.${userName}.home}/.aws";
          mode = "0700";
          user = userName;
          group = userGroup;
        }
        {
          type = "L";
          force = true;
          path = "${config.users.users.${userName}.home}/.aws/config";
          argument = config.s3.configFile;
        }
        {
          type = "L";
          force = true;
          path = "${config.users.users.${userName}.home}/.aws/credentials";
          argument = config.s3.credentialsFile;
        }
        {
          type = "d";
          path = "${config.users.users.root.home}/.aws";
          mode = "0700";
          user = "root";
          group = "root";
        }
        {
          type = "L";
          force = true;
          path = "${config.users.users.root.home}/.aws/config";
          argument = config.s3.configFile;
        }
        {
          type = "L";
          force = true;
          path = "${config.users.users.root.home}/.aws/credentials";
          argument = config.s3.credentialsFile;
        }
      ];

      systemd-nix.dropIns."nix-daemon.service".s3-credentials.Service.Environment = {
        AWS_CONFIG_FILE = config.s3.configFile;
        AWS_SHARED_CREDENTIALS_FILE = config.s3.credentialsFile;
      };

      typed.nix-conf.settings = {
        extra-substituters = config.s3.cacheUrls;

        extra-trusted-public-keys = lib.constants.storePublicKeys;
      }
      // optionalAttrs (secrets ? nix-store-key) {
        secret-key-files = secrets.nix-store-key.path;
      };
    };

  flake.nixosModules.garage = self.nixosModules.s3-cache-bootstrap;
  flake.nixosModules.rustfs = self.nixosModules.s3-cache-bootstrap;
  flake.nixosModules.s3-cache-bootstrap =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) optional;
      inherit (lib.meta) getExe;
      inherit (config.s3.caches) garage;

      bootstrapScript = pkgs.writeShellScriptBin "s3-cache-bootstrap" ''
        set -euo pipefail

        export AWS_CONFIG_FILE="${config.s3.configFile}"
        export AWS_SHARED_CREDENTIALS_FILE="${config.s3.credentialsFile}"

        aws=${getExe pkgs.awscli2}

        # Ensure a 14-day expiry rule. `put-bucket-lifecycle-configuration`
        # replaces the whole policy, and the bucket carries unrelated rules
        # (60-day expiry), so merge our rule into the policy read back rather
        # than writing ours alone. Do not touch the policy when it cannot be
        # read: a clobber is worse than a missing rule.
        current=$(mktemp)
        failure=$(mktemp)
        merged=$(mktemp)
        nix_cache_info=$(mktemp)
        trap 'rm -f "$current" "$failure" "$merged" "$nix_cache_info"' EXIT

        put_rule() {
          $aws s3api put-bucket-lifecycle-configuration --profile ${garage.alias} --bucket ${garage.bucket} \
            --lifecycle-configuration "file://$merged" || true
        }

        if $aws s3api get-bucket-lifecycle-configuration --profile ${garage.alias} --bucket ${garage.bucket} \
          > "$current" 2> "$failure"; then
          if ! ${getExe pkgs.jq} -e '.Rules[]? | select(.Expiration.Days == 14)' "$current" >/dev/null; then
            ${getExe pkgs.jq} \
              '.Rules += [{"ID":"expire-14d","Filter":{"Prefix":""},"Status":"Enabled","Expiration":{"Days":14}}]' \
              "$current" > "$merged"
            put_rule
          fi
        elif [[ $(<"$failure") == *NoSuchLifecycleConfiguration* ]]; then
          # Fresh bucket: no policy exists yet, so ours is the whole policy.
          ${getExe pkgs.jq} -n \
            '{Rules:[{"ID":"expire-14d","Filter":{"Prefix":""},"Status":"Enabled","Expiration":{"Days":14}}]}' \
            > "$merged"
          put_rule
        else
          echo "s3-cache-bootstrap: cannot read lifecycle policy of ${garage.bucket}; leaving it unchanged" >&2
        fi

        cat > "$nix_cache_info" << EOF
        StoreDir: /nix/store
        WantMassQuery: 1
        Priority: ${toString cachePriority}
        EOF

        # Idempotent upload: push nix-cache-info only when the remote
        # object is missing or its content differs.
        upload_if_changed() {
          local key=$1
          local remote_hash
          if remote_hash=$($aws s3 cp "s3://${garage.bucket}/$key" - --profile ${garage.alias} --only-show-errors | md5sum | cut -d' ' -f1) \
            && [ "$remote_hash" = "$(md5sum "$nix_cache_info" | cut -d' ' -f1)" ]; then
            return 0
          fi
          $aws s3 cp "$nix_cache_info" "s3://${garage.bucket}/$key" --profile ${garage.alias} --only-show-errors
        }

        upload_if_changed nix-cache-info
      '';
    in
    {
      key = "nixosModules.s3-cache-bootstrap";

      systemd-nix.units."s3-cache-bootstrap.service" = {
        Unit = {
          Description = "S3 binary cache bucket lifecycle and metadata bootstrap";
          After = [
            "network.target"
            "sops-install-secrets.service"
          ]
          ++ optional config.services.garage.enable "garage-bootstrap.service"
          ++ optional config.rustfs.enable "rustfs-bootstrap.service";
        };

        Service = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = getExe bootstrapScript;
          TimeoutStartSec = "5min";
          Environment.PATH = lib.makeBinPath [
            pkgs.awscli2
            pkgs.uutils-coreutils-noprefix
          ];
        };

        Install.WantedBy = "multi-user.target";
      };
    };
}
