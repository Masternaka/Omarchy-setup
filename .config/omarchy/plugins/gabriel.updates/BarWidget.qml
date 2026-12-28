import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "gabriel.updates"

  property var guard: null
  readonly property bool guardMissing: guard !== null && guard.active !== true
  readonly property bool systemPending: archCount > 0 || aurCount > 0
  readonly property string guardLabel: strings.t(guard === null ? "guardChecking"
    : guardMissing ? "guardMissing" : "guardReady")

  function refreshGuard() {
    if (ready && !guardProc.running) guardProc.running = true
  }

  onPopupOpenChanged: if (popupOpen) refreshGuard()

  Process {
    id: guardProc
    command: ["python3", Qt.resolvedUrl("guard_status.py").toString().replace(/^file:\/\//, "")]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try { root.guard = JSON.parse(text) || {} }
        catch (error) { root.guard = {} }
      }
    }
    onExited: function(code) { if (code !== 0) root.guard = {} }
  }

  property bool checking: false
  property bool popupOpen: false
  property bool preferencesOpen: false
  property var results: ({})
  property var previous: ({})
  property string failure: ""
  property string runningSources: ""
  property bool refreshPending: false
  property bool ready: false
  readonly property int minutes: Math.max(15, Math.min(1440, Number(setting("intervalMinutes", 120)) || 120))
  readonly property string sources: [
    setting("checkArch", true) ? "arch" : "",
    setting("checkAur", true) ? "aur" : "",
    setting("checkFlatpak", true) ? "flatpak" : ""
  ].filter(Boolean).join(" ")
  readonly property var archUpdates: results.arch?.items ?? []
  readonly property var aurUpdates: results.aur?.items ?? []
  readonly property var flatpakUpdates: results.flatpak?.items ?? []
  readonly property int archCount: results.arch?.total ?? 0
  readonly property int aurCount: results.aur?.total ?? 0
  readonly property int flatpakCount: results.flatpak?.total ?? 0
  readonly property int totalCount: archCount + aurCount + flatpakCount
  readonly property string scriptPath: Qt.resolvedUrl("check-updates.py").toString().replace(/^file:\/\//, "")
  readonly property string runScriptPath: Qt.resolvedUrl("run-updates.sh").toString().replace(/^file:\/\//, "")
  readonly property string statusText: checking ? strings.t("checking")
    : failure ? strings.t("error") + " · " + failure
    : totalCount ? strings.tn("pending", totalCount).arg(Commons.I18n.formatNumber(totalCount))
    : Object.values(results).some(r => r.items) ? strings.t("upToDate") : strings.t("disabled")

  readonly property bool newsEnabled: setting("showNews", true)
  readonly property int newsLimit: Math.max(1, Math.min(10, Number(setting("newsLimit", 5)) || 5))
  property var news: []
  property bool newsStale: false
  property bool confirming: false
  readonly property var readUrls: Array.isArray(setting("readUrls", [])) ? setting("readUrls", []) : []
  readonly property var filtered: newsEnabled ? news.filter(n => n.important || !setting("importantOnly", true)) : []
  readonly property var unread: filtered.filter(n => !readUrls.includes(n.url))
  readonly property var displayed: unread.concat(setting("hideRead", true) ? [] :
    filtered.filter(n => readUrls.includes(n.url))).slice(0, newsLimit)
  readonly property bool newsAlert: unread.some(n => n.important)
  readonly property bool warn: (archCount || aurCount) && setting("warnManual", true) && unread.some(n => n.manual)
  readonly property string newsLabel: strings.t("newsTitle") + " · " + unread.length

  function markRead(rows) {
    saveOption("readUrls", Array.from(new Set(rows.map(n => n.url).concat(readUrls))).slice(0, 80))
  }

  function checkNews() {
    if (!ready || !newsEnabled || newsProc.running) return
    newsProc.running = true
  }

  onNewsEnabledChanged: if (newsEnabled) Qt.callLater(root.checkNews)
  onUnreadChanged: confirming = false
  onPreferencesOpenChanged: confirming = false

  Process {
    id: newsProc
    command: ["python3", Qt.resolvedUrl("arch-news.py").toString().replace(/^file:\/\//, "")]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (!root.newsEnabled) return
        try {
          const data = JSON.parse(text)
          root.newsStale = data.stale
          root.news = data.items
          if (root.setting("notifyNews", true) && root.unread.some(n => n.fresh) && root.isPrimaryInstance())
            Quickshell.execDetached(["notify-send", "-a", "Omarchy", strings.t("newsTitle"), strings.t("newNews")])
        } catch (e) {
          root.newsStale = true
        }
      }
    }
  }

  visible: guardMissing || popupOpen || unread.length > 0 || !sources || totalCount > 0 || failure !== "" || !setting("hideWhenEmpty", true)
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function isPrimaryInstance() {
    const peers = bar && bar.moduleWidgets ? bar.moduleWidgets(moduleName) : []
    return !peers.length || peers[0] === root
  }

  function close() {
    confirming = false
    popupOpen = false
    preferencesOpen = false
  }

  function saveOption(key, value) {
    const entry = Object.assign({}, settings)
    entry[key] = value
    if (bar && bar.shell && bar.shell.updateEntryInline(moduleName, entry))
      settings = entry
  }

  function applyResult(rawText) {
    if (runningSources !== sources) return
    const names = {arch: "Arch", aur: "AUR", flatpak: "Flatpak"}
    const errors = []
    let data = {}
    try { data = JSON.parse(rawText) || {} } catch (e) {}
    const next = {}
    let changed = false
    for (const key of sources.split(" ")) {
      const row = data[key]
      if (row?.unavailable && key !== "arch") continue
      if (!Array.isArray(row?.items) || !Number.isInteger(row.total)) {
        errors.push(names[key])
        continue
      }
      next[key] = row
      const old = previous[key]
      if (row.total > 0 && (!old || row.total > old.total || row.items.some(item => !old.items.includes(item))))
        changed = true
      previous[key] = row
    }
    failure = errors.join(", ")
    results = next
    if (changed && setting("notify", false) && isPrimaryInstance()) {
      Quickshell.execDetached(["notify-send", "-a", "Omarchy", strings.t("title"),
        strings.tn("pending", totalCount).arg(Commons.I18n.formatNumber(totalCount))])
    }
  }

  function refresh() {
    refreshGuard()
    checkNews()
    if (!ready || !sources) return
    if (checkProc.running) {
      refreshPending = true
      return
    }
    checking = true
    runningSources = sources
    checkProc.command = ["python3", scriptPath].concat(sources.split(" "))
    checkProc.running = true
  }

  onSourcesChanged: {
    results = {}
    failure = ""
    Qt.callLater(root.refresh)
  }
  Component.onCompleted: {
    ready = true
    Qt.callLater(root.refresh)
  }

  function runUpdates() {
    if (!root.bar || root.totalCount === 0) return
    if (systemPending && (guardProc.running || guard?.active !== true)) return
    if (root.newsEnabled && newsProc.running && (archCount || aurCount)) return
    if (root.warn && !root.confirming) {
      root.confirming = true
      return
    }
    root.close()
    const args = []
    if (root.archCount > 0 || root.aurCount > 0) args.push("--system")
    if (root.flatpakCount > 0) args.push("--flatpak")
    const cmd = Commons.Util.shellQuote(root.runScriptPath) + " " + args.join(" ")
    root.bar.run("omarchy-launch-floating-terminal-with-presentation " + Commons.Util.shellQuote(cmd))
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  ShellIpc {
    target: "gabriel.updates"

    function news(): void {
      root.preferencesOpen = false
      root.popupOpen = true
    }

    function preferences(): void {
      root.preferencesOpen = true
      root.popupOpen = true
    }

    function refresh(): void {
      root.broadcast("refresh")
    }
  }

  Process {
    id: checkProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyResult(text)
    }
    onExited: function() {
      root.checking = false
      if (root.refreshPending || root.runningSources !== root.sources) {
        root.refreshPending = false
        Qt.callLater(root.refresh)
      }
    }
  }

  readonly property bool online: Networking.connectivity === NetworkConnectivity.Full
  onOnlineChanged: if (online && setting("refreshOnReconnect", true)) Qt.callLater(root.refresh)

  Timer {
    interval: root.minutes * 60000
    running: true
    repeat: true
    onTriggered: root.refresh()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.totalCount > 0 && root.setting("showCount", true)
      ? ("󰏕 " + Commons.I18n.formatNumber(root.totalCount))
      : "󰏕"
    dimmed: !root.guardMissing && !root.unread.length && root.totalCount === 0 && !root.failure
    active: root.guardMissing || root.newsAlert || !!root.failure || (root.totalCount > 0 && root.setting("colorByCount", false))
    activeColor: root.guardMissing ? Commons.Color.urgent : root.newsAlert ? Commons.Color.warning : root.failure || root.totalCount >= 50 ? Commons.Color.urgent
      : root.totalCount >= 10 ? Commons.Color.warning : Commons.Color.accent
    tooltipText: root.statusText + "\n" + root.guardLabel + (root.unread.length ? " · " + root.newsLabel : "")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.refresh()
      } else {
        if (root.popupOpen) root.close()
        else root.popupOpen = true
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(cardColumn.implicitHeight)

    Column {
      id: cardColumn
      width: parent.width
      spacing: Style.space(8)

      Row {
        width: parent.width
        spacing: Style.space(8)

        Column {
          width: parent.width - refreshBtn.implicitWidth - gear.implicitWidth - Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.preferencesOpen ? strings.t("preferences") : strings.t("title")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.statusText
            color: Commons.Color.popups.text
            opacity: 0.7
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Button {
          id: gear
          anchors.verticalCenter: parent.verticalCenter
          iconText: root.preferencesOpen ? "󰁍" : "󰒓"
          tooltipText: strings.t(root.preferencesOpen ? "title" : "preferences")
          onClicked: root.preferencesOpen = !root.preferencesOpen
        }

        Button {
          id: refreshBtn
          anchors.verticalCenter: parent.verticalCenter
          iconText: "󰑐"
          iconSpinning: root.checking
          tooltipText: strings.t("refresh")
          onClicked: root.refresh()
        }
      }

      Column {
        visible: !root.preferencesOpen
        width: parent.width
        spacing: Style.space(3)

        Row {
          width: parent.width
          spacing: Style.space(6)
          Text {
            width: parent.width - historyButton.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            text: root.guardLabel
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            color: root.guardMissing ? Commons.Color.urgent : Commons.Color.accent
          }
          Button {
            id: historyButton
            enabled: !!root.guard?.last && !root.guardMissing
            text: strings.t("guardHistory")
            fontSize: Style.font.caption
            onClicked: {
              root.close()
              const cmd = Commons.Util.shellQuote(root.runScriptPath) + " --guard-history"
              root.bar.run("omarchy-launch-floating-terminal-with-presentation " + Commons.Util.shellQuote(cmd))
            }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: root.guardMissing ? strings.t("guardWarning") : strings.t("guardHint")
          color: root.guardMissing ? Commons.Color.warning : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Text {
          readonly property var review: root.guard?.last
          visible: !!review
          width: parent.width
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: !review ? "" : strings.t("guardLast").arg(review.date).arg(review.package)
            .arg(strings.t(review.blocked ? "guardBlocked" : "guardAllowed"))
          color: review?.blocked ? Commons.Color.urgent : review?.risk === "modéré"
            ? Commons.Color.warning : Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
      }

      Flickable {
        visible: root.preferencesOpen
        width: parent.width
        height: Math.min(options.implicitHeight, Style.space(420))
        contentWidth: width
        contentHeight: options.implicitHeight
        clip: true

        Column {
          id: options
          width: parent.width

          Row {
            width: parent.width
            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - minus.width - plus.width
              textFormat: Text.PlainText
              text: strings.t("intervalMinutes") + "  " + root.minutes
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }
            Button {
              id: minus
              text: "−"
              enabled: root.minutes > 15
              onClicked: root.saveOption("intervalMinutes", Math.max(15, root.minutes - 15))
            }
            Button {
              id: plus
              text: "+"
              enabled: root.minutes < 1440
              onClicked: root.saveOption("intervalMinutes", Math.min(1440, root.minutes + 15))
            }
          }

          Row {
            width: parent.width
            Text {
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width - fewer.width - more.width
              textFormat: Text.PlainText
              text: strings.t("newsLimit") + "  " + root.newsLimit
              color: Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }
            Button {
              id: fewer
              text: "−"
              enabled: root.newsLimit > 1
              onClicked: root.saveOption("newsLimit", Math.max(1, root.newsLimit - 1))
            }
            Button {
              id: more
              text: "+"
              enabled: root.newsLimit < 10
              onClicked: root.saveOption("newsLimit", Math.min(10, root.newsLimit + 1))
            }
          }

          Repeater {
            model: ["checkArch", "checkAur", "checkFlatpak", "showCount", "hideWhenEmpty",
                    "notify", "colorByCount", "refreshOnReconnect",
                    "showNews", "importantOnly", "notifyNews", "hideRead", "warnManual"]
            Toggle {
              required property string modelData
              width: options.width
              height: Style.space(44)
              titleSize: Style.font.body
              label: strings.t(modelData)
              checked: root.setting(modelData, modelData !== "notify" && modelData !== "colorByCount")
              onClicked: root.saveOption(modelData, !checked)
            }
          }
        }
      }

      Column {
        visible: !root.preferencesOpen && root.newsEnabled && (root.displayed.length > 0 || root.newsStale)
        width: parent.width
        spacing: Style.space(5)

        Row {
          width: parent.width
          Text {
            width: parent.width - readButton.width
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.newsLabel
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            color: root.newsAlert ? Commons.Color.warning : Commons.Color.accent
          }
          Button {
            id: readButton
            visible: root.unread.length > 0
            text: strings.t("readAll")
            fontSize: Style.font.caption
            onClicked: root.markRead(root.unread)
          }
        }

        Text {
          visible: root.newsStale
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("stale")
          wrapMode: Text.Wrap
          color: Commons.Color.warning
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }

        Flickable {
          id: newsList
          width: parent.width
          height: Math.min(newsColumn.implicitHeight, Style.space(195))
          contentWidth: width
          contentHeight: newsColumn.implicitHeight
          clip: true
          Column {
            id: newsColumn
            width: parent.width
            spacing: Style.space(9)
            Repeater {
              model: root.displayed
              Column {
                required property var modelData
                width: newsColumn.width
                spacing: Style.space(2)
                opacity: root.readUrls.includes(modelData.url) ? 0.65 : 1
                Row {
                  width: parent.width
                  Text {
                    width: parent.width - mark.width
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: modelData.date + "  ·  " + strings.t(modelData.manual ? "manual" : modelData.important ? "important" : "newsTitle")
                    elide: Text.ElideRight
                    color: modelData.manual ? Commons.Color.urgent : Commons.Color.accent
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                  }
                  Button {
                    id: mark
                    visible: !root.readUrls.includes(modelData.url)
                    iconText: "󰄬"
                    verticalPadding: 0
                    tooltipText: strings.t("mark")
                    onClicked: root.markRead([modelData])
                  }
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: modelData.title + " ↗"
                  wrapMode: Text.Wrap
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.underline: linkArea.containsMouse
                  color: Commons.Color.popups.text
                  MouseArea {
                    id: linkArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      const article = modelData
                      if (Qt.openUrlExternally(article.url)) root.markRead([article])
                    }
                  }
                }
              }
            }
          }
        }
      }

      Text {
        visible: !root.preferencesOpen && Math.max(root.archCount, root.aurCount, root.flatpakCount) > 100
        textFormat: Text.PlainText
        text: strings.t("limited")
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }

      Rectangle {
        visible: !root.preferencesOpen && root.totalCount > 0
        width: parent.width
        height: 1
        color: Commons.Color.popups.border
        opacity: 0.4
      }

      Flickable {
        id: listView
        visible: !root.preferencesOpen && root.totalCount > 0
        width: parent.width
        height: Math.min(listColumn.implicitHeight, Style.space(root.displayed.length ? 155 : 260))
        contentWidth: width
        contentHeight: listColumn.implicitHeight
        clip: true

        Column {
          id: listColumn
          width: parent.width
          spacing: Style.space(8)

          // Arch section
          Column {
            visible: root.archCount > 0
            width: parent.width
            spacing: Style.space(3)

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: strings.t("sectionArch").arg(Commons.I18n.formatNumber(root.archCount))
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Repeater {
              model: root.archUpdates
              Text {
                required property string modelData
                width: listColumn.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: modelData
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }
          }

          // AUR section
          Column {
            visible: root.aurCount > 0
            width: parent.width
            spacing: Style.space(3)

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: strings.t("sectionAur").arg(Commons.I18n.formatNumber(root.aurCount))
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Repeater {
              model: root.aurUpdates
              Text {
                required property string modelData
                width: listColumn.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: modelData
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }
          }

          // Flatpak section
          Column {
            visible: root.flatpakCount > 0
            width: parent.width
            spacing: Style.space(3)

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: strings.t("sectionFlatpak").arg(Commons.I18n.formatNumber(root.flatpakCount))
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Repeater {
              model: root.flatpakUpdates
              Text {
                required property string modelData
                width: listColumn.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: modelData
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
              }
            }
          }
        }
      }

      Rectangle {
        visible: !root.preferencesOpen && root.totalCount > 0
        width: parent.width
        height: 1
        color: Commons.Color.popups.border
        opacity: 0.4
      }

      Text {
        visible: !root.preferencesOpen && root.warn && root.confirming
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        text: strings.t("warning")
        color: Commons.Color.warning
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Button {
        visible: !root.preferencesOpen && root.warn && root.confirming
        width: parent.width
        text: strings.t("cancel")
        onClicked: root.confirming = false
      }

      Button {
        visible: !root.preferencesOpen && root.totalCount > 0
        width: parent.width
        bordered: true
        iconText: "󰚰"
        enabled: !root.systemPending || (root.guard?.active === true && !guardProc.running
          && !(root.newsEnabled && newsProc.running))
        text: root.systemPending && (root.guardMissing || !root.guard || guardProc.running)
          ? strings.t(root.guardMissing ? "guardStopped" : "guardChecking")
          : !enabled ? strings.t("loadingNews") : root.confirming && root.warn ? strings.t("proceed")
          : strings.t(!root.flatpakCount ? "system" : (root.archCount || root.aurCount) ? "updateAll" : "flatpakOnly")
        onClicked: root.runUpdates()
      }
    }
  }
}
