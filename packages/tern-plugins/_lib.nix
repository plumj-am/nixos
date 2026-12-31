# Shared Luau for the tern-plugins packages. outputs.nix skips any path holding
# "/_", so this file is not pulled into the flake's module tree.
{
  # One tern plugin package: write plugin.toml from `manifest`, link the entry
  # as init.luau, and link any extra files by output name.
  mkTernPlugin =
    pkgs:
    {
      derivation,
      manifestName,
      manifest,
      entry,
      files ? { },
    }:
    let
      manifestFile = pkgs.writers.writeTOML manifestName manifest;
      extraFiles =
        files
        |> pkgs.lib.mapAttrsToList (name: path: "ln --symbolic ${path} \"$out/${name}\"")
        |> pkgs.lib.concatStringsSep "\n";
    in
    pkgs.runCommand derivation { } ''
      mkdir --parents "$out"
      ln --symbolic ${manifestFile} "$out/plugin.toml"
      ln --symbolic ${entry} "$out/init.luau"
      ${extraFiles}
    '';

  # One manifest entry per package, so this chunk is prepended into each entry's Luau instead of
  # required; callers use `ide_layout_apply(cx, pane)` and `ide_layout_pane(cx)`, and locals are
  # prefixed to avoid clashes.
  ideLayout = # luau
    ''
      local IDE_TOP_RATIO = 0.75
      local IDE_LEFT_RATIO = 0.625
      -- No IDE_AGENT_COMMAND: the native agent uses
      -- agent_command from tern's settings.

      -- TabTree node: a leaf is {pane=...}; else a split with [1], [2] and a `split` axis.
      -- The leaf's parent IS the divider that resizes it; a "has children" match would pick a nested divider.
      local function ide_parent_of(node, pane)
        if node == nil or node.pane ~= nil then
          return nil
        end

        local left, right = node[1], node[2]
        if left == nil or right == nil then
          return nil
        end

        if left.pane == pane then
          return { node = node, first = true }
        elseif right.pane == pane then
          return { node = node, first = false }
        end

        return ide_parent_of(left, pane) or ide_parent_of(right, pane)
      end

      -- `split` here is "right"/"down", not the "Row"/"Column" axis `tern inspect` prints.
      -- Each split node carries an id, so `set_ratio` moves the divider exactly, where `resize`
      -- would need a cell probe: pane cell counts are not exposed window-side.

      -- The split holding `child` (the id of a subtree) and the side that subtree is on.
      local function ide_split_of(node, child)
        if node == nil or node.pane ~= nil then
          return nil
        end

        local left, right = node[1], node[2]
        if left == nil or right == nil then
          return nil
        end

        if left.id == child then
          return { node = node, first = true }
        elseif right.id == child then
          return { node = node, first = false }
        end

        return ide_split_of(left, child) or ide_split_of(right, child)
      end

      -- set_ratio names the first side's share; `found.first` says which side holds the pane.
      local function ide_set_share(cx, tab, found, want)
        if found == nil or found.node.id == nil then
          return false
        end

        local ratio = want
        if not found.first then
          ratio = 1 - want
        end

        return cx.layout:set_ratio(tab, found.node.id, ratio)
      end

      -- The divider above the pane's own one, so a cell keeps its share of the whole tab.
      local function ide_set_outer(cx, pane, want)
        local tab = cx.session:tab_of(pane)
        if tab == nil then
          return false
        end

        local tree = cx.session:layout(tab)
        if tree == nil then
          return false
        end

        local inner = ide_parent_of(tree.root, pane)
        if inner == nil or inner.node.id == nil then
          return false
        end

        return ide_set_share(cx, tab, ide_split_of(tree.root, inner.node.id), want)
      end

      -- Pane ids before the agent opens, to find the pane `new_agent_block` added.
      local function ide_panes(cx)
        local ids = {}
        for _, other in ipairs(cx.session:panes()) do
          ids[other.pane] = true
        end
        return ids
      end

      local function ide_new_pane(cx, before)
        for _, other in ipairs(cx.session:panes()) do
          if not before[other.pane] then
            return other.pane
          end
        end
        return nil
      end

      -- Focused pane, else the window's first (headless).
      local function ide_layout_pane(cx)
        local pane = cx.session:focused()
        if pane ~= nil then
          return pane
        end
        for _, other in ipairs(cx.session:panes()) do
          return other.pane
        end
        return nil
      end

      -- Split down before right, else the tree comes out three-region; focus = false keeps the caller's pane.
      local function ide_layout_apply(cx, pane)
        if pane == nil then
          return false
        end

        local south = cx.layout:split(pane, "down", nil, { focus = false })
        if south == nil then
          return false
        end

        local bottom_right = cx.layout:split(south, "right", nil, { focus = false })
        if bottom_right == nil then
          return false
        end

        -- A native agent pane, not a shell running omp: the built-in
        -- `new_agent_block` command opens one with agent_command from
        -- tern's settings and the focused pane's cwd, and sends no prompt,
        -- so the agent starts empty. Agent blocks take automatic placement
        -- (a full-width column on a tall tab), so move the new pane beside
        -- the editor instead of trusting where the action put it.
        local before = ide_panes(cx)
        cx:action("new_agent_block")
        local agent = ide_new_pane(cx, before)
        if agent ~= nil then
          cx.layout:move(agent, pane, "right")
        end

        -- Ratios last: the pane's own divider only exists once the agent is in place.
        ide_set_outer(cx, pane, IDE_TOP_RATIO)

        local tab = cx.session:tab_of(pane)
        local tree = tab and cx.session:layout(tab) or nil
        local found = tree and ide_parent_of(tree.root, pane) or nil
        if found ~= nil and found.node.split == "right" then
          ide_set_share(cx, tab, found, IDE_LEFT_RATIO)
        end

        cx.layout:focus(pane)
        return true
      end
    '';

  # Host-aware helpers for window halves. A window half runs on the machine
  # that shows the window, so tern.fs and tern.process are local there; a
  # path taken from a pane must be handled on that pane's host. Remote work
  # goes over ssh, with the script on stdin because the login shell on this
  # fleet is nushell.
  hostlib = # luau
    ''
      local function hostlib_hosts(cx)
        local ok, hosts = pcall(function()
          return cx.hosts:list()
        end)
        if not ok or type(hosts) ~= "table" then
          return nil
        end
        return hosts
      end

      local function hostlib_pane_hosts(cx)
        local map = {}
        for _, host in ipairs(hostlib_hosts(cx) or {}) do
          for _, id in ipairs(host.panes or {}) do
            map[id] = host
          end
        end
        return map
      end

      local function hostlib_host_of_pane(cx, pane)
        if pane == nil then
          return nil
        end
        local hosts = hostlib_hosts(cx)
        if hosts == nil then
          return nil
        end
        for _, host in ipairs(hosts) do
          for _, id in ipairs(host.panes or {}) do
            if id == pane then
              return host
            end
          end
        end
        -- A parked pane has no tab, but the host list carries it already.
        local ok_tab, tab_id = pcall(function()
          return cx.session:tab_of(pane)
        end)
        if not ok_tab or tab_id == nil then
          return nil
        end
        local ok_tabs, tabs = pcall(function()
          return cx.session:tabs()
        end)
        local ok_sessions, sessions = pcall(function()
          return cx.sessions:list()
        end)
        if not ok_tabs or not ok_sessions then
          return nil
        end
        local session_id = nil
        for _, tab in ipairs(tabs) do
          if tab.id == tab_id then
            session_id = tab.session
            break
          end
        end
        if session_id == nil then
          return nil
        end
        for _, session in ipairs(sessions) do
          if session.id == session_id then
            for _, host in ipairs(hosts) do
              if host.id == session.host then
                return host
              end
            end
          end
        end
        return nil
      end

      local function hostlib_current(cx)
        local ok, host = pcall(function()
          return cx.hosts:current()
        end)
        if ok then
          return host
        end
        return nil
      end

      local function hostlib_name(host)
        if host == nil then
          return "local"
        end
        return host.name or "host"
      end

      local function hostlib_is_local(host)
        return host == nil or host.kind == "local"
      end

      -- One key for every map that a path alone used to key.
      local function hostlib_key(host, path)
        return hostlib_name(host) .. "\0" .. tostring(path or "")
      end

      -- POSIX single quoting without two adjacent apostrophes, which the
      -- Nix indented string cannot carry.
      local function hostlib_quote(value)
        return "'" .. string.gsub(tostring(value), "'", "'\"'\"'") .. "'"
      end

      local function hostlib_trim(text)
        return (string.gsub(text or "", "%s+$", ""))
      end

      -- A settings override is "user@host" or { target = "...", port = N }.
      local function hostlib_target(host, overrides)
        if hostlib_is_local(host) then
          return nil, nil
        end
        local name = host.name or ""
        local override = nil
        if type(overrides) == "table" then
          override = overrides[name]
        end
        if type(override) == "table" then
          return override.target or name, override.port
        end
        if type(override) == "string" and override ~= "" then
          return override, nil
        end
        return name, nil
      end

      local function hostlib_ssh_argv(host, overrides)
        local target, port = hostlib_target(host, overrides)
        if target == nil or target == "" then
          return nil
        end
        local argv = { "ssh", "-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=5" }
        if port ~= nil then
          table.insert(argv, "-p")
          table.insert(argv, tostring(port))
        end
        table.insert(argv, target)
        return argv
      end

      local function hostlib_script(argv)
        local parts = {}
        for _, arg in ipairs(argv) do
          table.insert(parts, hostlib_quote(arg))
        end
        return table.concat(parts, " ") .. "\n"
      end

      local function hostlib_process_opts(opts)
        local out = {}
        if opts ~= nil then
          out.cwd = opts.cwd
          out.env = opts.env
          out.stdin = opts.stdin
          out.timeout_ms = opts.timeout_ms
        end
        return out
      end

      -- The remote login shell here is nushell, so a quoted one-liner is
      -- unsafe: the script goes to /bin/sh through stdin instead.
      local function hostlib_sh(host, script, opts, cb)
        opts = opts or {}
        local timeout = opts.timeout_ms or 120000
        if hostlib_is_local(host) then
          local run_opts = hostlib_process_opts(opts)
          run_opts.timeout_ms = timeout
          run_opts.stdin = nil
          return tern.process.run({ "/bin/sh", "-c", script }, run_opts, cb)
        end
        local argv = hostlib_ssh_argv(host, opts.ssh_targets)
        if argv == nil then
          if cb ~= nil then
            cb({ status = 127, stdout = "", stderr = "no ssh target for " .. hostlib_name(host), timed_out = false })
          end
          return
        end
        table.insert(argv, "/bin/sh")
        table.insert(argv, "-s")
        local run_opts = { timeout_ms = timeout }
        if opts.cwd ~= nil and opts.cwd ~= "" then
          run_opts.stdin = "cd -- " .. hostlib_quote(opts.cwd) .. "\n" .. script
        else
          run_opts.stdin = script
        end
        return tern.process.run(argv, run_opts, cb)
      end

      local function hostlib_run(host, argv, opts, cb)
        if hostlib_is_local(host) then
          return tern.process.run(argv, hostlib_process_opts(opts), cb)
        end
        return hostlib_sh(host, hostlib_script(argv), opts, cb)
      end

      local function hostlib_exists(host, path, cb)
        if hostlib_is_local(host) then
          local ok, found = pcall(tern.fs.exists, path)
          return cb(ok and found == true)
        end
        return hostlib_sh(host, "test -e " .. hostlib_quote(path) .. "\n", nil, function(result)
          cb(result.status == 0)
        end)
      end

      local function hostlib_read(host, path, cb)
        if hostlib_is_local(host) then
          local ok, text = pcall(tern.fs.read, path)
          if not ok then
            return cb(nil)
          end
          return cb(text)
        end
        return hostlib_sh(host, "cat -- " .. hostlib_quote(path) .. "\n", nil, function(result)
          if result.status ~= 0 then
            return cb(nil)
          end
          cb(result.stdout)
        end)
      end

      local function hostlib_mkdir_p(host, path, cb)
        if hostlib_is_local(host) then
          local ok = pcall(tern.fs.mkdir, path)
          return cb(ok)
        end
        return hostlib_sh(host, "mkdir -p -- " .. hostlib_quote(path) .. "\n", nil, function(result)
          cb(result.status == 0)
        end)
      end

      local function hostlib_rm_rf(host, path, cb)
        if hostlib_is_local(host) then
          local ok = pcall(tern.fs.remove, path)
          return cb(ok)
        end
        return hostlib_sh(host, "rm -rf -- " .. hostlib_quote(path) .. "\n", nil, function(result)
          cb(result.status == 0)
        end)
      end

      local function hostlib_home(host, cb)
        if hostlib_is_local(host) then
          return cb(tern.getenv("HOME") or "")
        end
        return hostlib_sh(host, "printf '%s' \"$HOME\"\n", nil, function(result)
          if result.status ~= 0 then
            return cb("")
          end
          cb(hostlib_trim(result.stdout))
        end)
      end

      local function hostlib_expand(host, path, cb)
        if string.sub(path, 1, 2) == "~/" then
          return hostlib_home(host, function(home)
            if home == "" then
              return cb(path)
            end
            cb(home .. string.sub(path, 2))
          end)
        end
        cb(path)
      end
    '';
}
