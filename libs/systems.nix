{ self }:
let
  inherit (self.attrsets) optionalAttrs;
  inherit (self.modules) mkDefault;
  inherit (self.trivial) pathExists;

  # Boilerplate every host repeats: identity, platform, state version, sops
  # secrets and the facter report. Per-host inventory supplies the platform;
  # the secret files are discovered so a host without one stays evaluable.
  hostModule =
    class: hostName:
    let
      hostSecrets = ../secrets + "/${hostName}";
      perHostStoreKey = hostSecrets + "/nix-store-key.yaml";
      legacyStoreKeys = ../secrets/all/nix-store-keys.yaml;
      hasStoreKey = self.hosts.${hostName}.storePublicKey != null;
      facterReport = ../hosts/facter + "/${hostName}.json";
    in
    {
      networking.hostName = hostName;
      nixpkgs.hostPlatform = mkDefault self.hosts.${hostName}.system;
      # TODO: Maybe this shouldn't be here?
      system.stateVersion = mkDefault (if class == "darwin" then 6 else "26.05");

      sops.secrets =
        optionalAttrs (pathExists (hostSecrets + "/password.yaml")) {
          password = {
            sopsFile = hostSecrets + "/password.yaml";
            neededForUsers = true;
          };
        }
        // optionalAttrs (pathExists (hostSecrets + "/id.yaml")) {
          id.sopsFile = hostSecrets + "/id.yaml";
        }
        // optionalAttrs (hasStoreKey && pathExists perHostStoreKey) {
          nix-store-key.sopsFile = perHostStoreKey;
        }
        // optionalAttrs (hasStoreKey && !pathExists perHostStoreKey && pathExists legacyStoreKeys) {
          nix-store-key = {
            sopsFile = legacyStoreKeys;
            key = hostName;
          };
        };
    }
    // optionalAttrs (class == "nixos" && pathExists facterReport) {
      hardware.facter.reportPath = facterReport;
    };
in
{
  systems.darwinSystem =
    hostName: module:
    { inputs, ... }:
    {
      flake.darwinConfigurations.${hostName} = inputs.nix-darwin.lib.darwinSystem {
        specialArgs = { inherit inputs; };

        lib = self;

        modules = [
          inputs.self.darwinModules.default

          module

          (hostModule "darwin" hostName)
        ];
      };
    };

  systems.nixosSystem =
    hostName: module:
    { inputs, ... }:
    {
      flake.nixosConfigurations.${hostName} = inputs.nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs; };

        lib = self;

        modules = [
          inputs.self.nixosModules.default

          module

          (hostModule "nixos" hostName)
        ];
      };
    };
}
