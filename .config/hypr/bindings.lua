-- Keep only your personal keybinding overrides here. Add new bindings with
-- o.bind or replace defaults with o.rebind.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable only the preinstalled app/webapp bindings, set this in the same
-- place in ~/.config/hypr/hyprland.lua:
--   omarchy_preinstalled_bindings = false

-- Add a new binding. xdg-terminal-exec opens the default terminal.
-- o.bind("SUPER + SHIFT + R", "SSH", "xdg-terminal-exec -e ssh your-server")

-- Change an existing binding. o.rebind takes the same arguments as o.bind.
-- This example replaces the default file manager with Flea.
-- o.rebind("SUPER + SHIFT + F", "File manager", { launch = "flea" })

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, { panel = "omarchy.emojis" })

-- Split workspaces across monitors: 1-5 on left monitor (DP-1), 6-10 on right monitor (HDMI-A-2).
local left_monitor = "DP-1"
local right_monitor = "HDMI-A-2"

local function move_window_to(slot, monitor_name, follow)
  return function()
    local window = hl.get_active_window()
    local monitor = hl.get_monitor(monitor_name) or hl.get_active_monitor()
    if not window or not monitor then
      return
    end

    local id = o.workspaces.workspace_id(monitor, slot)
    local existing = hl.get_workspace(id)
    if not existing then
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = false, window = "address:" .. window.address }))
      hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
      if follow ~= false then
        hl.dispatch(hl.dsp.focus({ monitor = monitor.name }))
        hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
      end
    else
      if existing.monitor and existing.monitor.name ~= monitor.name then
        hl.dispatch(hl.dsp.workspace.move({ workspace = tostring(id), monitor = monitor.name }))
      end
      hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = follow ~= false, window = "address:" .. window.address }))
    end
  end
end

for workspace = 1, 10 do
  local key = "code:" .. tostring(workspace + 9)
  local monitor_name = workspace <= 5 and left_monitor or right_monitor
  local slot = workspace <= 5 and workspace or (workspace - 5)

  o.rebind("SUPER + " .. key, "Switch to workspace " .. workspace, o.workspaces.focus(slot, monitor_name))
  o.rebind("SUPER + SHIFT + " .. key, "Move window to workspace " .. workspace, move_window_to(slot, monitor_name, true))
  o.rebind("SUPER + SHIFT + ALT + " .. key, "Move window silently to workspace " .. workspace, move_window_to(slot, monitor_name, false))
end

o.bind("SUPER + ALT + W", "Fonds d’écran personnels", "~/.local/bin/wallpaper-picker")

-- gabriel.alttab
o.rebind("ALT + TAB", "Fenêtre suivante", hl.dsp.global("gabriel.alttab:next"))
o.rebind("ALT + SHIFT + TAB", "Fenêtre précédente", hl.dsp.global("gabriel.alttab:prev"))
for _, key in ipairs({"Alt_L", "Alt_R"}) do
  hl.bind(key, function() hl.dispatch(hl.dsp.global("gabriel.alttab:accept")) end,
    { release = true, ignore_mods = true, non_consuming = true, transparent = true })
end

require("hypr.terminal-f1")
o.bind("SUPER + F1", "Afficher ou masquer le scratchpad F1", hl.dsp.workspace.toggle_special("scratchpad-f1"))
o.bind("SUPER + ALT + F1", "Envoyer la fenêtre au scratchpad F1", hl.dsp.window.move({ workspace = "special:scratchpad-f1", follow = false }))
