{ self, lib, ... }:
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
          text = # ssh
            ''
              StrictHostKeyChecking accept-new
              IdentitiesOnly yes

              Host *
                SetEnv COLORTERM="truecolor" TERM="xterm-256color"
                ControlMaster auto
                ControlPersist 60m
                ServerAliveCountMax 2
                ServerAliveInterval 60
                IdentityFile ${config.directory}/.ssh/${sshKeyFile}

              Host gerrit
                HostName gerrit.${lib.constants.domain}
                ControlMaster auto
                ControlPersist 60m
                User ${githubHandle}
                Port 29418
                IdentityFile ${config.directory}/.ssh/${sshKeyFile}
            '';
        };
      };
  };
in
{
  flake.darwinModules.default = self.darwinModules.ssh;
  flake.darwinModules.ssh =
    {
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
        extraConfig = # sshd_config
          ''
            HostKey ${config.sops.secrets.id.path}
            PasswordAuthentication no
            KbdInteractiveAuthentication no
            AcceptEnv SHELLS COLORTERM
          '';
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
      inherit (lib.strings) concatStringsSep;
      inherit (config.flake) entities;

      hostNames = attrNames lib.hosts;
      sshBuilders = concatStringsSep " " (
        attrNames (filterAttrs (_: host: host.speedFactor != null) lib.hosts)
      );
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
        settings = {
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

      programs.ssh.extraConfig = # ssh
        ''
          Host git.${domain}
            IdentityFile ${config.sops.secrets.id.path}

          # Remote builders: nix execs ssh with no -o overrides, so this is the
          # only place its connection can be bounded. A dead channel then
          # becomes an error instead of a build that never reports.
          Host ${sshBuilders}
            ConnectTimeout 10
            ServerAliveInterval 15
            ServerAliveCountMax 3
            BatchMode yes
        '';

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
      services.openssh.settings = {
        AllowUsers = entities.groveSystemsUsernames;
        AllowGroups = singleton "grove-systems";
      };
    };
}
