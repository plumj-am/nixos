{
  flake.nixosModules.cuda =
    { lib, config, ... }:
    let
      inherit (lib.modules) mkIf;

      isNvidiaGpu = config.systemInfo.gpu.vendor == "nVidia Corporation";
    in
    {
      key = "nixosModules.cuda";

      unfree.allowedNames = mkIf isNvidiaGpu [
        "cccl"
        "cuda_crt"
        "cuda_cudart"
        "cuda_nvcc"
        "cuda_nvml_dev"
        "libcublas"
        "libnvvm"
        "cuda_nvrtc"
      ];

      nix.settings = {
        extra-substituters = [
          "https://cache.flox.dev"
          "https://cache.nixos-cuda.org"
        ];
        extra-trusted-public-keys = [
          "flox-cache-public-1:7F4OyH7ZCnFhcze3fJdfyXYLQw/aV7GEed86nQ7IsOs="
          "cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M="
        ];
      };
    };
}
