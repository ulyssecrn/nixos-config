--!nonstrict
-- "VPN" label + the active exit node (or OFF), like the old waybar module.
-- Click opens the exit-node picker (exit.luau).

local VPN_COLOR = "#b8bb26" -- fleet palette base0B; the waybar span was green too

local state = { active = false, name = nil }

local function render()
  local container = barWidget.isVertical() and ui.column or ui.row
  barWidget.render(container({ gap = 5, align = "center" }, {
    ui.label({ text = "VPN", color = VPN_COLOR }),
    ui.label({
      text = state.name or (state.active and "ON" or "OFF"),
      color = state.active and "on_surface" or "on_surface_variant",
    }),
  }))
  barWidget.setTooltip("Click to change exit node")
end

local function refresh()
  -- Projected through jq first: a raw `status --json` peer dump is large
  -- enough to trip the plugin CPU budget on big tailnets.
  noctalia.runAsync(
    "tailscale status --json | jq -c '.ExitNodeStatus as $e | { active: ($e != null), name: (if $e == null then null else ([.Peer // {} | .[] | select(.ID == $e.ID) | .HostName] | first) end) }'",
    function(result)
      if result.exitCode == 0 and not result.timedOut then
        local ok, decoded = pcall(noctalia.json.decode, result.stdout)
        if ok and type(decoded) == "table" then
          state.active = decoded.active == true
          state.name = decoded.name
        end
      end
      render()
    end,
    10000
  )
end

function update()
  noctalia.setUpdateInterval(5000)
  refresh()
end

function onClick()
  noctalia.togglePanel("ucorne/tailscale:exit")
end

render()
refresh()
