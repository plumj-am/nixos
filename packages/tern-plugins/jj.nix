{
  perSystem =
    {
      pkgs,
      ...
    }:
    let
      inherit (pkgs.lib) toJSON;

      inherit (import ./_lib.nix) hostlib ideLayout;

      # Inlined into the window half: a hook's budget is too small for a file
      # read. New checkouts land in <workspace_root>/<repo>/<workspace-slug>.
      settings = {
        workspace_root = "~/projects/tern-worktrees";
        create_bookmark = false;
        post_create = "try {direnv allow}";

        # A setting, not a post_create_action: a plugin cannot dispatch another plugin's action.
        ide_layout = true;

        status_remote = "origin";

        # Override the ssh target per host when the host name is not enough:
        # { sloe = "jam@sloe"; other = { target = "jam@host"; port = 2222; }; }
        ssh_targets = { };
      };

      settingsLuau = ''
        local SETTINGS = {
          workspace_root = ${toJSON settings.workspace_root},
          create_bookmark = ${if settings.create_bookmark then "true" else "false"},
          post_create = ${toJSON settings.post_create},
          ide_layout = ${if settings.ide_layout then "true" else "false"},
          status_remote = ${toJSON settings.status_remote},
          ssh_targets = ${toJSON settings.ssh_targets},
        }
      '';
    in
    {
      # tern-jj: Jujutsu workspace integration. create: fetch, workspace on @, tab.
      # open: list, focus or add tab. remove: snapshot, forget, delete checkout. status: bookmarks/change id, !, *N, +N/-N
      packages.tern-jj-plugin =
        let
          manifest = pkgs.writers.writeTOML "tern-jj-plugin.toml" {
            schema = 1;
            id = "jj";
            name = "tern-jj";
            version = "0.1.0";
            description = "Create, open, remove and inspect Jujutsu workspaces from Tern.";
            icon = "branch";

            # No dialog block: the window half asks with cx:pick and
            # cx:prompt, which Tern draws over the focused pane.

            window = "init.luau";
          };
          window =
            pkgs.writers.writeText "tern-jj-window.luau" # luau
              ''
                  -- !nonstrict
                  ${settingsLuau}

                  ${hostlib}

                  ${ideLayout}

                  local STATUS_TEMPLATE = table.concat({
                    'if(conflict, "1", "") ++ "\\x1f" ++ ',
                    'if(empty, "1", "") ++ "\\x1f" ++ ',
                    'change_id.shortest(12) ++ "\\x1f" ++ ',
                    'self.diff().files().len() ++ "\\x1f" ++ ',
                    'local_bookmarks.map(|b| b.name()).join(" ") ++ "\\n"',
                  })

                  -- Kept literal: each host expands ~ against its own home.
                  local workspaceRoot = SETTINGS.workspace_root
                  local createBookmark = SETTINGS.create_bookmark
                  local postCreate = SETTINGS.post_create
                  local ideLayoutEnabled = SETTINGS.ide_layout
                  local statusRemote = SETTINGS.status_remote
                  local sshTargets = SETTINGS.ssh_targets

                  local function trim(text)
                    return (string.gsub(text or "", "%s+$", ""))
                  end

                  local function lines(text)
                    local out = {}
                    for line in string.gmatch(text or "", "([^\n]*)\n?") do
                      if line ~= "" then
                        table.insert(out, line)
                      end
                    end
                    return out
                  end

                  -- Reports are queued: raised in a jj callback. That callback's
                  -- cx is fresh and live, so it pumps the chain itself (see `jj`).
                  local pump

                  local reports = {}

                  local function show(cx, level, text, sub)
                    cx:toast(level, text, sub)
                  end

                  local function warn(cx, level, text, sub)
                    tern.log.warn(text, sub)
                    table.insert(reports, { level = level, text = text, sub = sub })
                  end

                  -- One place for process-failure detail, so a killed
                  -- process says so instead of failing with no reason.
                  local function detail_of(result)
                    local detail = trim(result.stderr)
                    if detail == "" then
                      detail = trim(result.stdout)
                    end
                    if result.timed_out then
                      detail = detail == "" and "timed out and was killed" or (detail .. " (timed out; killed)")
                    end
                    return detail
                  end

                  local function failed(cx, action, result)
                    local detail = detail_of(result)
                    warn(cx, "error", action .. " failed", detail ~= "" and detail or nil)
                  end

                  local inflight = 0

                  local function run_jj(host, args, opts, on_done)
                    if type(opts) == "function" then
                      on_done, opts = opts, nil
                    end
                    if on_done ~= nil then
                      inflight = inflight + 1
                    end
                    -- A hung jj (a held repo lock, a busy remote) would
                    -- otherwise never call back: the chain stalls until
                    -- the plugin reloads. The timeout ends it.
                    local options = opts or {}
                    if options.timeout_ms == nil then
                      options.timeout_ms = 120000
                    end
                    options.ssh_targets = sshTargets
                    hostlib_run(host, args, options, function(result, cb_cx)
                      if on_done ~= nil then
                        table.insert(reports, { jj_next = on_done, result = result })
                        -- The next step runs the moment the process exits: no settle
                        -- poll, no waiting for a focus or title event to re-arm pump.
                        if cb_cx ~= nil then
                          pump(cb_cx)
                        else
                          -- The cx is optional; a nil one still owes
                          -- the chain a step, on a fresh one.
                          tern.sleep(0):next(function(_, _, fresh)
                            if fresh ~= nil then
                              pump(fresh)
                            end
                          end)
                        end
                      end
                    end)
                  end

                local function main_root_of(host, root, cb)
                  if hostlib_is_local(host) then
                    local pointer = root .. "/.jj/repo"
                    if not tern.fs.exists(pointer) then
                      return cb(nil)
                    end

                    local ok, text = pcall(tern.fs.read, pointer)
                    if ok and text ~= nil then
                      -- Relative to `<root>/.jj`, not `<root>`
                      local store = trim(text)
                      local joined = string.sub(store, 1, 1) == "/" and store or (root .. "/.jj/" .. store)

                      -- Normalised here; tern.fs has no path resolution
                      local segments = {}
                      for part in string.gmatch(joined, "[^/]+") do
                        if part == ".." then
                          table.remove(segments)
                        elseif part ~= "." then
                          table.insert(segments, part)
                        end
                      end

                      local resolved = "/" .. table.concat(segments, "/")

                      local main = string.match(resolved, "^(.*)/%.jj/repo$")
                      if main == nil or main == "" then
                        return cb(nil)
                      end
                      return cb(main)
                    end

                    return cb(root)
                  end

                  local script = table.concat({
                    "root=" .. hostlib_quote(root),
                    "if [ ! -e \"$root/.jj/repo\" ]; then exit 1; fi",
                    "if [ -d \"$root/.jj/repo\" ]; then printf '%s' \"$root\"; exit 0; fi",
                    "store=$(cat -- \"$root/.jj/repo\") || exit 1",
                    "case \"$store\" in",
                    "  /*) joined=$store ;;",
                    "  *) joined=$root/.jj/$store ;;",
                    "esac",
                    "realpath -m -- \"$joined\"",
                  }, "\n") .. "\n"
                  hostlib_sh(host, script, { timeout_ms = 15000, ssh_targets = sshTargets }, function(result)
                    if result.status ~= 0 then
                      return cb(nil)
                    end
                    local resolved = hostlib_trim(result.stdout)
                    if resolved == root then
                      return cb(root)
                    end
                    local main = string.match(resolved, "^(.*)/%.jj/repo$")
                    if main == nil or main == "" then
                      return cb(nil)
                    end
                    cb(main)
                  end)
                end

                  local function repo_name(main_root)
                    local name = string.match(main_root, "([^/]+)$")
                    if name == nil or name == "" then
                      return "repository"
                    end
                    return name
                  end

                  -- A workspace name is jj's: [A-Za-z0-9._/-]
                  local function valid_name(name)
                    if type(name) ~= "string" or name == "" then
                      return false
                    end
                    return string.match(name, "^[%w._/%-]+$") ~= nil
                  end

                  local function slug(name)
                    local out = string.gsub(string.lower(name), "[^%w]+", "-")
                    out = string.gsub(out, "^%-+", "")
                    out = string.gsub(out, "%-+$", "")
                    if out == "" then
                      return "workspace"
                    end
                    return out
                  end

                  local tabs = {}

                  local function focus_tab(cx, tab)
                    for _, info in ipairs(cx.session:tabs()) do
                      if info.id == tab then
                        cx.layout:focus(info.pane)
                        return true
                      end
                    end
                    return false
                  end

                  -- A workspace owns its tab: closing every pane of
                  -- that tab takes the tab with it.
                  -- Closing is bounded to one hook pass: the 50 ms hook
                  -- budget covers a handful of pane reads, and every
                  -- cx.session call marshals IPC. One pass closes what
                  -- went; the next event (a pane_closed fires as each
                  -- pane goes) finishes the rest.
                  local function close_tab(cx, tab)
                    local leaves = {}
                    for _, info in ipairs(cx.session:panes()) do
                      if info.tab == tab then
                        table.insert(leaves, info.pane)
                      end
                    end
                    for _, pane in ipairs(leaves) do
                      local ok, err = pcall(cx.layout.close, cx.layout, pane)
                      if not ok then
                        tern.log.info("tern-jj: pane already closed", pane, err)
                      end
                    end
                    return #leaves > 0
                  end

                  -- Which tab holds the removed workspace: the pane's tab, else the one in
                  -- that directory on that host.
                  local function tab_for_workspace(cx, host, root, pane)
                    if pane ~= nil then
                      local from_pane = cx.session:tab_of(pane)
                      if from_pane ~= nil then
                        return from_pane
                      end
                    end
                    for _, info in ipairs(cx.session:tabs()) do
                      if info.cwd == root then
                        local tab_host = hostlib_host_of_pane(cx, info.pane)
                        if hostlib_name(tab_host) == hostlib_name(host) then
                          return info.id
                        end
                      end
                    end
                    return nil
                  end

                  -- A tab is named repo/workspace, or host/repo/workspace when remote.
                  local function tab_name(host, main_root, name)
                    if main_root == nil then
                      return name
                    end
                    local repo = repo_name(main_root)
                    if hostlib_is_local(host) then
                      return repo .. "/" .. name
                    end
                    return hostlib_name(host) .. "/" .. repo .. "/" .. name
                  end

                  local function open_in(cx, root, name, created, main_root, host)
                    table.insert(reports, {
                      open = {
                        root = root,
                        name = name,
                        created = created,
                        main_root = main_root,
                        host = host,
                      },
                    })
                  end

                  local function rollback(cx, host, main_root, name, root)
                    local function drop()
                      hostlib_exists(host, root, function(found)
                        if not found then
                          warn(cx, "error", "could not open a tab, so " .. name .. " was rolled back")
                          return
                        end
                        hostlib_rm_rf(host, root, function()
                          warn(cx, "error", "could not open a tab, so " .. name .. " was rolled back")
                        end)
                      end)
                    end

                    local function forget()
                      run_jj(host, {
                        "jj",
                        "--no-pager",
                        "--ignore-working-copy",
                        "-R",
                        main_root,
                        "workspace",
                        "forget",
                        name,
                      }, function(result)
                        if result.status ~= 0 then
                          failed(cx, "forgetting " .. name, result)
                          return
                        end
                        drop()
                      end)
                    end

                    if not createBookmark then
                      forget()
                      return
                    end

                    run_jj(host, {
                      "jj",
                      "--no-pager",
                      "--ignore-working-copy",
                      "-R",
                      main_root,
                      "bookmark",
                      "forget",
                      name,
                    }, function()
                      forget()
                    end)
                  end

                  -- cx:pick and cx:prompt draw over the focused pane
                  -- themselves; a :next callback gets a fresh cx as
                  -- its third argument, and nil as its result when
                  -- the user dismissed the picker or field.
                  local function ask_prompt(cx, req, cb)
                    cx:prompt({ placeholder = req.placeholder }):next(
                      function(text, _err, live)
                        if live == nil then
                          return
                        end
                        if text == nil then
                          cb(live, "cancel", nil)
                          pump(live)
                          return
                        end
                        cb(live, "ok", text)
                        pump(live)
                      end
                    )
                  end

                  local function ask_pick(cx, req, cb)
                    local items = {}
                    for _, item in ipairs(req.items or {}) do
                      table.insert(items, {
                        label = item.name,
                        detail = item.change .. "  "
                          .. (item.root == "" and "no checkout" or item.root),
                        current = item.root ~= "" and item.root == req.current or nil,
                        icon = "branch",
                        -- Ride along so the :next callback reads
                        -- them directly, no second lookup.
                        name = item.name,
                        change = item.change,
                        root = item.root,
                      })
                    end

                    -- The caller bumped inflight for the dialog itself, so
                    -- its promise resolving always owes one decrement: a
                    -- dismissed pick and a bad root both end the pick, and
                    -- a missed decrement left the pump settling forever.
                    cx:pick({ items = items }):next(
                      function(choice, _err, live)
                        if live == nil then
                          inflight = inflight - 1
                          return
                        end
                        inflight = inflight - 1
                        if choice == nil then
                          pump(live)
                          return
                        end
                        cb(live, "ok", choice)
                        pump(live)
                      end
                    )
                  end

                  local function list_workspaces(host, main_root, cb)
                    run_jj(host, {
                      "jj",
                      "--no-pager",
                      "--ignore-working-copy",
                      "-R",
                      main_root,
                      "workspace",
                      "list",
                      "-T",
                      'name ++ "\\t" ++ target.change_id().shortest(12) ++ "\\t" ++ target.description().first_line() ++ "\\n"',
                    }, function(result)
                      if result.status ~= 0 then
                        cb(false, nil)
                        return
                      end

                      local items = {}
                      for _, line in ipairs(lines(result.stdout)) do
                        local name, change = string.match(line, "([^\t]*)\t([^\t]*)")
                        if name ~= nil and name ~= "" then
                          table.insert(items, { name = name, change = change, root = "" })
                        end
                      end

                      local index = 0
                      local function step()
                        index = index + 1
                        local item = items[index]
                        if item == nil then
                          cb(true, items)
                          return
                        end
                        run_jj(host, {
                          "jj",
                          "--no-pager",
                          "--ignore-working-copy",
                          "-R",
                          main_root,
                          "workspace",
                          "root",
                          "--name",
                          item.name,
                        }, function(root_result)
                          local root = trim(root_result.stdout)
                          item.root = root_result.status == 0 and root or ""
                          step()
                        end)
                      end
                      step()
                    end)
                  end

                local function step_after_add(cx, host, main_root, name, checkout)
                  open_in(cx, checkout, name, true, main_root, host)
                end

                local function create(cx, cwd, pane, host)
                  ask_prompt(cx, { placeholder = "workspace name" }, function(cx, action, name)
                    if action ~= "ok" or name == nil or name == "" then
                      return
                    end
                    if not valid_name(name) then
                      warn(cx, "error", "workspace name must match [A-Za-z0-9._/-]", tostring(name))
                      return
                    end

                    run_jj(host, { "jj", "--no-pager", "--ignore-working-copy", "-R", cwd, "workspace", "root" }, function(root_result)
                      local root = trim(root_result.stdout)
                      if root_result.status ~= 0 or root == "" then
                        warn(cx, "error", "not a jj workspace", cwd)
                        return
                      end
                      main_root_of(host, root, function(main_root)
                        if main_root == nil then
                          warn(cx, "error", "could not find the main jj workspace", root)
                          return
                        end

                        list_workspaces(host, main_root, function(ok, items)
                          if not ok then
                            return
                          end
                          for _, item in ipairs(items) do
                            if item.name == name then
                              warn(cx, "error", "jj workspace already exists", name)
                              return
                            end
                          end

                          hostlib_expand(host, workspaceRoot, function(expanded)
                            local checkout = expanded .. "/" .. repo_name(main_root) .. "/" .. slug(name)
                            hostlib_exists(host, checkout, function(found)
                              if found then
                                warn(cx, "error", "checkout path already exists", checkout)
                                return
                              end

                              run_jj(host, {
                                "jj",
                                "--no-pager",
                                "--ignore-working-copy",
                                "-R",
                                main_root,
                                "git",
                                "fetch",
                              }, { timeout_ms = 300000 }, function(fetch_result)
                                if fetch_result.status ~= 0 then
                                  warn(cx, "info", "fetch failed, using the local change", trim(fetch_result.stderr))
                                end

                                hostlib_mkdir_p(host, checkout, function(made)
                                  if not made then
                                    warn(cx, "error", "could not create " .. checkout)
                                    return
                                  end

                                  run_jj(host, {
                                    "jj",
                                    "--no-pager",
                                    -- No --ignore-working-copy: this one updates a working copy
                                    "-R",
                                    main_root,
                                    "workspace",
                                    "add",
                                    "--name",
                                    name,
                                    "--revision",
                                    -- heads(trunk() | root()) not @, so a repository with no trunk starts at its root.
                                    "heads(trunk() | root())",
                                    checkout,
                                  }, function(add_result)
                                    if add_result.status ~= 0 then
                                      failed(cx, "jj workspace add " .. name, add_result)
                                      return
                                    end

                                    if not createBookmark then
                                      step_after_add(cx, host, main_root, name, checkout)
                                      return
                                    end

                                    run_jj(host, {
                                      "jj",
                                      "--no-pager",
                                      "--ignore-working-copy",
                                      "-R",
                                      checkout,
                                      "bookmark",
                                      "create",
                                      name,
                                      "--revision",
                                      "@",
                                    }, function(bookmark_result)
                                      if bookmark_result.status ~= 0 then
                                        failed(cx, "jj bookmark create " .. name, bookmark_result)
                                      end
                                      step_after_add(cx, host, main_root, name, checkout)
                                    end)
                                  end)
                                end)
                              end)
                            end)
                          end)
                        end)
                      end)
                    end)
                  end)
                end

                local function open(cx, cwd, pane, host)
                  run_jj(host, {
                    "jj",
                    "--no-pager",
                    "--ignore-working-copy",
                    "-R",
                    cwd,
                    "workspace",
                    "root",
                  }, function(root_result)
                    local root = trim(root_result.stdout)
                    if root_result.status ~= 0 or root == "" then
                      warn(cx, "error", "not a jj workspace", cwd)
                      return
                    end
                    main_root_of(host, root, function(main_root)
                      if main_root == nil then
                        warn(cx, "error", "could not find the main jj workspace", root)
                        return
                      end

                      list_workspaces(host, main_root, function(ok, items)
                        if not ok then
                          warn(cx, "error", "jj workspace list failed", main_root)
                          return
                        end
                        if #items == 0 then
                          warn(cx, "info", "no jj workspaces", main_root)
                          return
                        end

                        table.insert(reports, {
                          pick = {
                            items = items,
                            main_root = main_root,
                            current = root,
                            host = host,
                          },
                        })
                      end)
                    end)
                  end)
                end

                  local function remove(cx, cwd, pane, host)
                    ask_prompt(cx, { placeholder = "remove this jj workspace?" }, function(cx, action)
                      if action ~= "ok" then
                        return
                      end

                      run_jj(host, {
                        "jj",
                        "--no-pager",
                        "--ignore-working-copy",
                        "-R",
                        cwd,
                        "workspace",
                        "root",
                      }, function(root_result)
                        local root = trim(root_result.stdout)
                        if root_result.status ~= 0 or root == "" then
                          warn(cx, "error", "not a jj workspace", cwd)
                          return
                        end
                        main_root_of(host, root, function(main_root)
                          if main_root == nil then
                            warn(cx, "error", "could not find the main jj workspace", root)
                            return
                          end
                          if main_root == root then
                            warn(cx, "error", "refusing to remove the main jj workspace", root)
                            return
                          end

                          run_jj(host, {
                            "jj",
                            "--no-pager",
                            "--ignore-working-copy",
                            "-R",
                            root,
                            "workspace",
                            "list",
                            "-T",
                            'if(target.current_working_copy(), name ++ "\\n", "")',
                          }, function(name_result)
                            local name = trim(name_result.stdout)
                            if name_result.status ~= 0 or name == "" then
                              warn(cx, "error", "could not identify the current jj workspace", root)
                              return
                            end

                            run_jj(host, {
                              "jj",
                              "--no-pager",
                              "--ignore-working-copy",
                              "-R",
                              root,
                              "status",
                            }, function(status_result)
                              if status_result.status ~= 0 then
                                failed(cx, "jj status", status_result)
                                return
                              end

                              run_jj(host, {
                                "jj",
                                "--no-pager",
                                "--ignore-working-copy",
                                "-R",
                                main_root,
                                "workspace",
                                "forget",
                                name,
                              }, function(forget_result)
                                if forget_result.status ~= 0 then
                                  failed(cx, "jj workspace forget " .. name, forget_result)
                                  return
                                end

                                -- Queued: a raw rm callback has no
                                -- report of its own, so it pumps itself.
                                tabs[hostlib_key(host, root)] = nil
                                inflight = inflight + 1
                                table.insert(reports, {
                                  close_tab = { host = host, root = root, pane = pane },
                                })

                                hostlib_exists(host, root, function(found)
                                  if not found then
                                    warn(cx, "success", "forgot " .. name)
                                    return
                                  end

                                  hostlib_rm_rf(host, root, function(removed)
                                    if not removed then
                                      warn(cx, "error", "forgot " .. name .. ", but could not delete its checkout", root)
                                    else
                                      warn(cx, "success", "removed " .. name, root)
                                    end
                                    -- Warned before pumping: the toast
                                    -- report must be queued when the
                                    -- pump flushes.
                                    tern.sleep(0):next(function(_, _, fresh)
                                      if fresh ~= nil then
                                        pump(fresh)
                                      end
                                    end)
                                  end)
                                end)
                              end)
                            end)
                          end)
                        end)
                      end)
                    end)
                  end

                  local cache = {}
                  local pane_hosts = {}

                  local function status_of(pane)
                    if pane.cwd == nil or pane.cwd == "" then
                      return nil
                    end
                    local host = pane_hosts[pane.pane]
                    local entry = cache[hostlib_key(host, pane.cwd)]
                    if type(entry) ~= "table" or entry.segments == nil then
                      return nil
                    end
                    return entry.segments
                  end

                  tern.chrome.status(status_of)

                  local function parse_status(cwd, text)
                    local conflict, empty, change, files, bookmarks = string.match(
                      text or "",
                      "^([^\x1f]*)\x1f([^\x1f]*)\x1f([^\x1f]*)\x1f([^\x1f]*)\x1f?(.*)$"
                    )
                    if change == nil or change == "" then
                      return nil
                    end

                    local parts = {}
                    if conflict == "1" then
                      table.insert(parts, { text = "!", tone = "error", icon = "alert" })
                    end
                    if empty ~= "1" then
                      table.insert(parts, { text = "*" .. files, tone = "muted", icon = "file" })
                    end
                    -- The segments the status bar shows, built once
                    -- here: the status hook fires per pane per
                    -- redraw, and allocating a fresh table every
                    -- call tripped its 4 ms budget. with_distance
                    -- rebuilds it when it prepends a distance part.
                    local segments = { { text = (bookmarks ~= nil and bookmarks ~= "") and bookmarks or ("@" .. change), icon = "branch" } }
                    for _, part in ipairs(parts) do
                      table.insert(segments, part)
                    end
                    return { change = (bookmarks ~= nil and bookmarks ~= "") and bookmarks or ("@" .. change), parts = parts, segments = segments, cwd = cwd }
                  end

                  local function read_status(host, cwd, cb)
                    run_jj(host, {
                      "jj",
                      "--no-pager",
                      "--ignore-working-copy",
                      "-R",
                      cwd,
                      "log",
                      "--no-graph",
                      "--revisions",
                      "@",
                      "--template",
                      STATUS_TEMPLATE,
                    }, function(result)
                      if result.status ~= 0 then
                        cb(nil)
                        return
                      end
                      cb(parse_status(cwd, trim(result.stdout)))
                    end)
                  end

                  local function revset_count(host, cwd, revset, cb)
                    run_jj(host, {
                      "jj",
                      "--no-pager",
                      "--ignore-working-copy",
                      "-R",
                      cwd,
                      "log",
                      "--count",
                      "--revisions",
                      revset,
                    }, function(result)
                      cb(tonumber(trim(result.stdout)))
                    end)
                  end

                  local function with_distance(host, entry, names, index, done)
                    if index > #names then
                      done()
                      return
                    end
                    local name = names[index]
                    if name == nil or not string.match(name, "^[%w._/%-]+$") then
                      with_distance(host, entry, names, index + 1, done)
                      return
                    end

                    revset_count(host, entry.cwd, name .. "@" .. statusRemote .. ".." .. name, function(ahead)
                      revset_count(host, entry.cwd, name .. ".." .. name .. "@" .. statusRemote, function(behind)
                        local distance = ""
                        if (ahead or 0) > 0 then
                          distance = distance .. "+" .. ahead
                        end
                        if (behind or 0) > 0 then
                          distance = distance .. "-" .. behind
                        end
                        if distance ~= "" then
                          table.insert(entry.parts, 1, { text = distance, tone = "muted", icon = "arrow-right" })
                          -- A distance part joined the front:
                          -- rebuild the cached segments so the
                          -- status hook shows it.
                          entry.segments = { { text = entry.change, icon = "branch" } }
                          for _, part in ipairs(entry.parts) do
                            table.insert(entry.segments, part)
                          end
                        end
                        with_distance(host, entry, names, index + 1, done)
                      end)
                    end)
                  end

                  local function refresh_status(cx)
                    local pending = {}
                    local pane_host_map = hostlib_pane_hosts(cx)
                    for _, pane in ipairs(cx.session:panes()) do
                      if pane.pane ~= nil then
                        pane_hosts[pane.pane] = nil
                      end
                      if pane.cwd ~= nil and pane.cwd ~= "" and pane.pane ~= nil then
                        local host = pane_host_map[pane.pane]
                        if host == nil then
                          host = hostlib_host_of_pane(cx, pane.pane)
                        end
                        if host ~= nil then
                          pane_hosts[pane.pane] = host
                          local key = hostlib_key(host, pane.cwd)
                          if cache[key] == nil then
                            table.insert(pending, { host = host, cwd = pane.cwd, key = key })
                          end
                        end
                      end
                    end
                    if #pending == 0 then
                      return
                    end

                    local index = 0
                    local function step()
                      index = index + 1
                      local item = pending[index]
                      if item == nil then
                        tern.chrome.refresh()
                        return
                      end
                      read_status(item.host, item.cwd, function(entry)
                        if entry == nil then
                          step()
                          return
                        end
                        cache[item.key] = entry
                        local names = {}
                        for name in string.gmatch(entry.change, "%S+") do
                          table.insert(names, name)
                        end
                        with_distance(item.host, entry, names, 1, step)
                      end)
                    end
                    step()
                  end

                  local function focused_target(cx)
                    local focused = cx.session:focused()
                    if focused == nil then
                      return nil
                    end
                    local info = cx.session:pane(focused)
                    if info == nil or info.cwd == nil or info.cwd == "" then
                      return nil
                    end
                    -- focused() may be session-qualified; the pane list and
                    -- host membership use the plain PaneInfo id.
                    return info.cwd, info.pane, hostlib_host_of_pane(cx, info.pane)
                  end

                  -- `pump` is hoisted above the queue: jj callbacks call it.

                  local function jj_command(id, title, icon, run)
                    tern.command({
                      id = id,
                      title = title,
                      icon = icon,
                      group = "tern-jj",
                      available = function(cx)
                        return focused_target(cx) ~= nil
                      end,
                      run = function(cx)
                        local cwd, pane, host = focused_target(cx)
                        if cwd == nil or pane == nil then
                          cx:toast("error", "the focused pane has no directory")
                          return
                        end
                        if host == nil then
                          cx:toast("error", "could not resolve the pane's host")
                          return
                        end
                        run(cx, cwd, pane, host)
                        pump(cx)
                      end,
                    })
                  end

                  jj_command("create", "jj: new workspace", "branch", create)
                  jj_command("open", "jj: open workspace", "branch", open)
                  jj_command("remove", "jj: remove workspace", "branch", remove)

                  tern.command({
                    id = "refresh-status",
                    title = "jj: refresh status",
                    icon = "refresh",
                    group = "tern-jj",
                    run = function(cx)
                      refresh_status(cx)
                      pump(cx)
                    end,
                  })

                  -- f9 and o are not ours: tern silently drops a bind whose chord is taken.
                  tern.bind("ctrl+alt+shift+j", "plugin.jj.create")
                  tern.bind("ctrl+alt+shift+f10", "plugin.jj.open")
                  tern.bind("ctrl+alt+shift+r", "plugin.jj.remove")
                  tern.bind("ctrl+alt+shift+f8", "plugin.jj.refresh-status")

                  -- Carries out what the last jj run queued.
                  -- One report per pass: each carries window IPC
                  -- (a toast, a tab, a close), and a pass bills
                  -- to the hook that pumped it. Draining the
                  -- queue in one pass billed them all to that
                  -- hook, tripping its budget and disabling the
                  -- plugin until a reload. `sleep(0)` re-arms the
                  -- rest as their own passes.
                  local function flush(cx)
                    if #reports == 0 then
                      return
                    end
                    local report = reports[1]
                    table.remove(reports, 1)

                    local function continue()
                      if #reports > 0 then
                        tern.sleep(0):next(function(_, _, live)
                          if live ~= nil then
                            pump(live)
                          end
                        end)
                      end
                    end

                    if report.pick ~= nil then
                      inflight = inflight + 1
                      ask_pick(cx, {
                        items = report.pick.items,
                        current = report.pick.current,
                      }, function(answer_cx, _action, choice)
                        -- ask_pick pumped once on
                        -- resolve; the queued open
                        -- needs its own re-arm.
                        pump(answer_cx)
                        if choice == nil then
                          return
                        end
                        -- No checkout: the pick ends here. ask_pick
                        -- already took the dialog's decrement, so this
                        -- return balances it; before, the count never
                        -- reached zero and the pump settled forever.
                        if choice.root == "" then
                          warn(answer_cx, "error", "no checkout for " .. choice.name, "the workspace has no directory")
                          return
                        end
                        open_in(answer_cx, choice.root, choice.name, false, report.pick.main_root, report.pick.host)
                        pump(answer_cx)
                      end)
                      return
                    end
                    if report.refresh ~= nil then
                      inflight = inflight - 1
                      refresh_status(cx)
                      return
                    end
                    if report.close_tab ~= nil then
                      inflight = inflight - 1
                      local tab = tab_for_workspace(cx, report.close_tab.host, report.close_tab.root, report.close_tab.pane)
                      if tab == nil then
                        tern.log.info("tern-jj: no tab held the removed workspace", report.close_tab.root)
                      else
                        close_tab(cx, tab)
                      end
                      return
                    end
                    if report.jj_next ~= nil then
                      inflight = inflight - 1
                      report.jj_next(report.result)
                      return
                    end
                    if report.open ~= nil then
                      -- No decrement here: ask_pick already took
                      -- the dialog's decrement for every pick
                      -- ending (dismissed, empty root, chosen).
                      -- A create's count is consumed by `jj_next`.

                      local root = report.open.root
                      local name = report.open.name
                      local host = report.open.host

                      local tab = tabs[hostlib_key(host, root)]
                      if tab ~= nil and focus_tab(cx, tab) then
                        show(cx, "info", "focused " .. name, root)
                      else
                        local current = hostlib_current(cx)
                        if current ~= nil and hostlib_name(current) ~= hostlib_name(host) then
                          show(
                            cx,
                            "error",
                            "workspace " .. name .. " is on " .. hostlib_name(host),
                            "switch to that host to open it"
                          )
                          return
                        end
                        -- new_tab takes a launch that carries no name, and answers with its pane, not its tab.
                        local label = tab_name(host, report.open.main_root, name)
                        local opened = cx.layout:new_tab({ cwd = root })
                        local tab = opened ~= nil and cx.session:tab_of(opened) or nil
                        if tab ~= nil then
                          cx.layout:name_tab(tab, label)
                        end
                        if opened == nil then
                          if report.open.created and report.open.main_root ~= nil then
                            rollback(cx, host, report.open.main_root, name, root)
                          else
                            show(cx, "error", "could not open a tab for " .. name, root)
                          end
                        else
                          tabs[hostlib_key(host, root)] = tab

                          -- post_create first, while the tab is one pane, so the layout's splits
                          -- inherit its setup. Typed straight away: a fresh pane's pty buffers
                          -- input, and a settle has no command to wait for, so it burns its 30 s.
                          if postCreate ~= "" then
                            cx:run(opened, postCreate .. "\r")
                          end

                          -- `opened` is the new pane id, which is what split takes.
                          if ideLayoutEnabled then
                            -- Its own continuation: every `:next` runs as the `await` hook in a
                            -- 50 ms budget, and sharing a callback tripped "await exceeded 50 ms".
                            tern.sleep(0):next(function(_, _, idle)
                              if idle == nil then
                                return
                              end
                              if not ide_layout_apply(idle, opened) then
                                warn(idle, "error", "could not lay out " .. name)
                              end
                              pump(idle)
                            end)
                          end
                          show(cx, "success", "opened " .. name, root)
                        end
                      end
                      return
                    end
                    show(cx, report.level, report.text, report.sub)
                    continue()
                  end

                  -- The pump: jj callbacks drive it (see `jj`); this
                  -- fallback covers the paths no process callback
                  -- reaches.
                  local poll_armed = false
                  pump = function(cx)
                    flush(cx)

                    -- On `inflight`, not the queue: a step that spawned
                    -- the next one keeps it alive. But a flush pass can
                    -- queue a report of its own (an open, a toast) with
                    -- no process to pump it, so the poller covers those.
                    if inflight == 0 and #reports == 0 then
                      poll_armed = false
                      return
                    end
                    -- One poller at a time: every focus event used
                    -- to arm its own settle chain, and each fired
                    -- one re-armed, so N events left N pollers.
                    if poll_armed then
                      return
                    end
                    poll_armed = true
                    tern.sleep(120):next(function(_, _, live)
                      poll_armed = false
                      if live ~= nil then
                        pump(live)
                      end
                    end)
                  end

                  tern.on("title", function(_ev, cx)
                    pump(cx)
                  end)

                  tern.on("pane_closed", function(ev)
                    if ev ~= nil and ev.pane ~= nil then
                      pane_hosts[ev.pane] = nil
                    end
                  end)

                  -- Queued: the focus hook's 50 ms budget cannot cover refresh_status spawning jj.
                  -- One refresh per quiet period: a focus storm (every pane
                  -- switch fires one) queued a scan each, and one flush ran
                  -- them all inside a single hook pass, tripping the budget
                  -- and disabling the plugin until a reload.
                  local focus_due = false
                  tern.on("focus", function(ev, cx)
                    if focus_due then
                      return
                    end
                    focus_due = true
                    tern.sleep(500):next(function(_, _, live)
                      focus_due = false
                      if live == nil then
                        return
                      end
                      inflight = inflight + 1
                      table.insert(reports, { refresh = true })
                      pump(live)
                    end)
                  end)
              '';

          # The manifest's entry: the window half exceeds the load hook's
          # budget, so the entry compiles it on the first timer tick, where
          # the compile gets its own budget, and needs no settle.
          entry =
            pkgs.writers.writeText "tern-jj-entry.luau" # luau
              ''
                -- !nonstrict
                local started = false
                tern.timer(1, function()
                  if started then
                    return
                  end
                  started = true
                  local body = loadstring(tern.fs.read("window.luau"))
                  if type(body) ~= "function" then
                    tern.log.error("tern-jj: window.luau did not compile")
                    return
                  end
                  body()
                end)
              '';

        in
        pkgs.runCommand "tern-jj-plugin" { } ''
          mkdir --parents "$out"
          ln --symbolic ${manifest} "$out/plugin.toml"
          ln --symbolic ${entry} "$out/init.luau"
          ln --symbolic ${window} "$out/window.luau"
        '';
    };
}
