{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.ncp;
  flake.nixosModules.ncp =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets)
        attrNames
        filterAttrs
        listToAttrs
        nameValuePair
        ;
      inherit (lib.constants) tailnet;
      inherit (lib.lists)
        filter
        head
        imap0
        unique
        ;
      inherit (lib.modules) mkIf;
      inherit (lib.strings)
        concatStringsSep
        hasInfix
        hasPrefix
        removeSuffix
        replaceStrings
        splitString
        ;

      declared = config.nix.settings.substituters ++ config.nix.settings.extra-substituters;

      isHttp = url: hasPrefix "http://" url || hasPrefix "https://" url;
      isS3 = url: hasPrefix "s3://" url;
      isGraftCache = url: hasPrefix "http://graft-cache.${tailnet}" url;
      isProxyable = url: isHttp url || isS3 url;

      # Anything the proxy cannot front, for example `file://`, stays a direct
      # substituter behind ncp.
      proxyable = unique <| filter isProxyable declared;
      direct = unique <| filter (url: !isProxyable url) declared;

      private = filter (url: hasInfix tailnet url) proxyable;
      public = filter (url: !hasInfix tailnet url) proxyable;
      ordered = private ++ public;

      # Upstream names come from the URL without its scheme and query, so an
      # `s3://` cache is named by its bucket.
      nameFor =
        url:
        let
          withoutScheme = replaceStrings [ "https://" "http://" "s3://" ] [ "" "" "" ] url;
          withoutQuery = head (splitString "?" withoutScheme);
        in
        replaceStrings [ "/" ":" "." ] [ "-" "-" "-" ] <| removeSuffix "/" withoutQuery;

      upstreams = listToAttrs (
        imap0 (index: url: {
          name = nameFor url;
          value = {
            inherit url;
            order = if isGraftCache url then 1000 else 10 + index * 10;
            hedge = hasInfix tailnet url;
            # Garage is the authoritative trace store. The graft HTTP cache
            # only has realisations for outputs graft pushed, and ncp waits
            # for every opted-in upstream before it answers an absent trace,
            # so graft runs last and is backfilled separately.
            build_traces = isS3 url || isGraftCache url;
          };
        }) ordered
      );

      # No cache at all still needs a working config: ncp refuses to start with
      # an empty upstream list.
      fallbackUpstreams = {
        cache-nixos-org = {
          url = "https://cache.nixos.org";
          order = 10;
          hedge = false;
        };
      };

      # `deploy` manages ncp that normally is the host's only substituter, so
      # its own units must never ask it.
      #
      # While `ncp` is down, a `nix build` treats the dead cache's narinfo and
      # build-trace queries as hard errors rather than misses, so
      # `deploy update ncp` failed.
      #
      # These live caches answer in the meantime instead.
      directSubstituters = [
        "http://graft-cache.${tailnet}"
        "https://cache.nixos.org/"
      ];

      serviceUnits = map (name: "deploy-${name}") <| attrNames config.services.deploy.services;

      autoUnits =
        map (name: "deploy-${name}-auto")
        <| attrNames (
          filterAttrs (_name: service: service.auto_update.enable) config.services.deploy.services
        );

      deployUnits = [
        "deploy-boot"
        "deploy-reconcile"
      ]
      ++ serviceUnits
      ++ autoUnits;
    in
    {
      imports = [
        self.inputs.grove.nixosModules.ncp-deploy
      ];

      # Follow the default branch: every hourly run resolves the flake, so ncp
      # tracks grove HEAD instead of the revision this host pins. Ordering
      # after the credentials unit travels in the service settings, not in a
      # host override.
      services.deploy.services.ncp = {
        flake = "github:grove-systems/grove";
        flake_path = lib.mkForce null;
        nixpkgs_path = lib.mkForce null;
        auto_update = {
          enable = true;
          interval = "hourly";
        };
        settings.after = [ "sops-install-secrets.service" ];
      };

      # Only `replaceSubstituters` makes ncp the host's sole cache, so only
      # then do the deploy units need the escape.
      systemd.services =
        mkIf config.services.ncp.replaceSubstituters
        <| listToAttrs (
          map (
            name:
            nameValuePair name {
              environment.NIX_CONFIG = "substituters = ${concatStringsSep " " directSubstituters}";
            }
          ) deployUnits
        );

      services.ncp = {
        enable = true;
        package = self.inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.ncp;

        # Make ncp + extraSubstituters the only substituters via
        # `nix.extraOptions` which appends and overrides earlier settings.
        replaceSubstituters = true;

        # Non-HTTP, non-S3 caches stay direct, after the sidecar.
        extraSubstituters = direct;

        # The `s3` aspect materialises the shared credentials file and makes it
        # group-readable; ncp needs both to sign `s3://` upstreams.
        environment.AWS_SHARED_CREDENTIALS_FILE = config.s3.credentialsFile;
        supplementaryGroups = [ "s3" ];

        config = {
          max_in_flight = 10;

          upstreams = if ordered == [ ] then fallbackUpstreams else upstreams;
        };
      };
    };
}
