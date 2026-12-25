lib:
let
  inherit (lib.attrsets) mapAttrs' nameValuePair;
  inherit (lib.meta) getExe;
  inherit (lib.strings) concatMapStringsSep;

  modelAttrRenames = {
    inputTypes = "input";
    context = "contextWindow";
    maxOutput = "maxTokens";
    costPerMillion = "cost";
  };

  # `skills add`/`gh skill install` list skills instead of installing when
  # no skill is named, so an empty list means "every skill in the repo".
  # Keep the star quoted: nushell glob-expands a bare `*`.
  npmSkillFlags =
    entry:
    if entry.skills == [ ] then
      "--skill '*'"
    else
      concatMapStringsSep " " (skill: "--skill ${skill}") entry.skills;

  ghSkillFlags =
    entry:
    if entry.skills == [ ] then "--all" else concatMapStringsSep " " (skill: "${skill}") entry.skills;

  npmSkillInstall = pkgs: entry: ''
    print "adding skills from ${entry.repo}"
    (${getExe pkgs.skills} add ${entry.repo}
      ${npmSkillFlags entry}
      --yes
      --agent universal
      --global)
  '';

  ghSkillInstall = pkgs: entry: ''
    print "adding skills from ${entry.repo}"
    (${getExe pkgs.gh} skill install ${entry.repo}
      ${ghSkillFlags entry}
      --agent universal
      --scope user
      --force)
  '';
in
{
  inherit ghSkillInstall npmSkillInstall;
  toOmpModel = mapAttrs' (name: value: nameValuePair (modelAttrRenames.${name} or name) value);
}
