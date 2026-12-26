{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.syncthing;
  flake.nixosModules.syncthing =
    { lib, config, ... }:
    let
      inherit (lib.attrsets) attrNames mapAttrs;
      inherit (lib.constants) tailnet;
      inherit (lib.lists) singleton;
      inherit (config.users.users.jam) home;

      mkDevice = host: id: {
        inherit id;
        addresses = singleton "tcp://${host}.${tailnet}:22000";
      };

      devices = mapAttrs mkDevice {
        # blackwell = "";
        date = "BVND7WF-QAPBTO3-N22MJMT-SLO35ES-7CTST5I-ANUN6ZW-4P3D3OU-O5E7EAS";
        kiwi = "AWF34JY-6S36KPK-LU45ON5-RSEXMTR-BV7KHEP-AUFZQM7-QNXGLDW-UTUVOAW";
        # lime = "";
        # pear = "";
        plum = "5A4RCFA-WW2UZCX-O2Z5K6T-RR7KGBF-BNLSH4G-F473CGF-VTVBQFD-3F7OBQV";
        sloe = "L2XEYOJ-34LP234-CTOZMSE-VHLQBOZ-JFSPKTK-H33LAML-XKDA5PU-4TYKCQI";
        yuzu = "R2J6HGL-FX7UB2G-55WVDS3-QD54GPO-QCQADZM-X4WUP7R-D2LOZTD-HFDIWAQ";
      };

      mkFolder =
        {
          id,
          label,
          path,
          ignorePatterns ? null,
        }:
        {
          inherit
            id
            ignorePatterns
            label
            path
            ;
          devices = attrNames devices;
          type = "sendreceive";
          ignorePerms = true;
          versioning = {
            type = "staggered";
            params = {
              cleanInterval = "7200"; # 2h
              maxAge = "2592000"; # 30d
            };
          };
        };
    in
    {
      systemd.tmpfiles.rules = [
        "d ${home}/.agents 0755 jam users -"
        "d ${home}/.agents/skills 0755 jam users -"
        "d ${home}/.omp 0755 jam users -"
        "d ${home}/.omp/agent 0700 jam users -"
        "d ${home}/.omp/agent/managed-skills 0755 jam users -"
      ];

      services.syncthing = {
        enable = true;
        user = "jam";
        group = "users";
        dataDir = home;
        overrideDevices = true;
        overrideFolders = true;

        settings = {
          inherit devices;

          options = {
            relaysEnabled = true;
            localAnnounceEnabled = true;
            urAccepted = -1;
          };

          folders = {
            agent-skills = mkFolder {
              id = "jam-agent-skills";
              label = "Agent Skills";
              path = "${home}/.agents/skills";
              # Managed in `./ai/skills.nix`.
              ignorePatterns = singleton "jj-stack";
            };

            omp-managed-skills = mkFolder {
              id = "jam-omp-managed-skills";
              label = "OMP Managed Skills";
              path = "${home}/.omp/agent/managed-skills";
            };
          };
        };
      };
    };
}
