{ self }:
let
  inherit (self.attrsets) optionalAttrs;
  inherit (self.lists) singleton;
in
{
  s3.bootstrapService =
    service:
    {
      execStart,
      path ? null,
      serviceConfig ? { },
    }:
    {
      after = singleton "${service}.service";
      requires = singleton "${service}.service";
      wantedBy = singleton "multi-user.target";
      serviceConfig = {
        Type = "oneshot";
        TimeoutStartSec = "10min";
      }
      // serviceConfig
      // {
        inherit execStart;
      };
    }
    // optionalAttrs (path != null) { inherit path; };
}
