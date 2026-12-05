{ lib, ... }:
let
  inherit (lib.options) mkOption;
  inherit (lib.types) attrsOf listOf str;
in
{
  options.publicVhosts = mkOption {
    type = attrsOf (listOf str);
    default = { };
    description = ''
      Public HTTPS virtual hosts mapped to the host names that serve them.
      Declared at the flake-parts layer so uptime-kuma can seed monitors
      without evaluating every host in self.nixosConfigurations, and verified
      against each web-server host's services.ferronVhosts via assertions.
    '';
  };
}
