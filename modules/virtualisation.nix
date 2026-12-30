{ self, ... }:
{
  flake.nixosModules.desktop = self.nixosModules.docker-rootless;
  flake.nixosModules.docker-rootless =
    {
      inputs,
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.meta) getExe;
      dockerLib = inputs.typed.lib.docker.forDocker pkgs.docker;
    in
    {
      virtualisation.docker.rootless = {
        enable = true;
        setSocketVariable = true; # Doesn't seem to work?
        extraPackages = [
          pkgs.iptables
          pkgs.nftables
        ];
        daemon.settings =
          (dockerLib.evalConfig {
            modules = [
              {
                settings = {
                  default-runtime = "youki";
                  runtimes.youki.path = getExe pkgs.youki;
                };
              }
            ];
          }).settings;
      };

      boot.kernelModules = [
        "xt_addrtype"
        "iptable_nat"
        "ip_tables"
        "nf_nat"
        "bridge"
        "veth"
        "br_netfilter"
      ];
      typed.sysctl.sysctl = {
        "net.bridge.bridge-nf-call-iptables" = 1;
        "net.bridge.bridge-nf-call-ip6tables" = 1;
      };
    };
}
