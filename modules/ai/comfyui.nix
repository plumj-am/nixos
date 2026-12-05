{ self, ... }:
{
  flake.nixosModules.comfyui =
    {
      inputs,
      ...
    }:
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
      };

      # Comfyui makes unrecognised outbound traffic, so keep it loopback-only:
      # only the local web UI at 127.0.0.1:8025 stays reachable.
      systemd.services.comfyui.serviceConfig = {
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
