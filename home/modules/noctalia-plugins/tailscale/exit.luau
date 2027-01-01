--!nonstrict
-- Exit-node picker, replacing the old rofi menu: "None" plus every offered
-- exit node; picking one runs `tailscale set --exit-node=…` and closes.

local nodes = {}
local current = ""

local function apply(node)
  -- An empty value clears the selection, as in the old waybar script.
  noctalia.runAsync({ "tailscale", "set", "--exit-node=" .. node })
  panel.close()
end

local function render()
  local rows = {}
  local function entry(label, value)
    table.insert(rows, ui.button({
      text = label,
      variant = current == value and "primary" or "default",
      onClick = function() apply(value) end,
    }))
  end
  entry("None", "")
  for _, node in ipairs(nodes) do
    entry(node, node)
  end
  panel.render(ui.column({ gap = 6, align = "stretch" }, {
    ui.label({ text = "Exit node", fontWeight = "bold" }),
    ui.scroll({ gap = 4 }, rows),
  }))
end

function onOpen()
  -- exit-node list has no --json (tailscale 1.106); same parsing as the old
  -- waybar module: skip header lines, take HOSTNAME, drop the tailnet domain.
  noctalia.runAsync(
    "tailscale exit-node list | tail -n +2 | grep -v '^#' | grep -v HOSTNAME | awk '{print $2}' | sed 's/\\..*//' | grep -v '^$'",
    function(result)
      nodes = {}
      if result.exitCode == 0 and not result.timedOut then
        for line in result.stdout:gmatch("[^\r\n]+") do
          table.insert(nodes, line)
        end
      end
      render()
    end
  )
  noctalia.runAsync(
    "tailscale status --json | jq -c '.ExitNodeStatus as $e | { active: ($e != null), name: (if $e == null then null else ([.Peer // {} | .[] | select(.ID == $e.ID) | .HostName] | first) end) }'",
    function(result)
      current = ""
      if result.exitCode == 0 and not result.timedOut then
        local ok, decoded = pcall(noctalia.json.decode, result.stdout)
        if ok and type(decoded) == "table" and decoded.active == true then
          current = decoded.name or ""
        end
      end
      render()
    end
  )
end
