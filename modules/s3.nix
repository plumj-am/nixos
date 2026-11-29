{ self, ... }:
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
      inherit (config.sops) secrets;

      caches = {
        garage = {
          alias = "plumjam-garage";
          bucket = "nix";

          # Garage and RustFS run side by side for comparison on distinct
          # ports. Keep this in sync with `rustfs.apiPort` in
          # ./rustfs.nix.
          endpoint = if config.s3.backend == "rustfs" then "sloe.${tailnet}:9015" else "sloe.${tailnet}:8015";

          region = "garage";
        };
      };
    in
    {
      config = {
        s3 = {
          inherit caches;

          # Materialised by the `s3-credentials` systemd service from the four
          # sops secrets below; group-readable so every S3 consumer can share
          # one credentials file.
          credentialsFile = "/var/lib/s3/.aws/credentials";
        };

        users.groups.s3 = { };

        sops.secrets = {
          "s3/garage/access-key".sopsFile = ../secrets/all/s3.yaml;
          "s3/garage/secret-key".sopsFile = ../secrets/all/s3.yaml;
        };

        # One-time systemd service: reads the four sops-rendered secret files
        # via $CREDENTIALS_DIRECTORY and writes a combined AWS credentials
        # file readable by the `s3` group.
        systemd.services.s3-credentials = {
          description = "Materialise shared AWS credentials for S3 consumers";
          wantedBy = [ "multi-user.target" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            StateDirectory = "s3";
            StateDirectoryMode = "0755";
            LoadCredential = [
              "s3-garage-access-key:${secrets."s3/garage/access-key".path}"
              "s3-garage-secret-key:${secrets."s3/garage/secret-key".path}"
            ];
            ExecStart =
              let
                creds = pkgs.writeShellScript "s3-aws-creds" ''
                  set -eu
                  mkdir -p /var/lib/s3/.aws
                  umask 077
                  cat > /var/lib/s3/.aws/credentials <<EOF
                  [${caches.garage.alias}]
                  aws_access_key_id=$(cat "$CREDENTIALS_DIRECTORY/s3-garage-access-key")
                  aws_secret_access_key=$(cat "$CREDENTIALS_DIRECTORY/s3-garage-secret-key")
                  region=${caches.garage.region}
                  EOF
                  chown root:s3 /var/lib/s3/.aws/credentials
                  chmod 0640 /var/lib/s3/.aws/credentials
                '';
              in
              "+${creds}";
          };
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
      inherit (lib.lists) optional;
      inherit (lib.meta) getExe;
      inherit (config.s3.caches) garage;
      inherit (config.sops) secrets;

      s3SharedArgs = "&priority=43&multipart-upload=true&multipart-threshold=50M&multipart-chunk-size=10M";

      garageAlias = garage.alias;
      garageBucket = garage.bucket;
      garageEndpoint = garage.endpoint;
      garageRegion = garage.region;
      garageS3Cache = "s3://${garageBucket}?endpoint=http://${garageEndpoint}&profile=${garageAlias}&region=${garageRegion}${s3SharedArgs}";

      setupAwsCreds = pkgs.writeShellScriptBin "setup-aws-creds" ''
        #!/usr/bin/env bash
        set -euo pipefail

        dir=$1
        user=$2
        group=$3
        mkdir -p "$dir"

        garageAccessKey=$(cat ${secrets."s3/garage/access-key".path})
        garageSecretKey=$(cat ${secrets."s3/garage/secret-key".path})

        # Idempotent: rewrite the credentials file only when its content
        # differs from what we would write (e.g. after secret rotation),
        # so an unchanged setup is a no-op.
        wanted=$(mktemp)
        trap 'rm -f "$wanted"' EXIT
        cat > "$wanted" <<EOF
        [${garageAlias}]
        aws_access_key_id=$garageAccessKey
        aws_secret_access_key=$garageSecretKey
        region=${garageRegion}
        EOF

        if [ ! -f "$dir/credentials" ] || [ "$(md5sum "$wanted" | cut -d' ' -f1)" != "$(md5sum "$dir/credentials" | cut -d' ' -f1)" ]; then
          install -m 600 -o $user -g $group "$wanted" "$dir/credentials"
        fi
      '';

      # aws CLI profile for Garage. `endpoint_url`, path-style addressing and
      # SigV4 are mandatory because Garage is not AWS. The checksum settings
      # stop awscli2 from sending optional `x-amz-checksum-*` headers and
      # `x-amz-checksum-mode`, which Garage does not use.
      setupAws = pkgs.writeShellScriptBin "setup-aws" ''
        #!/usr/bin/env bash
        set -euo pipefail

        config_dir=$1
        mkdir -p "$config_dir"
        export AWS_CONFIG_FILE="$config_dir/config"
        export AWS_SHARED_CREDENTIALS_FILE="$config_dir/credentials"

        aws=${getExe pkgs.awscli2}

        # Idempotent: rewrite the profile only when its content differs from
        # what we would write, so an unchanged setup is a no-op.
        wanted=$(mktemp)
        lifecycle=$(mktemp)
        trap 'rm -f "$wanted" "$lifecycle"' EXIT
        cat > "$wanted" <<EOF
        [profile ${garageAlias}]
        region = ${garageRegion}
        endpoint_url = http://${garageEndpoint}
        s3 =
            addressing_style = path
        signature_version = s3v4
        request_checksum_calculation = when_required
        response_checksum_validation = when_required
        EOF

        if [ ! -f "$AWS_CONFIG_FILE" ] || [ "$(md5sum "$wanted" | cut -d' ' -f1)" != "$(md5sum "$AWS_CONFIG_FILE" | cut -d' ' -f1)" ]; then
          install -m 600 "$wanted" "$AWS_CONFIG_FILE"
        fi

        # Ensure a 14-day expiry rule. `put-bucket-lifecycle-configuration`
        # replaces the whole policy, and the bucket carries unrelated rules
        # (60-day expiry), so merge our rule into the policy read back rather
        # than writing ours alone. Do not touch the policy when it cannot be
        # read: a clobber is worse than a missing rule.
        current=$(mktemp)
        failure=$(mktemp)
        merged=$(mktemp)
        trap 'rm -f "$wanted" "$current" "$failure" "$merged"' EXIT

        put_rule() {
          $aws s3api put-bucket-lifecycle-configuration --profile ${garageAlias} --bucket ${garageBucket} \
            --lifecycle-configuration "file://$merged" || true
        }

        if $aws s3api get-bucket-lifecycle-configuration --profile ${garageAlias} --bucket ${garageBucket} \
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
          echo "s3-setup: cannot read lifecycle policy of ${garageBucket}; leaving it unchanged" >&2
        fi
      '';

      setupScript = pkgs.writeShellScriptBin "s3-setup" ''
        #!/usr/bin/env bash
        set -eu

        # jam
        ${getExe setupAwsCreds} ${config.users.users.jam.home}/.aws jam users
        ${getExe setupAws} ${config.users.users.jam.home}/.aws
        chown -R jam:users ${config.users.users.jam.home}/.aws

        # root
        ${getExe setupAwsCreds} /root/.aws root root
        ${getExe setupAws} /root/.aws

        nix_cache_info=$(mktemp)
        trap 'rm -f "$nix_cache_info"' EXIT
        cat > "$nix_cache_info" << EOF
        StoreDir: /nix/store
        WantMassQuery: 1
        Priority: 43
        EOF

        # Idempotent upload: push nix-cache-info only when the remote
        # object is missing or its content differs.
        aws=${getExe pkgs.awscli2}
        export AWS_CONFIG_FILE=/root/.aws/config
        export AWS_SHARED_CREDENTIALS_FILE=/root/.aws/credentials
        upload_if_changed() {
          local key=$1
          local remote_hash
          if remote_hash=$($aws s3 cp "s3://${garageBucket}/$key" - --profile ${garageAlias} --only-show-errors | md5sum | cut -d' ' -f1) \
            && [ "$remote_hash" = "$(md5sum "$nix_cache_info" | cut -d' ' -f1)" ]; then
            return 0
          fi
          $aws s3 cp "$nix_cache_info" "s3://${garageBucket}/$key" --profile ${garageAlias} --only-show-errors
        }

        upload_if_changed nix-cache-info

        echo "S3 setup complete."
        echo "  Garage Bucket: ${garageAlias}"
        echo "  Garage Endpoint: ${garageEndpoint}"
        echo "  Garage Substituter: ${garageS3Cache}"
      '';
    in
    {
      environment.systemPackages = [
        pkgs.awscli2
        setupAwsCreds
        setupAws
        setupScript
      ];

      systemd.tmpfiles.rules = [
        "d ${config.users.users.jam.home}/.aws 0700 jam users -"
        "d /root/.aws 0700 root root -"
      ];

      systemd.services.s3-setup = {
        description = "S3 credential & cache setup";
        after = [
          "network.target"
          "sops.service"
        ]
        ++ optional (config.s3.backend == "rustfs") "rustfs-bootstrap.service";
        wantedBy = [ "multi-user.target" ];

        # Absolute tool paths live in the scripts; PATH only backs the shell
        # builtins they use.
        path = [
          pkgs.awscli2
          pkgs.uutils-coreutils-noprefix
        ];

        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = getExe setupScript;
          TimeoutStartSec = "60s";
        };
      };

      nix.settings = {
        extra-substituters = [
          garageS3Cache
        ];

        extra-trusted-public-keys = [
          "yuzu-store.plumj.am:rRhcZfgv1nSDQxDhgzaudcpyl/JtqoEf4QOsPble7S8="
          "plum-store.plumj.am:LBmfncp/ftlagUEZOM0NWK2tTH4fIT0Bk2WEBU48CNM="
          "kiwi-store.plumj.am:PMlO9Tv8jZf5huFRsKWBD7ejVASjUXnZS1o7xpsN5hw="
          "sloe-store.plumj.am:1qIquG/lWLGgyeyfFBSNuifrNevsGXFf53Bi0stcsxo="
          "date-store.plumj.am:1sziS/y3AiWPV8TY8pHtK3tYxiN10ujutWDNpo4O1Fg="
          # TODO ?lime-store?
          "blackwell-store.plumj.am:YmTvW2JngBUxfgWoKHJzxKu7Xhxt4VzK5u3D0Chudn4="
        ];

        secret-key-files = secrets.nix-store-key.path;
      };
    };
}
