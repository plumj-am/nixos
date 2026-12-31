{
  self,
  inputs,
  lib,
  ...
}:
let
  inherit (lib.attrsets) filterAttrs mapAttrsToList;
  inherit (lib.modules) mkDefault;
  inherit (lib.strings) concatStringsSep;
  inherit (lib.trivial) const;
  inherit (lib.types) isType;

  registryMap = inputs |> filterAttrs (const <| isType "flake");
in
{
  flake.commonModules.default = self.commonModules.nix;
  flake.commonModules.nix =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) mapAttrs;
      inherit (lib.constants)
        buildUser
        graftCachePublicKey
        graftCacheUrl
        nixSystemFeatures
        ;
      inherit (lib.meta) getExe;

      dixHook =
        pkgs.writeShellScript "dix-hook" # sh
          ''
            exec >&2
            echo "For derivation $3:"
            ${getExe pkgs.dix} "$1" "$2"
          '';
    in
    {

      sops.secrets."github-token".sopsFile = ../secrets/all/nix.yaml;

      sops.templates."nix-access-tokens" = {
        content = ''
          access-tokens = github.com=${config.sops.placeholder."github-token"}
        '';
        group = "wheel";
        mode = "0440";
      };

      nix.package = mkDefault inputs.mix.packages.${pkgs.stdenv.hostPlatform.system}.default;
      nix.channel.enable = false;

      # nixpkgs.config.contentAddressedByDefault = true;

      # Abandoned upstream tools that only talk to tailnet-internal services.
      # A predicate exempts every version, so a nixpkgs bump does not break
      # evaluation when the version suffix changes.
      nixpkgs.config.allowInsecurePredicate =
        pkg:
        builtins.elem (lib.getName pkg) [
          "radicle-node" # private repos are not encrypted etc.
        ];

      nix.gc = {
        automatic = true;
        options = "--delete-older-than 7d";
      };

      nix.registry =
        registryMap // { default = inputs.nixpkgs; } |> mapAttrs (_: flake: { inherit flake; });

      typed.nix-conf.settings = {
        extra-substituters = [
          "https://nix-community.cachix.org"
          "https://cache.numtide.com"

          # Autolith's own nixConfig does not apply downstream; without this
          # cache, every host would build its SBCL image from source.
          "https://symbolics.cachix.org"

          graftCacheUrl
        ];

        extra-trusted-public-keys = [
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="

          "symbolics.cachix.org-1:Wdgpxequ4fzP4FAckIf4MqMG9OpNxWz6CttNwiGf4AI="

          graftCachePublicKey
        ];

        experimental-features = [
          "auto-allocate-uids" # For nspawn vm tests.
          "ca-derivations"
          "cgroups"
          "dynamic-derivations"
          "fetch-closure"
          "flakes"
          "nix-command"
          "pipe-operators"
          "recursive-nix"
          "verified-fetches"
        ];

        allow-import-from-derivation = true; # TODO: disable

        auto-optimise-store = true;

        flake-registry = "";
        http-connections = 0;

        builders-use-substitutes = true;
        fallback = true;

        use-cgroups = true;
        max-jobs = "auto";
        cores = 0;

        max-silent-time = 1800;
        timeout = 21600;

        show-trace = true;
        log-lines = 100;
        warn-dirty = false;

        eval-cache = true;
        pure-eval = true;

        trusted-users = [
          "root"
          "@wheel"
          buildUser
        ];

        use-xdg-base-directories = true;

        run-diff-hook = true;
        diff-hook = dixHook;

        auto-allocate-uids = true;
        system-features = nixSystemFeatures ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ "veneers" ];
      };

      typed.nix-conf.optionalIncludes = [ config.sops.templates."nix-access-tokens".path ];

      nix.optimise.automatic = true;
    };

  flake.nixosModules.default = self.nixosModules.nix-extra;
  flake.nixosModules.nix-extra =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.meta) getExe;
      inherit (lib.modules) mkDefault;
    in
    {
      # Required for Nix `__veneers` (`fsopen("overlay")`).
      boot.kernelModules = [ "overlay" ];

      nix.nixPath = (registryMap |> mapAttrsToList (name: value: "${name}=${value}")) ++ [
        "nixpkgs=${inputs.nixpkgs}"
      ];

      nix.gc = {
        dates = "weekly";
        persistent = true;
      };

      # A full store turns every fsync-heavy step into a multi-second stall (it
      # dominated the VM-test timings); hosts with a large store raise the floor.
      typed.nix-conf.settings = {
        min-free = mkDefault "3G";
        min-free-check-interval = mkDefault 60;
        transient-store-size = mkDefault (20 * 1024 * 1024 * 1024);
        veneer-helper = getExe inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.venix;
      };
    };

  flake.darwinModules.default = self.darwinModules.nix-extra;
  flake.darwinModules.nix-extra =
    { lib, ... }:
    let
      inherit (lib.modules) mkForce;
    in
    {
      nix.optimise.automatic = mkForce false;
      nix.gc.automatic = mkForce false;
      nix.nixPath =
        registryMap |> mapAttrsToList (name: value: "${name}=${value}") |> concatStringsSep ":";
    };
}
