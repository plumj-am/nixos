# deadnix: skip
{ self, ... }:
let
  inherit (self.attrsets) attrNames attrValues mapAttrsToList;
  inherit (self.lists) filter map sort;
in
{
  constants = {
    tailnet = "taild29fec.ts.net";

    storePublicKeys =
      self.hosts
      |> attrValues
      |> map (host: host.storePublicKey)
      |> filter (key: key != null);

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

    # Hosts that serve `evix worker` over the tailnet, and how many parallel
    # connections the master opens to each. Kept here because the client shim
    # is a package and cannot read a host's NixOS module.
    #
    # One connection per host: each worker is a fresh Nix evaluator that loads
    # the flake's inputs before the handshake completes, and evix's setup
    # deadline is 30 seconds. Two per host miss it on a cold cache.
    evix = {
      port = 7357;
      remotes =
        let
          candidates =
            map (host: {
              inherit host;
              inherit (self.hosts.${host}) evixWorkers speedFactor;
            })
            <| attrNames self.hosts;

          active = filter (candidate: candidate.evixWorkers > 0) candidates;
        in
        map (candidate: {
          inherit (candidate) host;
          workers = candidate.evixWorkers;
        })
        <| sort (a: b: a.speedFactor > b.speedFactor) active;
    };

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
