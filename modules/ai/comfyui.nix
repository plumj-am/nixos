{ self, ... }:
{
  flake.nixosModules.comfyui =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.attrsets) isAttrs mapAttrs;
    in
    {
      imports = [
        inputs.comfyui.nixosModules.default
        self.nixosModules.cuda
      ];

      services.comfyui = {
        enable = true;
        enableManager = true;

        listenAddress = "127.0.0.1";
        port = 8025;

        gpuSupport = "cuda";

        dataDir = "/var/lib/comfyui";
        createUser = true;

        bundledCustomNodes = true;

        # comfyui-nix builds its Python runtime from pinned CUDA wheels and
        # vendored sources. Their versions (`0.25.0` vs metadata `0.25.0+cu130`,
        # vendored sam2) do not match what the nixpkgs metadata phase expects,
        # so rebuild the runtime from our pkgs and skip that phase for every
        # package the flake pins.
        package =
          let
            root = inputs.comfyui.outPath;
            # Same base as the flake: unfree CUDA packages, no system overlays.
            comfyPkgs = import inputs.nixpkgs {
              system = pkgs.stdenv.hostPlatform.system;
              config.allowUnfree = true;
            };
            versions = import "${root}/nix/versions.nix";
            comfyuiSrc = comfyPkgs.fetchFromGitHub {
              owner = "Comfy-Org";
              repo = "ComfyUI";
              rev = "908b255d84823bcd8449ce149bdd1ef3706a6490";
              hash = "sha256-gZmw9PeNw3ciwHGnoBujQWaExzGykNFVaAlV6dIWyY4=";
            };
            pythonOverridesBase = import "${root}/nix/python-overrides.nix" {
              inherit versions;
              pkgs = comfyPkgs;
              gpuSupport = "cuda";
              rocmChannel = "rocm71";
            };
            pythonOverrides =
              final: prev:
              let
                base = pythonOverridesBase final prev;
              in
              mapAttrs (
                _: package:
                if isAttrs package && package ? overrideAttrs then
                  package.overrideAttrs (_: {
                    dontCheckPythonMetadata = true;
                  })
                else
                  package
              ) base;
          in
          (import "${root}/nix/packages.nix" {
            pkgs = comfyPkgs;
            inherit
              comfyuiSrc
              pythonOverrides
              versions
              ;
            inherit (comfyPkgs) lib;
            gpuSupport = "cuda";
          }).default;
      };

      # Comfyui makes unrecognised outbound traffic, so keep it loopback-only:
      # only the local web UI at 127.0.0.1:8025 stays reachable.
      systemd-nix.dropIns."comfyui.service".network-isolation.Service = {
        IPAddressDeny = "any";
        IPAddressAllow = "localhost";
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
          "AF_NETLINK"
        ];
      };
    };
}
