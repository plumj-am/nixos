{ self, ... }:
{
  flake.nixosModules.system-info = self.nixosModules.system-info-options;
  flake.nixosModules.system-info-options =
    { lib, config, ... }:
    let
      inherit (lib.lists) elemAt;
      inherit (lib.options) mkOption;
      inherit (lib.types)
        bool
        int
        nullOr
        str
        ;
      inherit (config.hardware.facter) report;

      hardware = report.hardware or { };
      cpus = hardware.cpu or [ ];
      gpuCards = hardware.graphics_card or [ ];

      cpu = if cpus != [ ] then elemAt cpus 0 else { };
      cores = cpu.cores or 4;
      threads = cpu.siblings or 4;

      gpu = if gpuCards != [ ] then elemAt gpuCards 0 else { };
      gpuExists = gpuCards != [ ];
      gpuVendor = (gpu.vendor or { }).name or null;
      isNvidia = gpuVendor == "nVidia Corporation";
    in
    {
      options.systemInfo = {
        cores = mkOption {
          type = int;
          default = cores;
          readOnly = true;
          description = "CPU cores derived from facter report";

        };
        threads = mkOption {
          type = int;
          default = threads;
          readOnly = true;
          description = "CPU threads derived from facter report";
        };
        gpu = {
          exists = mkOption {
            type = bool;
            default = gpuExists;
            readOnly = true;
            description = "GPU existence derived from facter report";
          };
          vendor = mkOption {
            type = nullOr str;
            default = gpuVendor;
            readOnly = true;
            description = "GPU vendor derived from facter report";
          };
          isNvidia = mkOption {
            type = bool;
            default = isNvidia;
            readOnly = true;
            description = "Whether the detected GPU is an NVIDIA card";
          };
        };
      };
    };
}
