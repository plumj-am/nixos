# deadnix: skip
{ self, ... }:
let
  inherit (self.attrsets) attrValues mapAttrsToList;
  inherit (self.lists) filter;
  inherit (self.modules) mkForce;

  tailnet = "taild29fec.ts.net";

  graftCache = "graft-cache.${tailnet}";
  graftCacheUrl = "http://${graftCache}";

  buildUser = "build";
  sshKeyFile = "id";
  rootSshKey = "/root/.ssh/${sshKeyFile}";

  grove = {
    org = "grove-systems";
    repo = "grove";
    repoRef = "grove-systems/grove";
  };

  nixSystemFeatures = [
    "benchmark"
    "big-parallel"
    "builder-rpc-v0"
    "kvm"
    "nixos-test"
    "recursive-nix"
    "uid-range" # For nspawn vm tests.
  ];

  buildMachineFeatures = [
    "auto-allocate-uids"
    "ca-derivations"
    "cgroups"
    "veneers"
  ]
  ++ nixSystemFeatures;
in
{
  constants = {
    inherit
      buildUser
      graftCache
      graftCacheUrl
      grove
      nixSystemFeatures
      rootSshKey
      sshKeyFile
      tailnet
      ;

    domain = "plumj.am";
    githubHandle = "plumj-am";

    graftCachePublicKey = "graft-cache-1:cJVyGZWQ+v4vG6ajYspWHD5NFvOhJAk7cFbxh/hmSiI=";
    fdLimit = "524288:524288";
    themeStatePath = "/etc/theme.json";

    graft = {
      host = "sloe";
      port = 8019;
    };

    graph = {
      host = "sloe";
      port = 8027;
    };

    vine = {
      host = "plum";
      port = 8023;
    };

    llamaCppPort = 11435;

    s3 = {
      host = "sloe";
      garageApiPort = 8015;
      rustfsApiPort = 9015;
      nixBucket = "nix";
      backupsBucket = "backups";
    };

    mcp = {
      grep = "https://mcp.grep.app";
      context7 = "https://mcp.context7.com/mcp";
    };

    rustComponents = [
      "cargo"
      "clippy"
      "miri"
      "rustc"
      "rust-analyzer"
      "rustfmt"
      "rust-std"
      "rust-src"
    ];

    storePublicKeys =
      self.hosts
      |> attrValues
      |> map (host: host.storePublicKey)
      |> filter (key: key != null);

    # A push to the default branch deploys: every run resolves this
    # reference with `nix flake metadata`, so the artifact follows HEAD
    # instead of the revision this host pins. The fetch is HTTPS with the
    # root-readable `access-tokens` entry; that PAT must be authorised for
    # the `grove-systems` org, because `git+ssh` refs cannot carry the
    # `narHash` that `deploy` locks them with.
    groveDeployService = {
      flake = "github:${grove.repoRef}";
      flake_path = mkForce null;
      nixpkgs_path = mkForce null;
      auto_update = {
        enable = true;
        interval = "daily";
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
          sshUser = buildUser;
          sshKey = rootSshKey;
          supportedFeatures = buildMachineFeatures;
        }
      );

    systemdHardened = {
      RuntimeDirectoryMode = "0755";
      ProcSubset = "pid";
      ProtectProc = "invisible";
      UMask = "0027";
      CapabilityBoundingSet = [ ];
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
