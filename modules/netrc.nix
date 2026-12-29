{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.netrc;
  flake.nixosModules.netrc =
    { config, ... }:
    let
      userName = config.flake.entities.people.self.userName;
    in
    {
      typed.nix-conf.settings.netrc-file = config.sops.secrets."netrc/system".path;

      sops.secrets = {
        "netrc/system" = {
          sopsFile = ../secrets/all/netrc.yaml;
          path = "/etc/.netrc";
          owner = "root";
          mode = "600";
        };
        "netrc/jam" = {
          sopsFile = ../secrets/all/netrc.yaml;
          path = "${config.users.users.${userName}.home}/.netrc";
          owner = userName;
          mode = "600";
        };
        "netrc/root" = {
          sopsFile = ../secrets/all/netrc.yaml;
          path = "${config.users.users.root.home}/.netrc";
          owner = "root";
          mode = "600";
        };
      };
    };
}
