{ self, ... }:
{
  flake.commonModules.default = self.commonModules.ai-providers;
  flake.commonModules.ai-providers =
    { lib, ... }:
    let
      inherit (lib.constants) llamaCppPort tailnet vine;
    in
    {
      config.ai.providers.vineProxy = {
        name = "vine";
        baseUrl = "http://${vine.host}.${tailnet}:${toString vine.port}/v1";
        apiKey = "sk-vine-local"; # accepted by vine; subs live in vine env
        type = "openai-compatible";
        auth = "none";
      };

      config.ai.providers.llamaCpp = {
        name = "llama.cpp";
        baseUrl = "http://127.0.0.1:${toString llamaCppPort}";
        type = "openai-compatible";
        auth = "none";
        discoveryType = "llama.cpp";
      };
    };
}
