import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "ProfileMatch.js" as ProfileMatch

// Which Chromium profile each browser window belongs to, worked out once for
// every monitor's bar. The Profile Windows extension in chromium/ reports each
// profile's windows; ProfileMatch pairs them with Hyprland's.
Item {
  id: root

  // Injected by omarchy-shell.
  property var shell: null
  property var manifest: null

  readonly property string appId: "chromium"
  readonly property string titleSuffix: " - Chromium"

  // Profile directory -> { key, name, email, picture, windows }.
  property var profiles: ({})
  // Toplevel address -> profile directory.
  property var bindings: ({})

  function profileFor(address) {
    var key = root.bindings[String(address)]
    return key && root.profiles[key] ? root.profiles[key] : null
  }

  function appIdOf(toplevel) {
    if (toplevel.wayland && toplevel.wayland.appId) return String(toplevel.wayland.appId)
    var ipc = toplevel.lastIpcObject
    return ipc && ipc.class ? String(ipc.class) : ""
  }

  // A browser window is titled after the tab it shows. Null for anything else.
  function tabTitle(title) {
    var text = String(title || "")
    var end = text.length - root.titleSuffix.length
    return end > 0 && text.lastIndexOf(root.titleSuffix) === end ? text.slice(0, end) : null
  }

  function readProfiles(text) {
    var parsed = null
    try {
      parsed = JSON.parse(text)
    } catch (error) {
      return
    }
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return

    var next = {}
    for (var key in parsed) {
      var entry = parsed[key]
      if (!entry || typeof entry !== "object") continue
      var windows = []
      var reported = Array.isArray(entry.windows) ? entry.windows : []
      for (var i = 0; i < reported.length; i++) {
        if (!reported[i] || typeof reported[i] !== "object") continue
        windows.push({ title: String(reported[i].title || ""), focused: reported[i].focused === true })
      }
      next[key] = {
        key: key,
        name: String(entry.name || ""),
        email: String(entry.email || ""),
        picture: String(entry.picture || ""),
        windows: windows
      }
    }
    root.profiles = next
    settle.restart()
  }

  function pair() {
    var windows = []
    var list = Hyprland.toplevels.values
    for (var i = 0; i < list.length; i++) {
      var toplevel = list[i]
      if (!toplevel || root.appIdOf(toplevel) !== root.appId) continue
      windows.push({
        address: String(toplevel.address),
        title: root.tabTitle(toplevel.title),
        active: toplevel === Hyprland.activeToplevel
      })
    }

    var next = ProfileMatch.resolve(windows, root.profiles, root.bindings)
    if (JSON.stringify(next) !== JSON.stringify(root.bindings)) root.bindings = next
  }

  readonly property string stateDir: Quickshell.env("XDG_RUNTIME_DIR") + "/chromium-profile-windows"

  // A file is only watched once it exists, and after a boot this one doesn't
  // until the browser first runs. Never overwrites what a profile has written.
  Process {
    command: ["sh", "-c", "mkdir -p -m 700 \"$1\" && set -C && : 2>/dev/null > \"$1/state.json\"", "sh", root.stateDir]
    running: true
    onExited: stateFile.path = root.stateDir + "/state.json"
  }

  FileView {
    id: stateFile
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readProfiles(text())
    onLoadFailed: root.readProfiles("{}")
  }

  // Hyprland and the profiles each report a change in their own time, so pair
  // once both have had a moment to: a pairing made on half of it would stick.
  Timer {
    id: settle
    interval: 150
    onTriggered: root.pair()
  }

  Connections {
    target: Hyprland.toplevels
    function onValuesChanged() { settle.restart() }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "windowtitlev2" || name === "activewindowv2") settle.restart()
    }
  }

  Component.onCompleted: settle.restart()
}
