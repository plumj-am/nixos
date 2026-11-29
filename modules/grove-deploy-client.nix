{
  flake.nixosModules.grove-deploy-client =
    {
      inputs,
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.lists) singleton;

      grovePkgs = inputs.grove.packages.${pkgs.stdenv.hostPlatform.system};
    in
    {
      imports = singleton inputs.grove.nixosModules.deploy;

      # `eval_user = null` runs Nix as root, which reads the root-only
      # `access-tokens` for pinned-mode fetches of the private flake.
      services.deploy = {
        enable = true;
        package = grovePkgs.deploy;
        eval_user = null;
      };

      # `deploy` creates `deploy-<name>-auto.timer` but defines no matching
      # service and sets no `Unit=`, so the timer would target the nonexistent
      # default target. The boot-time `deploy-<name>.service` cannot stand in:
      # it is a `RemainAfterExit` oneshot, so a timer start of it is a no-op.
      systemd.services =
        lib.mapAttrs' (
          name: _service:
          lib.nameValuePair "deploy-${name}-auto" {
            description = "deploy: update ${name}";
            after = [
              "network-online.target"
              "nix-daemon.service"
              "deploy.target"
            ];
            path = with pkgs; [
              nix
              util-linux
              systemd
              coreutils
            ];
            serviceConfig = {
              Type = "oneshot";
              ExecStart = "${config.services.deploy.package}/bin/deploy update ${name} --unattended";
            };
          }
        )
        (lib.filterAttrs (_name: service: service.auto_update.enable) config.services.deploy.services);
    };
}
