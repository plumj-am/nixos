{
  flake.nixosModules.renovate =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) grove;
      inherit (lib.lists) singleton;
      inherit (lib.modules) mkForce;
    in
    {
      users.users.renovate = {
        isSystemUser = true;
        group = "renovate";
      };
      users.groups.renovate = { };

      sops.secrets."renovate/token" = {
        sopsFile = ../secrets/services/renovate.yaml;
        owner = "renovate";
        group = "renovate";
        mode = "0600";
      };

      systemd.services.renovate.serviceConfig = {
        DynamicUser = mkForce false;

        MemoryHigh = "256M";
        MemoryMax = "512M";
      };

      services.renovate = {
        enable = true;
        runtimePackages = [
          pkgs.cargo # I don't think it not being nightly matters here.
          pkgs.openssh # For ssh-keygen.
        ];
        schedule = "daily";
        credentials.RENOVATE_TOKEN = config.sops.secrets."renovate/token".path;
        settings = {
          platform = "github";
          gitAuthor = "grove-keeper <grove-keeper@plumj.am>";
          repositories = singleton grove.repoRef;
          onboardingPrTitle = "renovate: configure";
          configFileNames = singleton ".github/renovate.json";
          productLinks = { };
        };
      };
    };
}
