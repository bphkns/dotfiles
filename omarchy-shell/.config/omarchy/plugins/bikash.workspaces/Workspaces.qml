import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "omarchy.workspaces"

  // Every monitor has workspaces 1-10 of its own, which Hyprland numbers in a
  // block of ten per monitor: 1-10, 11-20, and so on (see
  // default/hypr/monitor-workspaces.lua). Each bar shows its own monitor's block,
  // numbered 1-10, and the one that monitor shows, whichever monitor has focus.
  readonly property int slots: 10

  readonly property var monitor: {
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    return screen ? Hyprland.monitorFor(screen) : Hyprland.focusedMonitor
  }
  readonly property string monitorName: root.monitor ? root.monitor.name : ""

  // Connector -> block, from the file Hyprland keeps them in.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function blockOf(id) {
    return Math.floor((id - 1) / root.slots)
  }

  function slotOf(id) {
    return (id - 1) % root.slots + 1
  }

  function activeWorkspaceId() {
    return root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  }

  // Until Hyprland has written the file, the workspace a monitor shows is in
  // its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    var active = root.activeWorkspaceId()
    return active > 0 ? root.blockOf(active) : 0
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  // The first five of the monitor's own, and any of the rest that exist. After
  // them come workspaces that are only visiting: those of a monitor that is
  // unplugged, which had no room to join this one's.
  function workspaceIds() {
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }

    ids.sort(function(left, right) { return left - right })
    guests.sort(function(left, right) { return left - right })
    return ids.concat(guests)
  }

  function dispatch(expression) {
    if (root.bar) root.bar.run("hyprctl dispatch " + Util.shellQuote(expression))
  }

  function focusWorkspace(id) {
    if (root.blockOf(id) === root.block) {
      root.dispatch("o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")")
    } else {
      root.dispatch("hl.dsp.focus({ workspace = \"" + id + "\" })")
    }
  }

  // A wheel notch moves one entry along the row, and a touchpad adds up its
  // smaller deltas until they make a notch's worth.
  property real wheelAccumulator: 0

  function scrollWorkspaces(delta) {
    var wheel = Util.wheelSteps(root.wheelAccumulator, delta)
    root.wheelAccumulator = wheel.remainder
    if (wheel.steps === 0) return

    // Holds at either end rather than wrapping, so a touchpad swipe that runs
    // long stops on the last workspace.
    var ids = root.workspaceIds()
    var index = ids.indexOf(root.activeWorkspaceId())
    if (index === -1) return
    var target = ids[Util.clamp(index - wheel.steps, 0, ids.length - 1)]
    if (target !== ids[index]) root.focusWorkspace(target)
  }

  // The shown workspace's number sits inside a shape that names its layout:
  // a box tiles, a circle scrolls, and an outlined box floats. Clicking it
  // cycles to the next layout, as Super + L does.
  property string activeMode: "dwindle"
  property bool modeStale: false

  readonly property var boxGlyphs: ["󰎡", "󰎤", "󰎧", "󰎪", "󰎭", "󰎱", "󰎳", "󰎶", "󰎹", "󰎼"]
  readonly property var circleGlyphs: ["󰲞", "󰲠", "󰲢", "󰲤", "󰲦", "󰲨", "󰲪", "󰲬", "󰲮", "󰲰"]
  readonly property var outlineGlyphs: ["󰎣", "󰎦", "󰎩", "󰎬", "󰎮", "󰎰", "󰎵", "󰎸", "󰎻", "󰎾"]

  function numberGlyph(slot, mode) {
    var digit = slot % 10
    if (mode === "scrolling") return root.circleGlyphs[digit]
    if (mode === "floating") return root.outlineGlyphs[digit]
    return root.boxGlyphs[digit]
  }

  // A layout only changes through the layout commands, which ask for a refresh,
  // or a config reload, so each workspace's mode is read once and cached rather
  // than running the script on every workspace switch.
  property var modeCache: ({})
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function showActiveMode() {
    var mode = root.modeCache[root.activeWorkspaceId()]
    if (mode !== undefined) root.activeMode = mode
    else readMode()
  }

  function readMode() {
    if (modeProc.running) {
      root.modeStale = true
      return
    }
    var id = root.activeWorkspaceId()
    if (id === -1) return
    root.modeProcWorkspace = id
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(id)]
    modeProc.running = true
  }

  function refresh() {
    root.modeCache = ({})
    root.modeGeneration++
    readMode()
  }

  // The layout commands act on the focused workspace, so a click on another
  // monitor's bar focuses that monitor first.
  function cycleLayout() {
    if (!root.bar) return
    var command = "omarchy-hyprland-workspace-layout-toggle"
    if (root.monitor && !root.monitor.focused) {
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + root.monitorName + "\" })") + " >/dev/null && " + command
    }
    root.bar.run(command)
  }

  Component.onCompleted: refresh()
  onMonitorChanged: root.showActiveMode()

  Connections {
    target: root.monitor
    function onActiveWorkspaceChanged() { root.showActiveMode() }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") root.refresh()
      // Quickshell credits every workspace switch to the focused monitor, as
      // the event doesn't say which one switched, and misses the workspace a
      // monitor falls back to when its own is moved away. Moving workspaces
      // between monitors switches the others, so ask Hyprland for the truth.
      // A workspace that changes number is only learned by asking too. Every
      // bar shares what Hyprland answers, so one asks after a plain switch.
      var switched = name === "workspacev2" && root.monitor !== null && root.monitor.focused
      if (switched || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (!mode || root.modeProcGeneration !== root.modeGeneration) return
        root.modeCache[root.modeProcWorkspace] = mode
        if (root.modeProcWorkspace === root.activeWorkspaceId()) root.activeMode = mode
      }
    }
    onExited: {
      if (!root.modeStale) return
      root.modeStale = false
      // Deferred: the process still reports running while it signals exit.
      Qt.callLater(root.showActiveMode)
    }
  }

  // Super + L and the default layout change the mode without a focus change,
  // so they ask every bar to read it again.
  ShellIpc {
    target: "omarchy.workspaces"

    function refresh(): void { root.broadcast("refresh") }
  }

  // Apps open on a workspace, one icon per app, in window order. A browser
  // gets one per profile, badged with the profile's picture.
  readonly property int maxAppIcons: 5

  readonly property var profileService: root.bar && root.bar.shell
    ? root.bar.shell.serviceFor("bikash.workspaces") : null

  function profileLabel(profile) {
    if (profile.name && profile.email) return profile.name + " · " + profile.email
    return profile.name || profile.email
  }

  function appsFor(workspace) {
    var appsRevision = DesktopEntries.applications.values.length
    if (!workspace || !workspace.toplevels) return []
    var seen = {}
    var profiled = {}
    var out = []
    var list = workspace.toplevels.values
    for (var i = 0; i < list.length && out.length < root.maxAppIcons; i++) {
      var toplevel = list[i]
      if (!toplevel) continue
      var ipc = toplevel.lastIpcObject
      var appId = toplevel.wayland && toplevel.wayland.appId ? toplevel.wayland.appId : (ipc && ipc.class ? String(ipc.class) : "")
      if (!appId) continue
      var profile = root.profileService ? root.profileService.profileFor(toplevel.address) : null
      var key = profile ? appId + "\n" + profile.key : appId
      if (seen[key]) continue
      seen[key] = true
      if (profile) profiled[appId] = true
      var entry = DesktopEntries.heuristicLookup(appId)
      var icon = entry && entry.icon ? String(entry.icon) : appId
      var source = icon.charAt(0) === "/" ? Util.fileUrl(icon) : Quickshell.iconPath(icon, "application-x-executable")
      var name = entry && entry.name ? String(entry.name) : appId
      out.push({
        appId: appId,
        name: profile ? name + " — " + root.profileLabel(profile) : name,
        source: source,
        badge: profile && profile.picture ? Util.fileUrl(profile.picture) : "",
        profiled: profile !== null
      })
    }
    // A window whose profile isn't known yet joins the icon already there,
    // rather than adding one that goes again a moment later.
    return out.filter(function(app) { return app.profiled || !profiled[app.appId] })
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      model: root.workspaceIds()

      Item {
        id: cell
        required property int modelData
        required property int index

        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        readonly property bool shown: root.monitor !== null && root.monitor.activeWorkspace !== null && root.monitor.activeWorkspace.id === modelData
        readonly property int slot: root.slotOf(modelData)
        readonly property bool firstGuest: root.blockOf(modelData) !== root.block && index > 0 && root.blockOf(root.workspaceIds()[index - 1]) === root.block
        readonly property var apps: root.appsFor(workspace)
        readonly property real iconSize: Style.bar.iconCanvas - Style.space(2)

        // A gap sets visiting workspaces apart from the monitor's own.
        Layout.leftMargin: firstGuest && !root.vertical ? Style.space(6) : 0
        Layout.topMargin: firstGuest && root.vertical ? Style.space(6) : 0

        implicitWidth: cellLayout.implicitWidth
        implicitHeight: cellLayout.implicitHeight
        opacity: shown ? 1 : (occupied ? 0.7 : 0.35)

        // The workspace this monitor shows sits on a pill in the theme's
        // accent; the rest step back by opacity.
        Rectangle {
          // Even padding around what the pill holds: the glyph painted in the
          // middle of its slot, and the app icons after it.
          readonly property real pad: Style.space(5)
          readonly property real glyphSize: Style.bar.iconSize
          readonly property real glyphStart: (numberButton.width - glyphSize) / 2 - pad
          readonly property real contentEnd: cell.apps.length > 0
            ? cell.width - Style.space(6) + pad
            : numberButton.width - glyphStart
          readonly property real contentHeight: cell.apps.length > 0 ? Math.max(cell.iconSize, glyphSize) : glyphSize

          visible: cell.shown
          x: root.vertical ? pad / 2 : glyphStart
          y: root.vertical ? 0 : (cell.height - height) / 2
          width: root.vertical ? cell.width - pad : contentEnd - glyphStart
          height: root.vertical ? cell.height : Math.min(cell.height - Style.space(2), contentHeight + Style.space(3) * 2)
          radius: Math.min(width, height) / 2
          color: Commons.Color.accent
          border.width: 1
          border.color: Qt.alpha(Qt.lighter(Commons.Color.accent, 1.8), 0.6)
        }

        GridLayout {
          id: cellLayout
          anchors.fill: parent
          columns: root.vertical ? 1 : cell.apps.length + 1
          columnSpacing: Style.space(2)
          rowSpacing: Style.space(2)

          WidgetButton {
            id: numberButton
            bar: root.bar
            text: cell.shown ? root.numberGlyph(cell.slot, root.activeMode) : (cell.slot === root.slots ? "0" : String(cell.slot))
            horizontalMargin: 6
            verticalPadding: 6
            fixedWidth: root.vertical ? root.barSize : Style.space(20)
            fixedHeight: cell.apps.length > 0 && root.vertical ? Style.space(20) : root.barSize
            onPressed: function() {
              if (cell.shown) root.cycleLayout()
              else root.focusWorkspace(cell.modelData)
            }
            onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }
          }

          Repeater {
            model: cell.apps

            Item {
              id: app
              required property var modelData
              required property int index

              Layout.alignment: Qt.AlignCenter
              Layout.rightMargin: !root.vertical && index === cell.apps.length - 1 ? Style.space(6) : 0
              Layout.bottomMargin: root.vertical && index === cell.apps.length - 1 ? Style.space(4) : 0
              Layout.preferredWidth: cell.iconSize
              Layout.preferredHeight: cell.iconSize

              Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                // Decode at physical pixels so icons stay sharp on HiDPI.
                sourceSize.width: Math.round(cell.iconSize * Screen.devicePixelRatio)
                sourceSize.height: Math.round(cell.iconSize * Screen.devicePixelRatio)
                source: app.modelData.source
              }

              // The profile's picture on the icon's corner, ringed in what is
              // behind it so the two read as separate shapes.
              Rectangle {
                readonly property real ring: 1
                readonly property real pictureSize: Math.round(cell.iconSize * 0.6)

                visible: app.modelData.badge !== ""
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.rightMargin: -Style.space(3)
                anchors.bottomMargin: -Style.space(3)
                width: pictureSize + ring * 2
                height: width
                radius: width / 2
                color: cell.shown ? Commons.Color.accent : Commons.Color.bar.background

                ClippingRectangle {
                  anchors.fill: parent
                  anchors.margins: parent.ring
                  radius: width / 2
                  color: "transparent"

                  Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    sourceSize.width: Math.round(parent.width * Screen.devicePixelRatio)
                    sourceSize.height: Math.round(parent.height * Screen.devicePixelRatio)
                    source: app.modelData.badge
                  }
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: if (root.bar) root.bar.showTooltip(parent, parent.modelData.name)
                onExited: if (root.bar) root.bar.hideTooltip(parent)
                onClicked: if (!cell.shown) root.focusWorkspace(cell.modelData)
                onWheel: function(wheel) { root.scrollWorkspaces(wheel.angleDelta.y) }
              }
            }
          }
        }
      }
    }
  }
}
