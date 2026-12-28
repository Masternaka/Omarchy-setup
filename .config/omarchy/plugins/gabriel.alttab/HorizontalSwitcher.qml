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

  function windowsOnWorkspace(hyprId, winList, overrides) {
    var out = []
    var list = winList || []
    for (var i = 0; i < list.length; i++) {
      var w = list[i]
      var addr = windowAddress(w)
      var wsId = (addr && overrides && overrides[addr] !== undefined)
        ? overrides[addr].wsId
        : (w?.workspace?.id || 0)
      if (wsId === hyprId) out.push(w)
    }
    return out
  }

  function appIconForWindow(winData) {
    var w = winData?.wayland
    var entry = w ? DesktopEntries.heuristicLookup(w.appId) : null
    return Quickshell.iconPath(entry?.icon || "application-x-executable", "application-x-executable")
  }

  function appNameForWindow(winData) {
    var w = winData?.wayland
    var entry = w ? DesktopEntries.heuristicLookup(w.appId) : null
    return entry?.name || w?.appId || "—"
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

    readonly property int maxPanelWidth: (screen?.width || 1280) - Style.space(64)
    readonly property int monitorCount: Math.max(1, root.sortedMonitors().length)
    readonly property int totalWsSlots: monitorCount * 5
    readonly property int wsCardWidth: Math.max(
      Style.space(76),
      Math.min(
        Style.space(124),
        Math.floor((maxPanelWidth - Style.space(48) - (monitorCount - 1) * Style.space(14) - monitorCount * Style.space(20) - (totalWsSlots - monitorCount) * Style.space(8)) / Math.max(1, totalWsSlots))
      )
    )
    readonly property int wsCardHeight: Math.round(wsCardWidth * 0.62)

    readonly property int tileWidth: Math.min(Style.space(172), maxPanelWidth - Style.space(24))
    readonly property int capacity: Math.max(1, Math.floor((maxPanelWidth - Style.space(24)) / tileWidth))
    readonly property int listWidth: Math.min(capacity, Math.max(1, root.windows.length)) * tileWidth + Style.space(24)

    implicitWidth: Math.min(maxPanelWidth, Math.max(listWidth, workspaceBar.implicitWidth + Style.space(48)))
    implicitHeight: Style.space(14) + headerLabel.implicitHeight + Style.space(12) + workspaceBar.implicitHeight + Style.space(14) + Style.space(1) + Style.space(12) + list.height + Style.space(12) + hintLabel.implicitHeight + Style.space(14)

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
        id: headerLabel
        anchors.left: parent.left
        anchors.leftMargin: Style.space(24)
        anchors.top: parent.top
        anchors.topMargin: Style.space(14)
        font.bold: true
        text: strings.t("title")
      }

      Row {
        id: workspaceBar
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: headerLabel.bottom
        anchors.topMargin: Style.space(12)
        spacing: Style.space(14)

        Repeater {
          model: root.opened ? root.monitorTargets() : []
          delegate: Rectangle {
            id: monBox
            required property var modelData
            implicitWidth: monColumn.implicitWidth + Style.space(16)
            implicitHeight: monColumn.implicitHeight + Style.space(14)
            radius: Style.space(9)
            color: monDrop.containsDrag ? "#26ffffff" : "#14ffffff"
            border.color: monDrop.containsDrag ? Commons.Color.popups.text : Commons.Color.popups.border
            border.width: monDrop.containsDrag ? Style.space(2) : 1

            Column {
              id: monColumn
              anchors.centerIn: parent
              spacing: Style.space(6)

              Item {
                id: monHeader
                width: wsRow.implicitWidth
                height: monHeaderLabel.implicitHeight + Style.space(2)

                Label {
                  id: monHeaderLabel
                  anchors.left: parent.left
                  anchors.verticalCenter: parent.verticalCenter
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                  opacity: monDrop.containsDrag ? 1.0 : 0.72
                  text: monBox.modelData.name
                }

                DropArea {
                  id: monDrop
                  anchors.fill: parent
                  onDropped: drop => {
                    if (drop.source?.winData) {
                      root.moveWindow(drop.source.winData, monBox.modelData.activeId, monBox.modelData.name)
                    }
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var win = root.windows[root.selected]
                    if (win) root.moveWindow(win, monBox.modelData.activeId, monBox.modelData.name)
                  }
                }
              }

              Row {
                id: wsRow
                spacing: Style.space(8)

                Repeater {
                  model: monBox.modelData.slots
                  delegate: Rectangle {
                    id: wsCard
                    required property var modelData
                    readonly property var wsWindows: root.windowsOnWorkspace(modelData.hyprId, root.windows, root.movedOverrides)
                    readonly property bool isCurrentWinWs: {
                      var win = root.windows[root.selected]
                      return win ? root.windowWorkspaceId(win) === modelData.hyprId : false
                    }
                    readonly property bool dropHover: wsDrop.containsDrag
                    readonly property bool hovered: wsMouse.containsMouse

                    width: panel.wsCardWidth
                    height: panel.wsCardHeight
                    radius: Style.space(7)
                    color: dropHover ? Commons.Color.popups.text
                         : (hovered ? "#30ffffff"
                         : (isCurrentWinWs ? "#24ffffff"
                         : (modelData.isActive ? "#1affffff" : "#26000000")))
                    border.color: (dropHover || isCurrentWinWs || modelData.isActive)
                                ? Commons.Color.popups.text
                                : Commons.Color.popups.border
                    border.width: (dropHover || isCurrentWinWs) ? Style.space(2) : 1
                    scale: dropHover ? 1.05 : 1.0

                    Behavior on scale {
                      NumberAnimation {
                        duration: Style.duration(140)
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Style.easeOut
                      }
                    }

                    // Workspace number badge (top-left)
                    Rectangle {
                      id: wsNumBadge
                      anchors.top: parent.top
                      anchors.left: parent.left
                      anchors.margins: Style.space(4)
                      height: Style.space(17)
                      width: Math.max(Style.space(18), wsNumText.implicitWidth + Style.space(8))
                      radius: Style.space(4)
                      color: wsCard.dropHover
                           ? Commons.Color.popups.background
                           : (wsCard.modelData.isActive ? Commons.Color.popups.text : "#66000000")

                      Label {
                        id: wsNumText
                        anchors.centerIn: parent
                        font.pixelSize: Style.font.caption
                        font.bold: true
                        color: wsCard.dropHover
                             ? Commons.Color.popups.text
                             : (wsCard.modelData.isActive ? Commons.Color.popups.background : Commons.Color.popups.text)
                        text: wsCard.modelData.label
                      }
                    }

                    // Mini representation of windows currently on this workspace
                    Flow {
                      anchors.left: parent.left
                      anchors.right: parent.right
                      anchors.bottom: parent.bottom
                      anchors.top: wsNumBadge.bottom
                      anchors.leftMargin: Style.space(5)
                      anchors.rightMargin: Style.space(5)
                      anchors.topMargin: Style.space(3)
                      anchors.bottomMargin: Style.space(5)
                      spacing: Style.space(4)
                      clip: true

                      Repeater {
                        model: wsCard.wsWindows.slice(0, 4)
                        delegate: Rectangle {
                          required property var modelData
                          readonly property bool isSelectedWin: root.windows[root.selected] === modelData
                          readonly property int miniCount: Math.min(4, wsCard.wsWindows.length)
                          width: miniCount <= 1
                               ? (wsCard.width - Style.space(10))
                               : Math.floor((wsCard.width - Style.space(14)) / 2)
                          height: miniCount <= 2
                                ? (wsCard.height - wsNumBadge.height - Style.space(12))
                                : Math.floor((wsCard.height - wsNumBadge.height - Style.space(16)) / 2)
                          radius: Style.space(4)
                          color: wsCard.dropHover
                               ? "#33000000"
                               : (isSelectedWin ? "#44ffffff" : "#40000000")
                          border.color: isSelectedWin
                                      ? (wsCard.dropHover ? Commons.Color.popups.background : Commons.Color.popups.text)
                                      : Commons.Color.popups.border
                          border.width: 1

                          Image {
                            anchors.centerIn: parent
                            width: Math.min(Style.space(18), Math.min(parent.width, parent.height) - Style.space(4))
                            height: width
                            source: root.appIconForWindow(modelData)
                            smooth: true
                          }
                        }
                      }
                    }

                    // Overflow badge when a workspace has more than 4 windows
                    Rectangle {
                      visible: wsCard.wsWindows.length > 4
                      anchors.top: parent.top
                      anchors.right: parent.right
                      anchors.margins: Style.space(4)
                      height: Style.space(16)
                      width: overflowLabel.implicitWidth + Style.space(6)
                      radius: Style.space(4)
                      color: wsCard.dropHover ? Commons.Color.popups.background : "#88000000"

                      Label {
                        id: overflowLabel
                        anchors.centerIn: parent
                        font.pixelSize: Style.font.caption
                        font.bold: true
                        color: Commons.Color.popups.text
                        text: "+" + String(wsCard.wsWindows.length - 4)
                      }
                    }

                    DropArea {
                      id: wsDrop
                      anchors.fill: parent
                      onDropped: drop => {
                        if (drop.source?.winData) {
                          root.moveWindow(drop.source.winData, wsCard.modelData.hyprId, wsCard.modelData.monitorName)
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
                        if (win) root.moveWindow(win, wsCard.modelData.hyprId, wsCard.modelData.monitorName)
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }

      Rectangle {
        id: separator
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Style.space(20)
        anchors.rightMargin: Style.space(20)
        anchors.top: workspaceBar.bottom
        anchors.topMargin: Style.space(14)
        height: Style.space(1)
        color: Commons.Color.popups.border
        opacity: 0.45
      }

      ListView {
        id: list
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: separator.bottom
        anchors.topMargin: Style.space(12)
        width: Math.min(parent.width - Style.space(24), Math.max(1, root.windows.length) * panel.tileWidth)
        orientation: ListView.Horizontal
        height: Style.space(138)
        interactive: !root.dragging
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
          color: chosen ? Commons.Color.popups.text : (tileMouse.containsMouse ? "#1affffff" : "transparent")
          opacity: (root.dragging && dragProxy.winData === modelData) ? 0.35 : 1.0

          Rectangle {
            id: previewFrame
            anchors.horizontalCenter: parent.horizontalCenter
            y: Style.space(7)
            width: parent.width - Style.space(14)
            height: Style.space(86)
            radius: Style.space(5)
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
              width: Style.space(34); height: width
              source: appIcon.source
            }

            Rectangle {
              anchors.top: parent.top
              anchors.right: parent.right
              anchors.margins: Style.space(4)
              height: Style.space(18)
              width: Math.max(Style.space(20), wsBadgeText.implicitWidth + Style.space(8))
              radius: Style.space(4)
              color: Commons.Color.popups.background
              border.color: Commons.Color.popups.border
              border.width: 1
              opacity: 0.92
              Label {
                id: wsBadgeText
                anchors.centerIn: parent
                font.pixelSize: Style.font.caption
                font.bold: true
                text: root.windowWorkspaceLabel(tile.modelData)
              }
            }
          }

          Image {
            id: appIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(9)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Style.space(42) - height) / 2
            width: Style.space(20); height: width
            source: tile.iconPath
          }

          Column {
            anchors.left: appIcon.right
            anchors.leftMargin: Style.space(7)
            anchors.right: parent.right
            anchors.rightMargin: Style.space(9)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Style.space(42) - height) / 2
            Label {
              width: parent.width
              font.pixelSize: Style.font.bodySmall
              font.bold: true
              color: tile.chosen ? Commons.Color.popups.background : Commons.Color.popups.text
              text: tile.appName
            }
            Label {
              width: parent.width
              font.pixelSize: Style.font.caption
              opacity: 0.78
              color: tile.chosen ? Commons.Color.popups.background : Commons.Color.popups.text
              text: tile.win?.title || ""
            }
          }

          MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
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
              var pos = tileMouse.mapToItem(panelRect, mouse.x, mouse.y)
              if (!root.dragging) {
                var dx = mouse.x - pressX
                var dy = mouse.y - pressY
                if (dx * dx + dy * dy < 36) return
                dragProxy.winData = tile.modelData
                dragProxy.appName = tile.appName
                dragProxy.iconSource = tile.iconPath
                dragProxy.x = pos.x - dragProxy.width / 2
                dragProxy.y = pos.y - dragProxy.height / 2
                root.dragging = true
                root.pinned = true
              } else {
                dragProxy.x = pos.x - dragProxy.width / 2
                dragProxy.y = pos.y - dragProxy.height / 2
              }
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

      Label {
        id: hintLabel
        width: parent.width - Style.space(24)
        horizontalAlignment: Text.AlignHCenter
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Style.space(14)
        opacity: 0.8
        text: root.pinned ? strings.t("hintPinned") : strings.t("hint")
      }

      // Floating miniature preview of the dragged application image
      Rectangle {
        id: dragProxy
        property var winData: null
        property string appName: ""
        property string iconSource: ""
        visible: root.dragging
        z: 100
        width: Style.space(148)
        height: Style.space(92)
        radius: Style.space(8)
        color: Commons.Color.popups.background
        border.color: Commons.Color.popups.text
        border.width: Style.space(2)
        opacity: 0.94
        clip: true
        Drag.active: root.dragging
        Drag.hotSpot.x: width / 2
        Drag.hotSpot.y: height / 2

        ScreencopyView {
          id: dragPreview
          anchors.centerIn: parent
          constraintSize: Qt.size(parent.width - Style.space(4), parent.height - Style.space(4))
          captureSource: root.dragging && dragProxy.winData?.wayland ? dragProxy.winData.wayland : null
          paintCursor: false
          live: true
        }

        Image {
          anchors.centerIn: parent
          visible: !dragPreview.hasContent
          width: Style.space(34); height: width
          source: dragProxy.iconSource
        }

        Rectangle {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          height: Style.space(24)
          color: Commons.Color.popups.text
          opacity: 0.92

          Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.space(6)
            anchors.rightMargin: Style.space(6)
            spacing: Style.space(5)

            Image {
              width: Style.space(14); height: width
              anchors.verticalCenter: parent.verticalCenter
              source: dragProxy.iconSource
            }

            Label {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - Style.space(20)
              font.pixelSize: Style.font.bodySmall
              font.bold: true
              color: Commons.Color.popups.background
              text: dragProxy.appName
            }
          }
        }
      }
    }
  }
}
