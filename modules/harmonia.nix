{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.harmonia;
  flake.nixosModules.harmonia =
    {
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) attrNames filterAttrs;
      inherit (lib.constants) tailnet;
      inherit (lib.lists) filter optional;
      inherit (config.networking) hostName;
      inherit (config.sops) secrets;

      port = 5000;

      tailscaleInterface = config.services.tailscale.interfaceName;

      hosts = attrNames (filterAttrs (_: host: host.harmonia) lib.hosts);
    in
    {
      services.harmonia.cache = {
        enable = true;
        signKeyPaths = optional (secrets ? nix-store-key) secrets.nix-store-key.path;
        settings = {
          bind = "[::]:${toString port}";
          workers = 4;
          max_connection_rate = 256;
          # Below nix-community.cachix.org; use our slower caches only as fallback.
          priority = 42;
          enable_compression = true;
        };
      };

      # Only expose harmonia on the Tailscale interface.
      networking.firewall.extraCommands = ''
        iptables -A nixos-fw -i ${tailscaleInterface} -p tcp --dport ${toString port} -j nixos-fw-accept
        ip6tables -A nixos-fw -i ${tailscaleInterface} -p tcp --dport ${toString port} -j nixos-fw-accept
      '';

      typed.nix-conf.settings = {
        trusted-users = [ "harmonia" ];
        extra-substituters =
          map (h: "http://${h}.${tailnet}:${toString port}") <| filter (h: h != hostName) hosts;
        extra-trusted-public-keys = lib.constants.storePublicKeys;
      };
    };
}
