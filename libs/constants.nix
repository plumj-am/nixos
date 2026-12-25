# deadnix: skip
{ self, ... }:
let
  inherit (self.attrsets) attrValues mapAttrsToList;
  inherit (self.lists) filter;
  inherit (self.modules) mkForce;
in
{
  constants = {
    tailnet = "taild29fec.ts.net";

    storePublicKeys =
      self.hosts
      |> attrValues
      |> map (host: host.storePublicKey)
      |> filter (key: key != null);

    groveDeployService = {
      flake = "github:grove-systems/grove";
      flake_path = mkForce null;
      nixpkgs_path = mkForce null;
      auto_update = {
        enable = true;
        interval = "hourly";
      };
    };

    # Remote build machine entries derived from `lib.hosts`, excluding `hostName`.
    buildMachinesFor =
      hostName:
      self.hosts
      |> mapAttrsToList (name: host: { inherit host name; })
      |> filter ({ name, host }: name != hostName && host.speedFactor != null)
      |> map (
        { name, host }:
        {
          hostName = name;
          maxJobs = host.threads;
          inherit (host) speedFactor system;
          protocol = "ssh-ng";
          sshUser = "build";
          sshKey = "/root/.ssh/id";
          supportedFeatures = [
            "auto-allocate-uids"
            "benchmark"
            "big-parallel"
            "builder-rpc-v0"
            "ca-derivations"
            "veneers"
            "cgroups"
            "kvm"
            "nixos-test"
            "recursive-nix"
            "uid-range" # For nspawn vm tests.
          ];
        }
      );

    systemdHardened = {
      RuntimeDirectoryMode = "0755";
      ProcSubset = "pid";
      ProtectProc = "invisible";
      UMask = "0027";
      CapabilityBoundingSet = "";
      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      PrivateDevices = true;
      PrivateUsers = true;
      ProtectHostname = true;
      ProtectClock = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
      ];
      RestrictNamespaces = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      RemoveIPC = true;
      PrivateMounts = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = [
        "~@cpu-emulation @debug @keyring @mount @obsolete @privileged @setuid"
        "setrlimit"
      ];
    };
  };
}
