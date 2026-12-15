-- omacast launcher (typecraft.omacast). Based on `omacast setup hyprland`.
-- Alt+Space is Omarchy's dictation toggle by default; rebind takes it over.
o.rebind("ALT + SPACE", "omacast launcher", hl.dsp.global("omacast:toggle"), { submap_universal = true })
-- While the launcher is open, the plugin puts Hyprland in this submap so Super+J/K
-- reach omacast. omacast's own hotkeys are submap_universal so they still work there.
hl.define_submap("omacast", function()
  hl.bind("SUPER + F24", hl.dsp.no_op()) -- a submap needs one bind to exist
end)
-- Blur behind the launcher under Omarchy's Glassy windows.
hl.layer_rule({ match = { namespace = "^omacast$" }, blur = true, ignore_alpha = 0.3 })
