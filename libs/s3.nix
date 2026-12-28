{ self }:
let
  inherit (self.attrsets) optionalAttrs;
  inherit (self.strings) makeBinPath;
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
      Unit = {
        After = "${service}.service";
        Requires = "${service}.service";
      };
      Service = {
        Type = "oneshot";
        TimeoutStartSec = "10min";
        ExecStart = execStart;
      }
      // optionalAttrs (path != null) {
        Environment.PATH = makeBinPath path;
      }
      // serviceConfig;
      Install.WantedBy = "multi-user.target";
    };
}
