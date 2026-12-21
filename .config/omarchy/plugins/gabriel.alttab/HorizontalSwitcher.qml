import QtQuick
import Quickshell
import Quickshell.Hyprland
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
  property var displayScreen: null
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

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
    }
    selected = (selected + direction + windows.length) % windows.length
    opened = true
    timeout.restart()
  }

  function finish(accept) {
    if (!opened) return
    const t = windows[selected]
    opened = false
    timeout.stop()
    windows = []
    if (!accept || !t?.wayland) return
    const address = String(t.address).replace(/^0x/, "")
    if (!/^[0-9a-f]+$/i.test(address)) { t.wayland.activate(); return }
    const target = 'window = "address:0x' + address + '"'
    if (t.workspace?.name === "special:minimized") {
      const ws = Hyprland.focusedMonitor?.activeWorkspace?.id
      if (!(ws > 0)) return
      Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + Number(ws) + '", ' + target + ' })')
    }
    Hyprland.dispatch('hl.dsp.focus({ ' + target + ' })')
    Hyprland.dispatch('hl.dsp.window.alter_zorder({ mode = "top", ' + target + ' })')
  }

  Timer { id: timeout; interval: 20000; onTriggered: root.finish(false) }
  GlobalShortcut { appid: "gabriel.alttab"; name: "next"; onPressed: root.step(1) }
  GlobalShortcut { appid: "gabriel.alttab"; name: "prev"; onPressed: root.step(-1) }
  GlobalShortcut { appid: "gabriel.alttab"; name: "accept"; onPressed: root.finish(true); onReleased: root.finish(true) }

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
    implicitWidth: Math.min(capacity, Math.max(1, root.windows.length)) * tileWidth + Style.space(24)
    implicitHeight: list.height + Style.space(94)
    Rectangle {
      anchors.fill: parent
      color: Commons.Color.popups.background
      border.color: Commons.Color.popups.border
      border.width: Style.space(2)
      radius: Style.space(12)
      LayoutMirroring.enabled: Commons.I18n.rightToLeft
      LayoutMirroring.childrenInherit: true
      focus: true
      Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) root.finish(false)
        if (event.key === Qt.Key_Return) root.finish(true)
        if (Util.readingKey(event) === Qt.Key_Right || event.key === Qt.Key_Down) root.step(1)
        if (Util.readingKey(event) === Qt.Key_Left || event.key === Qt.Key_Up) root.step(-1)
      }
      Keys.onReleased: event => {
        if (event.key === Qt.Key_Alt && !event.isAutoRepeat) root.finish(true)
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
          width: panel.tileWidth
          height: list.height
          radius: Style.space(7)
          color: chosen ? Commons.Color.popups.text : "transparent"
          Rectangle {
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
          }
          Image {
            id: appIcon
            anchors.left: parent.left
            anchors.leftMargin: Style.space(12)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (Style.space(59) - height) / 2
            width: Style.space(30); height: width
            source: Quickshell.iconPath(parent.entry?.icon || "application-x-executable", "application-x-executable")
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
              text: tile.entry?.name || tile.win?.appId || "—"
            }
            Label {
              width: parent.width
              opacity: 0.78
              color: tile.chosen ? Commons.Color.popups.background : Commons.Color.popups.text
              text: tile.win?.title || ""
            }
          }
          MouseArea {
            anchors.fill: parent
            onClicked: { root.selected = parent.index; root.finish(true) }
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
        text: strings.t("hint")
      }
    }
  }
}
