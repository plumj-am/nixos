{ self }:
let
  inherit (self.modules) merge;
in
{
  ferron = {
    proxyVhost =
      config:
      {
        proxy,
        content ? null,
      }:
      merge config.services.ferron.sslTemplate {
        inherit proxy;
        config =
          if content != null then
            content
          else
            # kdl
            ''
              ${config.services.ferron.headers}
            '';
      };
  };
}
