{ self, ... }:
{
  flake.nixosModules.desktop = self.nixosModules.forgejo-cli;
  flake.nixosModules.forgejo-cli =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      inherit (lib.constants) domain;
      inherit (lib.lists) singleton;
      inherit (config.flake) entities;
      inherit (config.sops) secrets;
    in
    {
      sops.secrets."forgejo-cli/config" = {
        sopsFile = ../secrets/services/forgejo.yaml;
        owner = entities.people.self.userName;
        mode = "600";
      };

      # Elvish functions shadow the command of the same name, so the alias
      # would call itself there.
      parrot.aliases.fj = {
        command = "fj --host https://git.${domain}";
        shells = [
          "bash"
          "zsh"
          "fish"
          "nushell"
          "tcsh"
          "xonsh"
        ];
      };

      environment.systemPackages = singleton pkgs.forgejo-cli;

      hjemModule = {
        xdg.data.files."forgejo-cli/keys.json".source = secrets."forgejo-cli/config".path;
      };
    };
}
