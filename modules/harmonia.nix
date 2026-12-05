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
      inherit (lib.constants) tailnet;
      inherit (lib.lists) filter optional;
      inherit (config.networking) hostName;
      inherit (config.sops) secrets;

      port = 5000;

      hosts = [
        "plum"
        "kiwi"
        # "blackwell"
        "sloe"
        "date"
        # "pear"
        "yuzu"
      ];
    in
    {
      services.harmonia.cache = {
        enable = true;
        signKeyPaths = optional (secrets ? nix-store-key) secrets.nix-store-key.path;
        settings = {
          bind = "[::]:${toString port}";
          workers = 4;
          max_connection_rate = 256;
          # Lower priority than nix-community.cachix.org so we only fallback to our
          # slower caches if necessary.
          priority = 42;
          enable_compression = true;
        };
      };

      # Only expose harmonia on tailscale interface (ts0).
      networking.firewall.extraCommands = ''
        iptables -A nixos-fw -i ts0 -p tcp --dport ${toString port} -j nixos-fw-accept
        ip6tables -A nixos-fw -i ts0 -p tcp --dport ${toString port} -j nixos-fw-accept
      '';

      nix.settings = {
        trusted-users = [ "harmonia" ];
        extra-substituters =
          map (h: "http://${h}.${tailnet}:${toString port}") <| filter (h: h != hostName) hosts;
        trusted-public-keys = lib.constants.storePublicKeys;
      };
    };
}
