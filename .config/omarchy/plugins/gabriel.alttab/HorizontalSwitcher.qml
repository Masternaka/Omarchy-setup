import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

Item {
  id: root
  property var shell: null
  property var manifest: null
  property var recent: []
  property var windows: []
  property int selected: 0
  property bool opened: false
  property bool pinned: false
  property bool dragging: false
  property var displayScreen: null
  property var blocks: ({})
  property var movedOverrides: ({})
  readonly property int slotsPerMonitor: 10
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitors/workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  function sortedMonitors() {
    var list = (Hyprland.monitors?.values || []).slice()
    list.sort(function(a, b) {
      if ((a.x || 0) !== (b.x || 0)) return (a.x || 0) - (b.x || 0)
      return String(a.name || "").localeCompare(String(b.name || ""))
    })
    return list
  }

  function blockForMonitor(mon) {
    if (!mon) return 0
    if (root.blocks[mon.name] !== undefined && !isNaN(root.blocks[mon.name])) return root.blocks[mon.name]
    var activeId = mon.activeWorkspace?.id || 0
    if (activeId > 0) return Math.floor((activeId - 1) / root.slotsPerMonitor)
    return 0
  }

  function displayOffsetForMonitor(mon, monitors) {
    if (!mon) return 0
    var hasDP1 = monitors.some(function(m) { return m.name === "DP-1" })
    if (mon.name === "HDMI-A-2" && hasDP1) return 5
    return 0
  }

  function workspaceLabelForId(wsId, wsName) {
    if (wsName === "special:minimized") return strings.t("minimized")
    if (!(wsId > 0)) return wsName ? String(wsName) : "—"
    var monitors = sortedMonitors()
    var blk = Math.floor((wsId - 1) / root.slotsPerMonitor)
    var slot = ((wsId - 1) % root.slotsPerMonitor) + 1
    for (var i = 0; i < monitors.length; i++) {
      if (blockForMonitor(monitors[i]) === blk) {
        return String(slot + displayOffsetForMonitor(monitors[i], monitors))
      }
    }
    return String(slot)
  }

  function windowAddress(win) {
    if (!win) return ""
    var address = String(win.address || "").replace(/^0x/, "")
    return /^[0-9a-f]+$/i.test(address) ? address : ""
  }

  function windowWorkspaceId(win) {
    var addr = windowAddress(win)
    if (addr && root.movedOverrides[addr] !== undefined) return root.movedOverrides[addr].wsId
    return win?.workspace?.id || 0
  }

  function windowWorkspaceLabel(win) {
    var addr = windowAddress(win)
    if (addr && root.movedOverrides[addr] !== undefined) {
      return workspaceLabelForId(root.movedOverrides[addr].wsId, "")
    }
    return workspaceLabelForId(win?.workspace?.id || 0, win?.workspace?.name || "")
  }

  function monitorTargets() {
    var monitors = sortedMonitors()
    var result = []
    for (var i = 0; i < monitors.length; i++) {
      var mon = monitors[i]
      var blk = blockForMonitor(mon)
      var offset = displayOffsetForMonitor(mon, monitors)
      var activeId = mon.activeWorkspace?.id || (blk * root.slotsPerMonitor + 1)
      var slots = []
      for (var s = 1; s <= 5; s++) {
        var hyprId = blk * root.slotsPerMonitor + s
        slots.push({
          hyprId: hyprId,
          label: String(s + offset),
          monitorName: mon.name,
          isActive: activeId === hyprId
        })
      }
      result.push({
        name: mon.name,
        activeId: activeId,
        slots: slots
      })
    }
    return result
  }

  function moveWindow(win, hyprId, monitorName) {
    var addr = windowAddress(win)
    if (!addr || !(hyprId > 0)) return
    var safeMon = /^[a-zA-Z0-9._-]+$/.test(String(monitorName || "")) ? String(monitorName) : ""
    var target = 'window = "address:0x' + addr + '"'
    Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + Number(hyprId) + '", follow = false, ' + target + ' })')
    if (safeMon !== "") {
      var existing = (Hyprland.workspaces?.values || []).find(function(w) { return w.id === hyprId })
      if (!existing || existing.monitor?.name !== safeMon) {
        Hyprland.dispatch('hl.dsp.workspace.move({ workspace = "' + Number(hyprId) + '", monitor = "' + safeMon + '" })')
      }
    }
    var nextOverrides = Object.assign({}, root.movedOverrides)
    nextOverrides[addr] = { wsId: Number(hyprId), monitorName: safeMon }
    root.movedOverrides = nextOverrides
    root.pinned = true
    timeout.restart()
  }

  function moveSelectedToDisplayNumber(displayNum) {
    var win = root.windows[root.selected]
    if (!win) return
    var targets = monitorTargets()
    for (var i = 0; i < targets.length; i++) {
      for (var j = 0; j < targets[i].slots.length; j++) {
        if (Number(targets[i].slots[j].label) === displayNum) {
          moveWindow(win, targets[i].slots[j].hyprId, targets[i].slots[j].monitorName)
          return
        }
      }
    }
  }

  function moveSelectedToNextMonitor() {
    var win = root.windows[root.selected]
    if (!win) return
    var targets = monitorTargets()
    if (targets.length < 2) return
    var curWsId = windowWorkspaceId(win)
    var curIdx = -1
    for (var i = 0; i < targets.length; i++) {
      var mon = sortedMonitors()[i]
      if (mon && blockForMonitor(mon) === Math.floor((curWsId - 1) / root.slotsPerMonitor)) {
        curIdx = i
        break
      }
    }
    var nextTarget = targets[(curIdx + 1) % targets.length]
    moveWindow(win, nextTarget.activeId, nextTarget.name)
  }

  Connections {
    target: ToplevelManager
    function onActiveToplevelChanged() {
      const w = ToplevelManager.activeToplevel
      if (w) root.recent = [w].concat(root.recent.filter(t => t && t !== w))
    }
  }

  function step(direction) {
    if (!opened) {
      const active = ToplevelManager.activeToplevel
      const order = [active].concat(recent)
      function rank(t) {
        const i = order.indexOf(t.wayland)
        const history = t.lastIpcObject?.focusHistoryID
        return i >= 0 ? i : order.length + (history >= 0 ? history : 99999)
      }
      windows = Hyprland.toplevels.values.filter(t => t.wayland && !t.wayland.parent)
        .sort((a,b) => rank(a) - rank(b))
      if (!windows.length) return
      displayScreen = Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) || Quickshell.screens[0]
      selected = windows[0].wayland === active ? 0 : (direction > 0 ? -1 : 0)
      pinned = false
      dragging = false
      movedOverrides = ({})
    }
    selected = (selected + direction + windows.length) % windows.length
    opened = true
    timeout.restart()
  }

  function finish(accept) {
    if (!opened) return
    const t = windows[selected]
    opened = false
    pinned = false
    dragging = false
    movedOverrides = ({})
    timeout.stop()
    windows = []
    if (!accept || !t?.wayland) return
    const address = windowAddress(t)
    if (!address) { t.wayland.activate(); return }
    const target = 'window = "address:0x' + address + '"'
    if (t.workspace?.name === "special:minimized") {
      const ws = Hyprland.focusedMonitor?.activeWorkspace?.id
      if (!(ws > 0)) return
      Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + Number(ws) + '", ' + target + ' })')
    }
    Hyprland.dispatch('hl.dsp.focus({ ' + target + ' })')
    Hyprland.dispatch('hl.dsp.window.alter_zorder({ mode = "top", ' + target + ' })')
  }

  function onAltReleased() {
    if (!root.pinned && !root.dragging) root.finish(true)
  }

  Timer { id: timeout; interval: 20000; onTriggered: root.finish(false) }
  GlobalShortcut { appid: "gabriel.alttab"; name: "next"; onPressed: root.step(1) }
  GlobalShortcut { appid: "gabriel.alttab"; name: "prev"; onPressed: root.step(-1) }
  GlobalShortcut { appid: "gabriel.alttab"; name: "accept"; onPressed: root.onAltReleased(); onReleased: root.onAltReleased() }

  component Label: Text {
    textFormat: Text.PlainText
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    color: Commons.Color.popups.text
    elide: Text.ElideRight
    maximumLineCount: 1
  }

  PanelWindow {
    id: panel
    visible: root.opened
    screen: root.displayScreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "gabriel-alttab"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    readonly property int tileWidth: Math.min(Style.space(262), (screen?.width || 800) - Style.space(64))
    readonly property int capacity: Math.max(1, Math.floor(((screen?.width || 800) - Style.space(64)) / tileWidth))
    readonly property int listWidth: Math.min(capacity, Math.max(1, root.windows.length)) * tileWidth + Style.space(24)
    implicitWidth: Math.max(listWidth, targetBar.implicitWidth + Style.space(48))
    implicitHeight: list.height + targetBar.implicitHeight + Style.space(116)
    Rectangle {
      id: panelRect
      anchors.fill: parent
      color: Commons.Color.popups.background
      border.color: Commons.Color.popups.border
      border.width: Style.space(2)
      radius: Style.space(12)
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true
      focus: true
      Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { root.finish(false); return }
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.finish(true); return }
        if (Util.readingKey(event) === Qt.Key_Right || event.key === Qt.Key_Down) { root.step(1); return }
        if (Util.readingKey(event) === Qt.Key_Left || event.key === Qt.Key_Up) { root.step(-1); return }
        if (event.key === Qt.Key_M) { root.moveSelectedToNextMonitor(); return }
        if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
          root.moveSelectedToDisplayNumber(event.key - Qt.Key_0)
          return
        }
        if (event.key === Qt.Key_0) {
          root.moveSelectedToDisplayNumber(10)
          return
        }
      }
      Keys.onReleased: event => {
        if (event.key === Qt.Key_Alt && !event.isAutoRepeat) root.onAltReleased()
      }
      Label {
        x: Style.space(24); y: Style.space(14)
        font.bold: true
        text: strings.t("title")
      }
      ListView {
        id: list
        x: Style.space(12); y: Style.space(46)
        width: parent.width - 2*x
        orientation: ListView.Horizontal
        height: Style.space(202)
        cacheBuffer: 0
        clip: true
        model: root.windows
        currentIndex: root.selected
        highlightMoveDuration: 0
        delegate: Rectangle {
          id: tile
          required property var modelData
          required property int index
          readonly property var win: modelData?.wayland
          readonly property var entry: win ? DesktopEntries.heuristicLookup(win.appId) : null
          readonly property bool chosen: index === root.selected
          readonly property string appName: entry?.name || win?.appId || "—"
          readonly property string iconPath: Quickshell.iconPath(entry?.icon || "application-x-executable", "application-x-executable")
          width: panel.tileWidth
          height: list.height
          radius: Style.space(7)
          color: chosen ? Commons.Color.popups.text : "transparent"
          opacity: (root.dragging && dragProxy.winData === modelData) ? 0.45 : 1.0
          Rectangle {
            id: previewFrame
            anchors.horizontalCenter: parent.horizontalCenter
            y: Style.space(9)
            width: parent.width - Style.space(20)
            height: Style.space(134)
            color: "#44000000"
            clip: true
            ScreencopyView {
              id: preview
              anchors.centerIn: parent
              constraintSize: Qt.size(parent.width, parent.height)
              captureSource: root.opened && tile.win ? tile.win : null
              paintCursor: false
              live: true
            }
            Image {
              anchors.centerIn: parent
              visible: !preview.hasContent
              width: Style.space(48); height: width
              source: appIcon.source
            }
            Rectangle {
              anchors.top: parent.top
              anchors.right: parent.right
              anchors.margins: Style.space(6)
              height: Style.space(20)
              width: Math.max(Style.space(22), wsBadgeText.implicitWidth + Style.space(10))
              radius: Style.space(5)
              color: Commons.Color.popups.background
              border.color: Commons.Color.popups.border
              border.width: 1
              opacity: 0.92
              Label {
                id: wsBadgeText
                anchors.centerIn: parent
                font.pixelSize: Style.font.small
                font.bold: true
                text: root.windowWorkspaceLabel(tile.modelData)
              }
            }
          }
          Image {
            id: appIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Style.space(59) - height) / 2
            width: Style.space(30); height: width
            source: tile.iconPath
          }
          Column {
            anchors.left: parent.left
            anchors.leftMargin: Style.space(54)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(12)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Style.space(59) - height) / 2
            Label {
              width: parent.width
              font.bold: true
              color: tile.chosen ? Commons.Color.popups.background : Commons.Color.popups.text
              text: tile.appName
            }
            Label {
              width: parent.width
              opacity: 0.78
              color: tile.chosen ? Commons.Color.popups.background : Commons.Color.popups.text
              text: tile.win?.title || ""
            }
          }
          MouseArea {
            id: tileMouse
            anchors.fill: parent
            property real pressX: 0
            property real pressY: 0
            onPressed: mouse => {
              pressX = mouse.x
              pressY = mouse.y
              root.selected = tile.index
              timeout.restart()
            }
            onPositionChanged: mouse => {
              if (!pressed) return
              if (!root.dragging) {
                var dx = mouse.x - pressX
                var dy = mouse.y - pressY
                if (dx * dx + dy * dy < 64) return
                root.dragging = true
                root.pinned = true
                dragProxy.winData = tile.modelData
                dragProxy.appName = tile.appName
                dragProxy.iconSource = tile.iconPath
              }
              var pos = tileMouse.mapToItem(panelRect, mouse.x, mouse.y)
              dragProxy.x = pos.x - dragProxy.width / 2
              dragProxy.y = pos.y - dragProxy.height / 2
            }
            onReleased: {
              if (root.dragging) {
                dragProxy.Drag.drop()
                root.dragging = false
                dragProxy.winData = null
              } else {
                root.selected = tile.index
                root.finish(true)
              }
            }
            onCanceled: {
              if (root.dragging) {
                root.dragging = false
                dragProxy.winData = null
              }
            }
          }
        }
      }

      Row {
        id: targetBar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: list.bottom
        anchors.topMargin: Style.space(12)
        spacing: Style.space(16)

        Repeater {
          model: root.opened ? root.monitorTargets() : []
          delegate: Row {
            id: monGroup
            required property var modelData
            spacing: Style.space(6)

            Rectangle {
              id: monPill
              height: Style.space(28)
              width: monLabel.implicitWidth + Style.space(14)
              radius: Style.space(6)
              color: monDrop.containsDrag ? Commons.Color.popups.text : "transparent"
              border.color: Commons.Color.popups.border
              border.width: 1
              Label {
                id: monLabel
                anchors.centerIn: parent
                font.pixelSize: Style.font.small
                font.bold: true
                color: monDrop.containsDrag ? Commons.Color.popups.background : Commons.Color.popups.text
                opacity: monDrop.containsDrag ? 1.0 : 0.85
                text: monGroup.modelData.name
              }
              DropArea {
                id: monDrop
                anchors.fill: parent
                onDropped: drop => {
                  if (drop.source?.winData) {
                    root.moveWindow(drop.source.winData, monGroup.modelData.activeId, monGroup.modelData.name)
                  }
                }
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  var win = root.windows[root.selected]
                  if (win) root.moveWindow(win, monGroup.modelData.activeId, monGroup.modelData.name)
                }
              }
            }

            Repeater {
              model: monGroup.modelData.slots
              delegate: Rectangle {
                id: wsPill
                required property var modelData
                readonly property bool isCurrentWinWs: {
                  var win = root.windows[root.selected]
                  return win ? root.windowWorkspaceId(win) === modelData.hyprId : false
                }
                readonly property bool highlighted: wsDrop.containsDrag || wsMouse.containsMouse
                height: Style.space(28)
                width: Math.max(Style.space(28), wsPillLabel.implicitWidth + Style.space(12))
                radius: Style.space(6)
                color: highlighted ? Commons.Color.popups.text
                     : (isCurrentWinWs ? "#33ffffff" : "transparent")
                border.color: (isCurrentWinWs || modelData.isActive) ? Commons.Color.popups.text : Commons.Color.popups.border
                border.width: isCurrentWinWs ? Style.space(2) : 1
                Label {
                  id: wsPillLabel
                  anchors.centerIn: parent
                  font.pixelSize: Style.font.small
                  font.bold: isCurrentWinWs || modelData.isActive || wsPill.highlighted
                  color: wsPill.highlighted ? Commons.Color.popups.background : Commons.Color.popups.text
                  text: wsPill.modelData.label
                }
                DropArea {
                  id: wsDrop
                  anchors.fill: parent
                  onDropped: drop => {
                    if (drop.source?.winData) {
                      root.moveWindow(drop.source.winData, wsPill.modelData.hyprId, wsPill.modelData.monitorName)
                    }
                  }
                }
                MouseArea {
                  id: wsMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var win = root.windows[root.selected]
                    if (win) root.moveWindow(win, wsPill.modelData.hyprId, wsPill.modelData.monitorName)
                  }
                }
              }
            }
          }
        }
      }

      Label {
        width: parent.width - Style.space(24)
        horizontalAlignment: Text.AlignHCenter
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.space(14)
        opacity: 0.8
        text: root.pinned ? strings.t("hintPinned") : strings.t("hint")
      }

      Rectangle {
        id: dragProxy
        property var winData: null
        property string appName: ""
        property string iconSource: ""
        visible: root.dragging
        z: 100
        width: Math.min(Style.space(200), proxyRow.implicitWidth + Style.space(20))
        height: Style.space(38)
        radius: Style.space(8)
        color: Commons.Color.popups.text
        border.color: Commons.Color.popups.border
        border.width: 1
        opacity: 0.94
        Drag.active: root.dragging
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2
        Row {
          id: proxyRow
          anchors.centerIn: parent
          spacing: Style.space(8)
          Image {
            width: Style.space(20); height: width
            anchors.verticalCenter: parent.verticalCenter
            source: dragProxy.iconSource
          }
          Label {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Style.space(148))
            font.bold: true
            color: Commons.Color.popups.background
            text: dragProxy.appName
          }
        }
      }
    }
  }
}
