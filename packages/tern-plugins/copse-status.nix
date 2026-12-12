{
  perSystem =
    {
      pkgs,
      ...
    }:
    let
      inherit (import ./_lib.nix) hostlib;
    in
    {
      # tern-copse-status: the copse queue in the status line.
      #
      # A chip counts the jobs copse runs (and the frozen ones among them) and
      # the jobs it queues; nothing shows while no daemon answers. A chip
      # click opens the copse TUI as an overlay. The queue belongs to the
      # focused pane's host, so the chip follows the host.
      #
      # `copse list` STARTS the daemon when no socket answers, so the poll
      # checks the socket first and reports nothing while the daemon is down.
      packages.tern-copse-status-plugin =
        let
          manifest = pkgs.writers.writeTOML "tern-copse-status-plugin.toml" {
            schema = 1;
            id = "copse-status";
            name = "Copse Status";
            version = "0.1.0";
            description = "Status-line summary of the copse queue; click for the copse TUI.";
            icon = "terminal";

            window = "init.luau";
          };

          entry =
            pkgs.writers.writeText "tern-copse-status-init.luau" # luau
              ''
                --!nonstrict

                ${hostlib}

                local ID = "copse-status"
                local OPEN = "plugin." .. ID .. ".open"

                -- One poll is one socket round trip (about 12 ms), so five
                -- seconds stays cheap; the timer hook has 50 ms.
                local TICK_MS = 5000
                local TIMEOUT_MS = 5000

                local counts = { running = 0, queued = 0, frozen = 0 }
                local shown = "0/0/0"
                local shown_host = nil
                local shown_name = nil

                -- Runs on the pane's host. Status 3 means no daemon socket:
                -- `copse list` would start one, so it must not run.
                local PROBE = table.concat({
                	'if [ -n "$XDG_RUNTIME_DIR" ]; then',
                	'  path="$XDG_RUNTIME_DIR/copse/copse.sock"',
                	'elif [ -n "$XDG_STATE_HOME" ]; then',
                	'  path="$XDG_STATE_HOME/copse/copse.sock"',
                	'else',
                	'  path="$HOME/.local/state/copse/copse.sock"',
                	'fi',
                	'[ -e "$path" ] || exit 3',
                	'exec copse list --json',
                }, "\n") .. "\n"

                -- A change through any window drops the formatter's cache.
                local function set_counts(fresh, host)
                	local encoded = ("%d/%d/%d"):format(fresh.running, fresh.queued, fresh.frozen)
                	local name = hostlib_name(host)
                	local changed = encoded ~= shown or name ~= shown_name
                	counts = fresh
                	shown = encoded
                	shown_name = name
                	shown_host = host
                	if changed then
                		tern.chrome.refresh()
                	end
                end

                -- `copse list --json` answers with one JobView per retained
                -- job: all states, newest first, up to the retention limit.
                local function summarise(entries)
                	local fresh = { running = 0, queued = 0, frozen = 0 }
                	for _, entry in ipairs(entries) do
                		local job = if type(entry) == "table" then entry.job else nil
                		if type(job) == "table" then
                			if job.state == "running" then
                				fresh.running += 1
                				if job.frozen == true then
                					fresh.frozen += 1
                				end
                			elseif job.state == "queued" then
                				fresh.queued += 1
                			end
                		end
                	end
                	return fresh
                end

                local polling = false

                local function refresh(cx)
                	if polling then
                		return
                	end
                	local pane = cx.session:focused()
                	local host = nil
                	if pane ~= nil then
                		host = hostlib_host_of_pane(cx, pane)
                	end
                	if host == nil then
                		host = hostlib_current(cx)
                	end
                	if host == nil then
                		set_counts({ running = 0, queued = 0, frozen = 0 }, nil)
                		return
                	end
                	polling = true
                	local started, spawn_error = pcall(function()
                		hostlib_sh(host, PROBE, { timeout_ms = TIMEOUT_MS }, function(result)
                			polling = false
                			if result.status == 3 then
                				set_counts({ running = 0, queued = 0, frozen = 0 }, host)
                				return
                			end
                			if result.status ~= 0 then
                				tern.log.warn(
                					"copse status: copse list failed on "
                						.. hostlib_name(host)
                						.. " with status "
                						.. tostring(result.status)
                				)
                				return
                			end
                			local decoded_ok, decoded = pcall(tern.json.decode, result.stdout)
                			if not decoded_ok or type(decoded) ~= "table" then
                				tern.log.warn("copse status: could not decode the copse list output")
                				return
                			end
                			set_counts(summarise(decoded), host)
                		end)
                	end)
                	if not started then
                		polling = false
                		tern.log.warn("copse status: could not start copse: " .. tostring(spawn_error))
                	end
                end

                -- The TUI takes the overlay over the focused pane and gives the
                -- focus back when it exits.
                tern.command({
                	id = "open",
                	title = "Copse",
                	icon = "terminal",
                	group = "copse-status",
                	run = function(cx)
                		local origin = cx.session:focused()
                		if origin == nil then
                			cx:toast("error", "no focused pane to overlay copse")
                			return
                		end
                		local pane = cx.layout:split(origin, "right", { command = "copse" }, { focus = false })
                		if pane == nil then
                			cx:toast("error", "could not open copse")
                			return
                		end
                		local floated, float_error = cx.layout:float(pane, origin)
                		if not floated then
                			cx.layout:close(pane)
                			cx:toast("error", "could not overlay copse", float_error)
                			return
                		end
                		cx.layout:focus(pane)
                	end,
                })

                tern.chrome.status(function(_pane)
                	local segments = {}
                	if counts.running > 0 then
                		table.insert(segments, {
                			text = counts.running .. " running",
                			icon = "run",
                			tone = "accent",
                			command = OPEN,
                		})
                	end
                	if counts.frozen > 0 then
                		table.insert(segments, {
                			text = counts.frozen .. " frozen",
                			tone = "warn",
                			command = OPEN,
                		})
                	end
                	if counts.queued > 0 then
                		table.insert(segments, {
                			text = counts.queued .. " queued",
                			tone = "muted",
                			command = OPEN,
                		})
                	end
                	if #segments == 0 then
                		return nil
                	end
                	if shown_host ~= nil and not hostlib_is_local(shown_host) then
                		table.insert(segments, 1, {
                			text = hostlib_name(shown_host),
                			tone = "muted",
                			command = OPEN,
                		})
                	end
                	return segments
                end)

                -- Rearm first: a callback cut off at the budget must not end
                -- the chain.
                local function loop(cx)
                	tern.timer(TICK_MS, loop)
                	if cx ~= nil then
                		refresh(cx)
                	end
                end
                tern.timer(100, loop)

                -- The queue belongs to the focused pane's host.
                tern.on("focus", function(_ev, cx)
                	refresh(cx)
                end)
              '';
        in
        pkgs.runCommand "tern-copse-status-plugin" { } ''
          mkdir --parents "$out"
          ln --symbolic ${manifest} "$out/plugin.toml"
          ln --symbolic ${entry} "$out/init.luau"
        '';
    };
}
