{ self, ... }:
{
  flake.nixosModules.default.imports = [
    self.nixosModules.networking
    self.nixosModules.hosts
  ];
  flake.nixosModules.networking =
    { lib, config, ... }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.modules) mkDefault;
      inherit (config.flake) entities;
    in
    {
      networking.networkmanager = {
        enable = true;
        wifi.powersave = false;
      };

      users.users.${entities.people.self.userName}.extraGroups = singleton "networkmanager";

      networking.firewall.enable = true;

      networking.useDHCP = mkDefault true;
      networking.interfaces = { };
    };

  flake.nixosModules.desktop = self.nixosModules.networking-desktop;
  flake.nixosModules.networking-desktop = {
    programs.nm-applet.enable = true;
  };

  flake.nixosModules.dynamic-mac-address = {
    networking.networkmanager.settings.connection = {
      "wifi.cloned-mac-address" = "stable";
      "ethernet.cloned-mac-address" = "stable";
      "connection.stable-id" = "\${CONNECTION}/\${BOOT}";
      "ipv4.dhcp-send-hostname" = "false";
    };
  };

  flake.nixosModules.hosts =
    { lib, ... }:
    let
      inherit (lib.constants) graftCache tailnet;
      inherit (lib.lists) singleton;
    in
    {
      networking.hosts = {
        "100.127.89.136" = singleton graftCache;
        "fd7a:115c:a1e0::a839:5989" = singleton graftCache;

        "100.94.223.95" = singleton "sloe.${tailnet}";
      };
    };
}
