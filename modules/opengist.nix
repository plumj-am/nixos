{ lib, ... }:
let
  inherit (lib.constants) domain;
in
{
  publicVhosts."gist.${domain}" = [ "plum" ];

  flake.nixosModules.opengist =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) systemdHardened;
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (config.flake) entities;
      inherit (config.networking) domain hostName;
      inherit (config.sops) secrets;

      fqdn = "gist.${domain}";
      port = 8002;
      forgejoUrl = config.services.forgejo.settings.server.SSH_DOMAIN;

      user = config.services.forgejo.user;
      workDir = "/var/lib/opengist";

      # OpenGist 1.16.0's checkPhase test in internal/web/handlers/api/v1
      # grows past 20 GiB and never finishes, so the sandbox OOM-kills it.
      # Runtime does not need the tests; build the package without them.
      opengist = pkgs.opengist.overrideAttrs (_: {
        doCheck = false;
      });
    in
    {
      assertions = singleton {
        assertion = config.services.forgejo.enable;
        message = "The opengist module should be used on the host running Forgejo, but you're trying to enable it on '${hostName}'.";
      };

      sops.secrets."opengist/environment" = {
        sopsFile = ../secrets/services/opengist.yaml;
        owner = user;
      };

      systemd-nix.units."opengist.service" = {
        Unit = {
          Description = "OpenGist";
          After = [
            "network.target"
            "forgejo.service"
          ];
          Requires = "forgejo.service";
        };

        Service = systemdHardened // {
          # Opengist 1.15 binds its listener but never sends READY=1, so
          # `Type = "notify"` made systemd kill the fully-started process at
          # TimeoutStartUSec (90s) and restart it, over and over. It serves
          # fine in between, which is why the site answered intermittently.
          Type = "exec";
          User = user;
          Group = user;
          ExecStart = "${getExe opengist} --config /etc/opengist/config.yml";
          Restart = "always";
          WorkingDirectory = workDir;
          EnvironmentFile = secrets."opengist/environment".path;
          # `git config --global` writes `$HOME/.gitconfig` at startup.
          # `systemdHardened` sets `ProtectSystem = "strict"`, which makes the
          # forgejo user's home read-only, so use the writable data directory.
          Environment = {
            HOME = workDir;
            PATH = lib.makeBinPath (singleton pkgs.gitMinimal);
          };

          RuntimeDirectory = "opengist";
          ReadWritePaths = workDir;
        };

        Install.WantedBy = "multi-user.target";
      };

      services.ferronVhosts.${fqdn} = lib.ferron.proxyVhost config {
        proxy = "http://0.0.0.0:${toString port}";
      };

      environment.etc."opengist/config.yml".text = # yml
        ''
          log-level: warn

          opengist-home: ${workDir}
          external-url: https://${fqdn}

          git.default-branch: master

          http.port: ${toString port}
          ssh.git-enabled: false

          gitea.name: ${forgejoUrl}
          gitea.url: https://${forgejoUrl}/

          custom.name: ${entities.people.self.fullName}'s Gist Server
          custom.static-links:
            - name: <${config.services.forgejo.settings.DEFAULT.APP_NAME}>
              path: https://${forgejoUrl}
        '';
    };
}
