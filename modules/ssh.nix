{
  self,
  inputs,
  lib,
  ...
}:
let
  inherit (lib.constants) githubHandle sshKeyFile;

  sshConfigBase = {
    hjemModule =
      { config, ... }:
      {
        # HACK: Use copy type to prevent permissions issues on the resulting symlink.
        # Otherwise we get this error:
        # "Bad owner or permissions on /home/jam/.ssh/config"
        files.".ssh/config" = {
          permissions = "0600";
          type = "copy";
          inherit
            (inputs.typed.lib.openssh.mkClientConfig {
              settings = {
                StrictHostKeyChecking = "accept-new";
                IdentitiesOnly = true;
              };
              hosts = [
                {
                  host = "gerrit";
                  settings = {
                    HostName = "gerrit.${lib.constants.domain}";
                    User = githubHandle;
                    Port = 29418;
                    IdentityFile = "${config.directory}/.ssh/${sshKeyFile}";
                  };
                }
                {
                  host = "*";
                  settings = {
                    SetEnv = [
                      "COLORTERM=truecolor"
                      "TERM=xterm-256color"
                    ];
                    ControlMaster = "auto";
                    ControlPath = "~/.ssh/cm-%C";
                    ControlPersist = "60m";
                    ServerAliveCountMax = 2;
                    ServerAliveInterval = 60;
                    IdentityFile = "${config.directory}/.ssh/${sshKeyFile}";
                  };
                }
              ];
            })
            text
            ;
        };
      };
  };
in
{
  flake.darwinModules.default = self.darwinModules.ssh;
  flake.darwinModules.ssh =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;
    in
    {
      imports = singleton sshConfigBase;

      environment.systemPackages = singleton pkgs.openssh;

      services.openssh = {
        enable = true;
        extraConfig =
          (inputs.typed.lib.openssh.mkConfig {
            settings = {
              HostKey = config.sops.secrets.id.path;
              PasswordAuthentication = false;
              KbdInteractiveAuthentication = false;
              AcceptEnv = [
                "SHELLS"
                "COLORTERM"
              ];
            };
          }).text;
      };
    };

  flake.nixosModules.default = self.nixosModules.ssh;
  flake.nixosModules.ssh =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.attrsets) attrNames filterAttrs listToAttrs;
      inherit (lib.constants) domain;
      inherit (lib.lists) map singleton;
      inherit (config.flake) entities;

      hostNames = attrNames lib.hosts;
      sshBuilders = attrNames (filterAttrs (_: host: host.speedFactor != null) lib.hosts);
    in
    {
      imports = [
        sshConfigBase
        self.serviceModules.tarssh
      ];

      environment.systemPackages = singleton pkgs.openssh;

      networking.firewall.allowedTCPPorts = [
        2222 # TODO: tarssh
        22
      ];

      programs.ssh.startAgent = true;

      services.openssh = {
        enable = true;
        hostKeys = singleton {
          type = "ed25519";
          inherit (config.sops.secrets.id) path;
        };
      };

      typed.openssh.settings = {
        AllowUsers = [
          "root"
          entities.people.self.userName
        ];
        AllowGroups = [
          "root"
          "wheel"
        ];
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        AcceptEnv = [
          "SHELLS"
          "COLORTERM"
        ];
      };

      programs.ssh.knownHosts =
        let
          keys = config.flake.entities.sshKeys;
        in
        listToAttrs (
          map (name: {
            inherit name;
            value.publicKey = keys.${name};
          }) hostNames
        )
        // {
          "git.${domain}" = {
            publicKey = config.flake.entities.sshKeys.plum;
          };
        };

      typed.openssh.client.hosts = [
        {
          host = "git.${domain}";
          settings.IdentityFile = config.sops.secrets.id.path;
        }
        # Remote builders: nix execs ssh with no -o overrides, so this is the
        # only place its connection can be bounded. A dead channel then
        # becomes an error instead of a build that never reports.
        {
          host = sshBuilders;
          settings = {
            ConnectTimeout = 10;
            ServerAliveInterval = 15;
            ServerAliveCountMax = 3;
            BatchMode = true;
          };
        }
      ];

      services.tarssh = {
        enable = false; # TODO: enable
        listenAddress = "[::]";
        listenPort = 22;
        openFirewall = true;
      };
    };

  flake.nixosModules.openssh-grove-systems =
    { lib, config, ... }:
    let
      inherit (lib.lists) singleton;
      inherit (config.flake) entities;
    in
    {
      typed.openssh.settings = {
        AllowUsers = entities.groveSystemsUsernames;
        AllowGroups = singleton "grove-systems";
      };
    };
}
