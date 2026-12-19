{ inputs, ... }:
{
  # `omp` with env vars.
  perSystem =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.meta) getExe;
      inherit (lib.strings) escapeShellArg;

      system = pkgs.stdenv.hostPlatform.system;
      upstream = inputs.omp.packages.${system}.omp;
      bun2nix = inputs.omp.inputs.bun2nix.packages.${system}.bun2nix;

      # HACK: Upstream's committed `nix/bun.nix` is stale against its own `bun.lock`.
      rootPackageJson = lib.importJSON "${inputs.omp.outPath}/package.json";
      patchedDependencies = lib.mapAttrs (_: patch: "${inputs.omp.outPath}/${patch}") (
        rootPackageJson.patchedDependencies or { }
      );
      bunDeps = bun2nix.fetchBunDeps {
        bunNix = ./_bun.nix;
        overrides = bun2nix.patchedDependenciesToOverrides { inherit patchedDependencies; };
      };

      omp = upstream.overrideAttrs (_: {
        inherit bunDeps;
      });
    in
    {
      # JSON Schema for `config.yml`, generated from the pinned omp via `omp config list --json`.
      #
      # This is slop.
      packages.omp-config-schema =
        let
          generator =
            pkgs.writeText "omp-config-schema.py" # python
              ''
                import json
                import re
                import sys

                # Human listing lines look like "  theme.dark = dark (string)" and
                # "  symbolPreset = unicode (unicode|nerd|ascii)". Values are
                # single-line, and every line ends with the type or enum group.
                LINE = re.compile(r"^  ([A-Za-z0-9_.-]+) = (.*) \(([^()]*)\)$")

                BOOLEAN_MEMBERS = {"true": True, "false": False}
                NULL_MEMBERS = {"null": None}


                def decode_member(text):
                  if text in BOOLEAN_MEMBERS:
                    return BOOLEAN_MEMBERS[text]
                  if text in NULL_MEMBERS:
                    return NULL_MEMBERS[text]
                  if re.fullmatch(r"-?\d+", text):
                    return int(text)
                  if re.fullmatch(r"-?\d+\.\d+", text):
                    return float(text)
                  return text


                def enum_kinds(members):
                  kinds = set()
                  for member in members:
                    if isinstance(member, bool):
                      kinds.add("boolean")
                    elif isinstance(member, (int, float)):
                      kinds.add("number")
                    else:
                      kinds.add("string")
                  return kinds


                def leaf_schema(key, entry, enum_members):
                  schema = {}
                  kind = entry["type"]
                  if kind == "enum":
                    members = [decode_member(member) for member in enum_members[key].split("|")]
                    kinds = enum_kinds(members)
                    if len(kinds) == 1:
                      schema["type"] = kinds.pop()
                    else:
                      schema["type"] = sorted(kinds)
                    schema["enum"] = members
                  elif kind == "record":
                    # Arbitrary keys, e.g. modelRoles or retry.fallbackChains.
                    schema["type"] = "object"
                  elif kind in ("array", "boolean", "number", "string"):
                    schema["type"] = kind
                  else:
                    raise SystemExit(f"unknown setting type {kind!r} for {key}")
                  description = entry.get("description", "").strip()
                  if description:
                    schema["description"] = description
                  return schema


                def build_schema(settings, enum_members, version):
                  root = {
                    "$schema": "https://json-schema.org/draft/2020-12/schema",
                    "title": "OMP settings (config.yml)",
                    "description": (
                      f"Generated from `omp config list` for {version}. "
                      "Rebuild the omp-config-schema package instead of editing this file."
                    ),
                    "type": "object",
                    "properties": {},
                  }
                  properties = root["properties"]
                  for key in sorted(settings):
                    parts = key.split(".")
                    parent = properties
                    for part in parts[:-1]:
                      node = parent.setdefault(part, {"type": "object", "properties": {}})
                      if "properties" not in node:
                        raise SystemExit(f"setting path {key!r} collides with a leaf setting")
                      parent = node["properties"]
                    parent[parts[-1]] = leaf_schema(key, settings[key], enum_members)
                  return root


                settings_path, listing_path, output_path, version = sys.argv[1:]

                with open(settings_path, encoding="utf-8") as handle:
                  settings = json.load(handle)
                if not settings:
                  raise SystemExit("omp config list --json returned no settings")

                enum_members = {}
                with open(listing_path, encoding="utf-8") as handle:
                  for line in handle:
                    match = LINE.match(line.rstrip("\n"))
                    if match:
                      enum_members[match.group(1)] = match.group(3)

                missing = sorted(set(settings) - set(enum_members))
                if missing or set(enum_members) - set(settings):
                  raise SystemExit(
                    "the JSON and human listings disagree; the omp config list format changed "
                    f"(json-only: {missing[:5]}, human-only: {sorted(set(enum_members) - set(settings))[:5]})"
                  )

                schema = build_schema(settings, enum_members, version)
                with open(output_path, "w", encoding="utf-8") as handle:
                  json.dump(schema, handle, indent=2)
                  handle.write("\n")
              '';
        in
        pkgs.runCommand "schema.json"
          {
            nativeBuildInputs = singleton pkgs.python3;
          }
          # bash
          ''
            set -euo pipefail
            work=$(mktemp --directory)
            export HOME="$work/home" USER=omp LOGNAME=omp
            export XDG_CACHE_HOME="$work/cache" XDG_CONFIG_HOME="$work/config"
            export XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state"
            mkdir --parents "$HOME"

            ${getExe omp} config list --json > "$work/settings.json"
            ${getExe omp} config list > "$work/settings.txt"
            version=$(${getExe omp} --version)

            ${getExe pkgs.python3} ${generator} \
              "$work/settings.json" "$work/settings.txt" "$out" "$version"
          '';

      packages.omp-wrapped = pkgs.symlinkJoin {
        name = "omp";
        paths = singleton omp;
        nativeBuildInputs = singleton pkgs.makeWrapper;

        postBuild = # bash
          ''
            wrapProgram $out/bin/omp \
              --set CARGO_BUILD_JOBS 2 \
              --suffix NIX_CONFIG $'\n' ${escapeShellArg "max-jobs = 2\ncores = 1"}
          '';

        meta.mainProgram = "omp";
      };
    };
}
