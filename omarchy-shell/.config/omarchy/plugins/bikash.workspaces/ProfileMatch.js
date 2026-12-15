// Pairs Hyprland's Chromium windows with the profile each belongs to.
//
// Chromium runs every profile in one process under one app id, so Hyprland
// can't tell them apart. Each profile reports its own windows instead, as the
// title of the tab showing and whether the window has focus. A window is
// paired with a profile once only that profile can account for it, and stays
// paired: a window never changes profile.
//
//   windows:  [{ address, title, active }]
//   profiles: { key: { windows: [{ title, focused }] } }
//   bound:    { address: key }, as returned last time

function countTitled(list, title) {
  var count = 0
  for (var i = 0; i < list.length; i++) {
    if (list[i].title === title) count++
  }
  return count
}

function profileWindows(profiles, key) {
  var profile = profiles[key]
  return profile && Array.isArray(profile.windows) ? profile.windows : []
}

// The profile shows no such window while another does: the pairing was made
// on reports that were out of date.
function contradicted(title, key, profiles) {
  if (!profiles[key] || countTitled(profileWindows(profiles, key), title) > 0) return false
  for (var other in profiles) {
    if (other !== key && countTitled(profileWindows(profiles, other), title) > 0) return true
  }
  return false
}

function focusedCount(profiles) {
  var count = 0
  for (var key in profiles) {
    var list = profileWindows(profiles, key)
    for (var i = 0; i < list.length; i++) {
      if (list[i].focused) count++
    }
  }
  return count
}

function hasFocusedTitled(list, title) {
  for (var i = 0; i < list.length; i++) {
    if (list[i].focused && list[i].title === title) return true
  }
  return false
}

function resolve(windows, profiles, bound) {
  var next = {}
  var i

  for (i = 0; i < windows.length; i++) {
    var kept = bound[windows[i].address]
    if (kept && !contradicted(windows[i].title, kept, profiles)) next[windows[i].address] = kept
  }

  var oneFocused = focusedCount(profiles) === 1
  var changed = true

  while (changed) {
    changed = false

    for (i = 0; i < windows.length; i++) {
      var title = windows[i].title
      if (next[windows[i].address] || title === null) continue

      var unbound = []
      var taken = {}
      for (var j = 0; j < windows.length; j++) {
        if (windows[j].title !== title) continue
        var owner = next[windows[j].address]
        if (owner) taken[owner] = (taken[owner] || 0) + 1
        else unbound.push(windows[j])
      }

      // What each profile reports under this title, less what is paired.
      var candidates = []
      var room = {}
      for (var key in profiles) {
        var left = countTitled(profileWindows(profiles, key), title) - (taken[key] || 0)
        if (left <= 0) continue
        candidates.push(key)
        room[key] = left
      }

      // More windows than the one profile reports means another profile's
      // report is behind, so wait for it.
      if (candidates.length === 1 && unbound.length <= room[candidates[0]]) {
        for (var u = 0; u < unbound.length; u++) next[unbound[u].address] = candidates[0]
        changed = true
        break
      }

      // Several profiles show this title. Only one window has focus, and
      // both sides know which.
      if (!oneFocused || !windows[i].active) continue
      var focused = []
      for (var c = 0; c < candidates.length; c++) {
        if (hasFocusedTitled(profileWindows(profiles, candidates[c]), title)) focused.push(candidates[c])
      }
      if (focused.length === 1) {
        next[windows[i].address] = focused[0]
        changed = true
        break
      }
    }
  }

  return next
}
