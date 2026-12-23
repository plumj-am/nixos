{
  self,
  inputs,
  lib,
  ...
}:
let
  inherit (lib.attrsets) filterAttrs mapAttrsToList;
  inherit (lib.constants) tailnet;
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

      sops.templates."nix-access-tokens".content = ''
        access-tokens = github.com=${config.sops.placeholder."github-token"}
      '';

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

      nix.registry =
        registryMap // { default = inputs.nixpkgs; } |> mapAttrs (_: flake: { inherit flake; });

      nix.settings = {
        extra-substituters = [
          "https://nix-community.cachix.org"
          "https://cache.numtide.com"

          # Autolith's own nixConfig does not apply downstream; without this
          # cache, every host would build its SBCL image from source.
          "https://symbolics.cachix.org"

          "http://graft-cache.${tailnet}"
        ];

        extra-trusted-public-keys = [
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="

          "symbolics.cachix.org-1:Wdgpxequ4fzP4FAckIf4MqMG9OpNxWz6CttNwiGf4AI="

          "graft-cache-1:cJVyGZWQ+v4vG6ajYspWHD5NFvOhJAk7cFbxh/hmSiI="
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
          "build"
          "forgejo-runner-${config.networking.hostName}"
        ];

        use-xdg-base-directories = true;

        run-diff-hook = true;
        diff-hook = dixHook;

        auto-allocate-uids = true;
        system-features = [
          "benchmark"
          "big-parallel"
          "builder-rpc-v0"
          "kvm"
          "nixos-test"
          "recursive-nix"
          "uid-range" # For nspawn vm tests.
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ "veneers" ];
      };

      nix.extraOptions = ''
        !include ${config.sops.templates."nix-access-tokens".path}
      '';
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
      imports = [ inputs.fast-nix-gc.nixosModules.default ];

      # Required for Nix `__veneers` (`fsopen("overlay")`).
      boot.kernelModules = [ "overlay" ];

      # Replaces the nix-gc/nix-optimise timers. The nix-daemon's own
      # min-free emergency GC still runs stock nix-collect-garbage.
      services.fast-nix-gc = {
        enable = true;
        automatic = true;
        dates = "weekly";
        deleteOlderThan = "7d";
      };

      services.fast-nix-optimise = {
        enable = true;
        automatic = true;
      };

      nix.nixPath = (registryMap |> mapAttrsToList (name: value: "${name}=${value}")) ++ [
        "nixpkgs=${inputs.nixpkgs}"
      ];

      # A full store turns every fsync-heavy step into a multi-second stall (it
      # dominated the VM-test timings); hosts with a large store raise the floor.
      nix.settings = {
        min-free = mkDefault "3G";
        min-free-check-interval = mkDefault 60;
        transient-store-size = mkDefault (20 * 1024 * 1024 * 1024);
        veneer-helper = getExe inputs.grove.packages.${pkgs.stdenv.hostPlatform.system}.venix;
      };
    };

  flake.darwinModules.default = self.darwinModules.nix-extra;
  flake.darwinModules.nix-extra = {
    nix.nixPath =
      registryMap |> mapAttrsToList (name: value: "${name}=${value}") |> concatStringsSep ":";
  };
}
