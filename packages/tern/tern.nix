{ inputs, ... }:
{
  perSystem =
    { pkgs, lib, ... }:
    let
      inherit (pkgs) mesa;
      inherit (lib.attrsets) optionalAttrs;
      inherit (lib.lists) singleton;

      inherit (lib.meta) getExe;

      # The `tern` fork's `outputHashes` no longer matches its Cargo.lock: it
      # keys `omp-voice-19.8.3`, and it omits the `etude` git dependency. Both
      # make `importCargoLock` throw at evaluation. Rebuild the vendor
      # directory with the hashes of the revisions the lock names.
      tern =
        inputs.tern.packages.${pkgs.stdenv.hostPlatform.system}.tern.overrideAttrs (
          _: {
            cargoDeps = pkgs.rustPlatform.importCargoLock {
              lockFile = "${inputs.tern.outPath}/Cargo.lock";
              outputHashes = {
                "etude-0.1.0" = "sha256-K669iQyQsvtsUBPRnwSOKy7oIhlGmrsjay2o++712So=";
                "omp-voice-19.8.15" = "sha256-7MeqUu1PbwJfJUlpciu4tEqqR6taqaR7cjH3KZslsIc=";
              };
            };
          }
        );
    in
    {
      packages = {
        inherit tern;
      }
      // optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        # JSON Schema for `settings.json`, generated from the pinned tern via
        # `cx.settings:list()` and `cx.settings:describe()` in a headless shot run.
        tern-config-schema =
          let
            settingsMeta = pkgs.writeText "tern-settings-meta.luau" ''
              local output_path = assert(tern.getenv("TERN_SCHEMA_OUT"), "TERN_SCHEMA_OUT is not set")
              local values = cx.settings:list()

              local keys = {}
              for key in pairs(values) do
              	keys[#keys + 1] = key
              end
              table.sort(keys)

              local function restore(key, value)
              	pcall(function()
              		cx.settings:set(key, value)
              	end)
              end

              local function try_set(key, value)
              	return pcall(function()
              		cx.settings:set(key, value)
              	end)
              end

              local payload_candidates = {
              	{ kind = "string", value = "/tmp/tern-schema-probe" },
              	{ kind = "integer", value = 60 },
              	{ kind = "number", value = 1.5 },
              	{ kind = "boolean", value = true },
              	{ kind = "array", value = { "x" } },
              	{ kind = "object", value = { x = "y" } },
              }

              local out = { count = #keys, settings = {} }

              for _, key in ipairs(keys) do
              	local description = cx.settings:describe(key)
              	out.settings[key] = description
              	if description.type == "enum" then
              		local original = cx.settings:get(key)
              		local kinds = {}
              		for _, variant in ipairs(description.enum) do
              			if try_set(key, variant) then
              				kinds[variant] = "unit"
              			else
              				local kind = "unknown"
              				for _, candidate in ipairs(payload_candidates) do
              					local payload = {}
              					payload[variant] = candidate.value
              					if try_set(key, payload) then
              						kind = candidate.kind
              						break
              					end
              				end
              				kinds[variant] = kind
              			end
              			restore(key, original)
              		end
              		description.variantKinds = kinds
              	end
              end

              tern.fs.write(output_path, tern.json.encode(out, true))
              return { count = out.count }
            '';

            generateSchema = pkgs.writeText "generate-schema.py" ''
              import json
              import re
              import sys

              PAYLOAD_TYPES = {
                  "string": "string",
                  "integer": "integer",
                  "number": "number",
                  "boolean": "boolean",
                  "array": "array",
                  "object": "object",
              }

              # Settings whose serde deserializers read a custom JSON shape, so
              # `cx.settings:describe` reports `type = "any"`.
              ANY_SCHEMAS = {
                  "adjust_cell_height": {"type": ["integer", "string"]},
                  "adjust_cell_width": {"type": ["integer", "string"]},
                  "key_row": {"type": "array", "items": {"type": "string"}},
                  "widget_look": {"type": "string"},
                  "widgets": {
                      "type": "array",
                      "items": {
                          "type": "object",
                          "properties": {
                              "id": {"type": "string"},
                              "style": {"type": ["string", "null"]},
                          },
                          "required": ["id"],
                      },
                  },
              }

              SCALAR_TYPES = {
                  "boolean": "boolean",
                  "string": "string",
                  "integer": "integer",
                  "number": "number",
              }

              LINK = re.compile(r"\[`([^`]+)`\]")


              def clean_doc(doc):
                  return LINK.sub(r"`\1`", doc.strip())


              def json_type_of(value):
                  if isinstance(value, bool):
                      return "boolean"
                  if isinstance(value, int):
                      return "integer"
                  if isinstance(value, float):
                      return "number"
                  if isinstance(value, str):
                      return "string"
                  if isinstance(value, list):
                      return "array"
                  if isinstance(value, dict):
                      return "object"
                  return None


              def payload_schema(kind):
                  if kind in PAYLOAD_TYPES:
                      return {"type": PAYLOAD_TYPES[kind]}
                  return {}


              def enum_schema(key, entry):
                  variants = entry.get("enum")
                  if not isinstance(variants, list) or not variants:
                      raise SystemExit(f"enum setting {key!r} has no variants")
                  kinds = entry.get("variantKinds")
                  if not isinstance(kinds, dict):
                      raise SystemExit(f"enum setting {key!r} has no variant probes")
                  for variant in variants:
                      if not isinstance(variant, str):
                          raise SystemExit(f"enum setting {key!r} has non-string variant {variant!r}")
                      if variant not in kinds:
                          raise SystemExit(f"enum setting {key!r} is missing a probe for variant {variant!r}")
                      if kinds[variant] == "unknown":
                          raise SystemExit(
                              f"enum setting {key!r} variant {variant!r} has an unknown payload type"
                          )

                  nullable = bool(entry.get("nullable"))
                  units = [variant for variant in variants if kinds[variant] == "unit"]
                  payload_variants = [
                      (variant, kinds[variant])
                      for variant in variants
                      if kinds[variant] in PAYLOAD_TYPES
                  ]
                  custom = entry.get("custom")

                  branches = []
                  if nullable:
                      branches.append({"type": "null"})
                  if units:
                      branches.append({"type": "string", "enum": units})
                  if isinstance(custom, str) and custom.startswith("custom:"):
                      branches.append({"type": "string", "pattern": "^custom:"})
                  for variant, kind in payload_variants:
                      branches.append(
                          {
                              "type": "object",
                              "properties": {variant: payload_schema(kind)},
                              "required": [variant],
                              "additionalProperties": False,
                          }
                      )

                  if len(branches) == 1:
                      return branches[0]
                  return {"anyOf": branches}


              def leaf_schema(key, entry):
                  schema = {}
                  doc = entry.get("doc")
                  if isinstance(doc, str) and doc.strip():
                      schema["description"] = clean_doc(doc)
                  if "default" in entry:
                      schema["default"] = entry["default"]

                  kind = entry.get("type")
                  if kind == "enum":
                      schema.update(enum_schema(key, entry))
                      return schema

                  if kind == "any":
                      special = ANY_SCHEMAS.get(key)
                      if special is None:
                          raise SystemExit(f"unknown any-typed setting {key!r}; add an explicit schema mapping")
                      schema.update(special)
                      return schema

                  if kind == "table":
                      if "elements" in entry:
                          elements = entry["elements"]
                          if not isinstance(elements, list) or not all(isinstance(e, str) for e in elements):
                              raise SystemExit(f"table setting {key!r} has invalid elements")
                          item = {"type": "string", "enum": elements}
                          object_schema = {
                              "type": "object",
                              "properties": {
                                  "left": {"type": "array", "items": item},
                                  "right": {"type": "array", "items": item},
                              },
                          }
                          if entry.get("nullable"):
                              object_schema["type"] = ["object", "null"]
                          schema.update(object_schema)
                          return schema
                      schema["type"] = "object"
                      return schema

                  if kind == "array":
                      schema["type"] = "array"
                      return schema

                  scalar = SCALAR_TYPES.get(kind)
                  if scalar is None:
                      raise SystemExit(f"unknown setting type {kind!r} for {key}")

                  schema["type"] = [scalar, "null"] if entry.get("nullable") else scalar
                  if scalar in ("integer", "number"):
                      bounds = entry.get("range")
                      if isinstance(bounds, dict):
                          for edge, field in (("min", "minimum"), ("max", "maximum")):
                              if edge in bounds:
                                  schema[field] = bounds[edge]
                  return schema


              def build_schema(settings, version):
                  keys = set(settings)
                  if not keys:
                      raise SystemExit("tern settings listing is empty")
                  for key in keys:
                      parts = key.split(".")
                      for index in range(1, len(parts)):
                          parent = ".".join(parts[:index])
                          if parent in keys:
                              raise SystemExit(f"setting path {key!r} has a leaf ancestor {parent!r}")

                  root = {
                      "$schema": "https://json-schema.org/draft/2020-12/schema",
                      "title": "Tern settings (settings.json)",
                      "description": (
                          f"Generated from `cx.settings` for {version}. "
                          "Rebuild the tern-config-schema package instead of editing this file."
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
                      parent[parts[-1]] = leaf_schema(key, settings[key])
                  return root


              meta_path, output_path, version = sys.argv[1:4]
              with open(meta_path, encoding="utf-8") as handle:
                  meta = json.load(handle)

              settings = meta.get("settings")
              if not isinstance(settings, dict):
                  raise SystemExit("tern settings metadata is malformed")
              if meta.get("count") != len(settings):
                  raise SystemExit("tern settings metadata count does not match the settings map")
              for key, entry in settings.items():
                  if not isinstance(entry, dict):
                      raise SystemExit(f"setting {key!r} metadata is malformed")
                  if not entry.get("doc"):
                      raise SystemExit(f"setting {key!r} has no documentation")
                  if "default" not in entry:
                      raise SystemExit(f"setting {key!r} has no default")
                  if not entry.get("side"):
                      raise SystemExit(f"setting {key!r} has no side")
                  if entry.get("default") is not None and json_type_of(entry["default"]) is None:
                      raise SystemExit(f"setting {key!r} has an unsupported default")

              schema = build_schema(settings, version)
              with open(output_path, "w", encoding="utf-8") as handle:
                  json.dump(schema, handle, indent=2, ensure_ascii=False)
                  handle.write("\n")
            '';
          in
          pkgs.runCommand "settings.schema.json"
            {
              nativeBuildInputs = singleton pkgs.python3;
            }
            # bash
            ''
              set -euo pipefail
              work=$(mktemp --directory)
              export HOME="$work/home" USER=tern LOGNAME=tern
              export TERN_CONFIG_DIR="$work/config"
              export TERN_DAEMON_SOCKET="$work/daemon.sock"
              export XDG_CACHE_HOME="$work/cache" XDG_CONFIG_HOME="$work/xdg-config"
              export XDG_DATA_HOME="$work/data" XDG_STATE_HOME="$work/state"
              export XDG_RUNTIME_DIR="$work/run"
              export TERN_SCHEMA_OUT="$work/settings-meta.json"
              export TERN_SCHEMA_CODE=${settingsMeta}
              export STENCIL_GPU=cpu
              export STENCIL_GPU_API=vulkan
              export VK_DRIVER_FILES=$(echo ${mesa}/share/vulkan/icd.d/lvp_icd.*.json)
              export VK_ICD_FILENAMES="$VK_DRIVER_FILES"
              mkdir --parents "$HOME" "$TERN_CONFIG_DIR" "$XDG_RUNTIME_DIR"

              cat > "$TERN_CONFIG_DIR/settings.json" <<'JSON'
              {"auto_update":false,"background_profiling":false,"plugins":false,"update_tools":false}
              JSON

              scenario=${pkgs.writeText "tern-settings-meta.txt" ''
                ready
                carly lua "local load = loadstring(assert(tern.fs.read(assert(tern.getenv('TERN_SCHEMA_CODE'))))); assert(load()); return { done = true }"
                carly ok
              ''}

              version=$(${getExe tern} --version)
              ${getExe tern} shot "$scenario" --out "$work/shots" --theme dark
              ${getExe pkgs.python3} ${generateSchema} \
                "$work/settings-meta.json" "$out" "$version"
            '';
      };
    };
}
