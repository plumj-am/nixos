lib:
let
  inherit (lib.attrsets) mapAttrs' nameValuePair;

  modelAttrRenames = {
    inputTypes = "input";
    context = "contextWindow";
    maxOutput = "maxTokens";
    costPerMillion = "cost";
  };
in
{
  toOmpModel = mapAttrs' (name: value: nameValuePair (modelAttrRenames.${name} or name) value);
}
