import QtQuick
import Quickshell.Io
import Quickshell.Networking
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "gabriel.ai-usage"

  property var providers: []
  property string updatedAt: ""
  property bool checking: false
  property bool refreshPending: false
  property bool popupOpen: false
  property bool prefsOpen: false
  property string prefsTab: "bar"
  // Immediate optimistic overrides so clicks in Preferences reflect with 0ms lag
  property var localOverrides: ({})

  readonly property string scriptPath: Qt.resolvedUrl("fetch-usage.py").toString().replace(/^file:\/\//, "")

  onSettingsChanged: {
    // Clear optimistic overrides asynchronously so bindings on settings finish cleanly
    Qt.callLater(function() { root.localOverrides = ({}) })
  }

  // Live customizable preferences (direct bindings avoid Qt6 JS-helper binding loop warnings)
  readonly property string barDisplay: String(localOverrides.barDisplay !== undefined ? localOverrides.barDisplay : root.setting("barDisplay", "Active"))
  readonly property string barMetric: String(localOverrides.barMetric !== undefined ? localOverrides.barMetric : root.setting("barMetric", "Both (5h & 7d)"))
  readonly property string barFormat: String(localOverrides.barFormat !== undefined ? localOverrides.barFormat : root.setting("barFormat", "Labeled"))
  readonly property bool popupOnClick: Boolean(localOverrides.popupOnClick !== undefined ? localOverrides.popupOnClick : root.setting("popupOnClick", true))
  readonly property string barIcon: String(localOverrides.barIcon !== undefined ? localOverrides.barIcon : root.setting("barIcon", "none"))
  readonly property bool showProviderLogos: Boolean(localOverrides.showProviderLogos !== undefined ? localOverrides.showProviderLogos : root.setting("showProviderLogos", true))
  readonly property bool showBarValues: Boolean(localOverrides.showBarValues !== undefined ? localOverrides.showBarValues : root.setting("showBarValues", true))
  readonly property string barLabelStyle: String(localOverrides.barLabelStyle !== undefined ? localOverrides.barLabelStyle : root.setting("barLabelStyle", "Short"))
  readonly property string barSeparator: String(localOverrides.barSeparator !== undefined ? localOverrides.barSeparator : root.setting("barSeparator", " · "))
  readonly property string providerOrder: String(localOverrides.providerOrder !== undefined ? localOverrides.providerOrder : root.setting("providerOrder", "codex,claude,gemini,deepseek"))
  readonly property bool showCodex: Boolean(localOverrides.showCodex !== undefined ? localOverrides.showCodex : root.setting("showCodex", true))
  readonly property bool showClaude: Boolean(localOverrides.showClaude !== undefined ? localOverrides.showClaude : root.setting("showClaude", true))
  readonly property bool showGemini: Boolean(localOverrides.showGemini !== undefined ? localOverrides.showGemini : root.setting("showGemini", true))
  readonly property bool showDeepseek: Boolean(localOverrides.showDeepseek !== undefined ? localOverrides.showDeepseek : root.setting("showDeepseek", true))
  readonly property bool barCodex: Boolean(localOverrides.barCodex !== undefined ? localOverrides.barCodex : root.setting("barCodex", true))
  readonly property bool barClaude: Boolean(localOverrides.barClaude !== undefined ? localOverrides.barClaude : root.setting("barClaude", true))
  readonly property bool barGemini: Boolean(localOverrides.barGemini !== undefined ? localOverrides.barGemini : root.setting("barGemini", true))
  readonly property bool barDeepseek: Boolean(localOverrides.barDeepseek !== undefined ? localOverrides.barDeepseek : root.setting("barDeepseek", true))
  readonly property string cardDensity: String(localOverrides.cardDensity !== undefined ? localOverrides.cardDensity : root.setting("cardDensity", "Detailed"))
  readonly property string colorMode: String(localOverrides.colorMode !== undefined ? localOverrides.colorMode : root.setting("colorMode", "Theme"))
  readonly property bool showProgressBars: Boolean(localOverrides.showProgressBars !== undefined ? localOverrides.showProgressBars : root.setting("showProgressBars", true))
  readonly property bool showResetTime: Boolean(localOverrides.showResetTime !== undefined ? localOverrides.showResetTime : root.setting("showResetTime", true))
  readonly property bool showQuota5h: Boolean(localOverrides.showQuota5h !== undefined ? localOverrides.showQuota5h : root.setting("showQuota5h", true))
  readonly property bool showQuotaWeekly: Boolean(localOverrides.showQuotaWeekly !== undefined ? localOverrides.showQuotaWeekly : root.setting("showQuotaWeekly", true))
  readonly property bool showUnconfigured: Boolean(localOverrides.showUnconfigured !== undefined ? localOverrides.showUnconfigured : root.setting("showUnconfigured", true))
  readonly property bool showTodayTokens: Boolean(localOverrides.showTodayTokens !== undefined ? localOverrides.showTodayTokens : root.setting("showTodayTokens", true))
  readonly property int refreshIntervalSec: Math.max(30, Math.min(3600, Number(localOverrides.refreshIntervalSec !== undefined ? localOverrides.refreshIntervalSec : root.setting("refreshIntervalSec", 300)) || 300))
  readonly property int warningThreshold: Math.max(20, Math.min(95, Number(localOverrides.warningThreshold !== undefined ? localOverrides.warningThreshold : root.setting("warningThreshold", 75)) || 75))
  readonly property int criticalThreshold: Math.max(50, Math.min(100, Number(localOverrides.criticalThreshold !== undefined ? localOverrides.criticalThreshold : root.setting("criticalThreshold", 90)) || 90))

  readonly property var orderedIds: {
    var canonical = ["codex", "claude", "gemini", "deepseek"]
    var raw = String(root.providerOrder || "").toLowerCase().split(",")
    var out = []
    for (var i = 0; i < raw.length; i++) {
      var id = raw[i].trim()
      if (canonical.indexOf(id) !== -1 && out.indexOf(id) === -1) out.push(id)
    }
    for (var j = 0; j < canonical.length; j++) {
      if (out.indexOf(canonical[j]) === -1) out.push(canonical[j])
    }
    return out
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function close() {
    popupOpen = false
    prefsOpen = false
  }

  function applyLocalOverride(key, value) {
    var next = Object.assign({}, root.localOverrides)
    next[key] = value
    root.localOverrides = next
  }

  // Persist a validated setting key/value via omarchy bar set (syncs with shell.json and Bar Settings)
  function setPref(key, value) {
    var allowedKeys = {
      barDisplay: true,
      barMetric: true,
      barFormat: true,
      popupOnClick: true,
      barIcon: true,
      showProviderLogos: true,
      showBarValues: true,
      barLabelStyle: true,
      barSeparator: true,
      providerOrder: true,
      showCodex: true,
      showClaude: true,
      showGemini: true,
      showDeepseek: true,
      barCodex: true,
      barClaude: true,
      barGemini: true,
      barDeepseek: true,
      cardDensity: true,
      colorMode: true,
      showProgressBars: true,
      showResetTime: true,
      showQuota5h: true,
      showQuotaWeekly: true,
      showUnconfigured: true,
      showTodayTokens: true,
      refreshIntervalSec: true,
      warningThreshold: true,
      criticalThreshold: true
    }
    if (!allowedKeys[key]) return
    applyLocalOverride(key, value)
    if (!root.bar) return
    var jsonVal = JSON.stringify(value)
    var escaped = jsonVal.replace(/'/g, "'\\''")
    root.bar.run("omarchy bar set gabriel.ai-usage " + key + " '" + escaped + "' --json")
  }

  function resetAllPrefs() {
    var defaults = {
      barDisplay: "Active",
      barMetric: "Both (5h & 7d)",
      barFormat: "Labeled",
      popupOnClick: true,
      barIcon: "none",
      showProviderLogos: true,
      showBarValues: true,
      barLabelStyle: "Short",
      barSeparator: " · ",
      providerOrder: "codex,claude,gemini,deepseek",
      showCodex: true,
      showClaude: true,
      showGemini: true,
      showDeepseek: true,
      barCodex: true,
      barClaude: true,
      barGemini: true,
      barDeepseek: true,
      cardDensity: "Detailed",
      colorMode: "Theme",
      showProgressBars: true,
      showResetTime: true,
      showQuota5h: true,
      showQuotaWeekly: true,
      showUnconfigured: true,
      showTodayTokens: true,
      refreshIntervalSec: 300,
      warningThreshold: 75,
      criticalThreshold: 90
    }
    var cmds = []
    var keys = Object.keys(defaults)
    for (var i = 0; i < keys.length; i++) {
      var k = keys[i]
      applyLocalOverride(k, defaults[k])
      var escaped = JSON.stringify(defaults[k]).replace(/'/g, "'\\''")
      cmds.push("omarchy bar set gabriel.ai-usage " + k + " '" + escaped + "' --json")
    }
    if (root.bar) root.bar.run(cmds.join(" && "))
  }

  function cycleOption(key, current, options) {
    var idx = options.indexOf(current)
    setPref(key, options[(idx + 1) % options.length])
  }

  function cycleRefreshInterval() {
    var intervals = [60, 300, 900, 1800]
    var next = intervals[0]
    for (var i = 0; i < intervals.length; i++) {
      if (intervals[i] > root.refreshIntervalSec) {
        next = intervals[i]
        break
      }
    }
    setPref("refreshIntervalSec", next)
  }

  function setThresholds(warnVal, critVal) {
    applyLocalOverride("warningThreshold", warnVal)
    applyLocalOverride("criticalThreshold", critVal)
    if (root.bar) {
      root.bar.run(
        "omarchy bar set gabriel.ai-usage warningThreshold " + warnVal + " --json && " +
        "omarchy bar set gabriel.ai-usage criticalThreshold " + critVal + " --json"
      )
    }
  }

  function moveProvider(id, delta) {
    var list = root.orderedIds.slice()
    var idx = list.indexOf(id)
    if (idx === -1) return
    var target = idx + delta
    if (target < 0 || target >= list.length) return
    var tmp = list[idx]
    list[idx] = list[target]
    list[target] = tmp
    setPref("providerOrder", list.join(","))
  }

  function iconGlyph(iconKey) {
    if (iconKey === "brain") return "󰧑"
    if (iconKey === "spark") return "󱙺"
    if (iconKey === "code") return "󰘦"
    if (iconKey === "none") return ""
    return "󰚩"
  }

  function displayModeLabel(mode) {
    if (mode === "All") return strings.t("displayAll")
    if (mode === "Highest") return strings.t("displayHighest")
    if (mode === "Icon only") return strings.t("displayIconOnly")
    return strings.t("displayActive")
  }

  function labelStyleLabel(style) {
    if (style === "Full") return strings.t("labelFull")
    if (style === "Minimal") return strings.t("labelMinimal")
    if (style === "None") return strings.t("labelNone")
    return strings.t("labelShort")
  }

  function separatorLabel(sep) {
    if (sep === " | ") return strings.t("sepPipe")
    if (sep === " / ") return strings.t("sepSlash")
    if (sep === "  ") return strings.t("sepSpace")
    return strings.t("sepDot")
  }

  function providerDisplayName(id) {
    if (id === "codex") return "Codex"
    if (id === "claude") return "Claude"
    if (id === "gemini") return "Gemini"
    if (id === "deepseek") return "DeepSeek"
    return id
  }

  function providerBarLabel(p) {
    if (root.barLabelStyle === "None") return ""
    if (root.barLabelStyle === "Full") return p.name
    if (root.barLabelStyle === "Minimal") {
      if (p.id === "codex") return "X"
      if (p.id === "claude") return "C"
      if (p.id === "gemini") return "G"
      if (p.id === "deepseek") return "D"
      return p.short.slice(0, 1)
    }
    return p.short
  }

  function formatBarEntryText(p, valText) {
    var lbl = root.providerBarLabel(p)
    var val = root.showBarValues ? valText : ""
    if (lbl.length > 0 && val.length > 0) return lbl + " " + val
    if (lbl.length > 0) return lbl
    if (val.length > 0) return val
    return root.showProviderLogos ? "" : p.short
  }

  function providerEnabled(id) {
    if (id === "codex") return root.showCodex
    if (id === "claude") return root.showClaude
    if (id === "gemini") return root.showGemini
    if (id === "deepseek") return root.showDeepseek
    return true
  }

  function toggleProvider(id) {
    if (id === "codex") setPref("showCodex", !root.showCodex)
    else if (id === "claude") setPref("showClaude", !root.showClaude)
    else if (id === "gemini") setPref("showGemini", !root.showGemini)
    else if (id === "deepseek") setPref("showDeepseek", !root.showDeepseek)
  }

  function providerInBar(id) {
    if (id === "codex") return root.barCodex
    if (id === "claude") return root.barClaude
    if (id === "gemini") return root.barGemini
    if (id === "deepseek") return root.barDeepseek
    return true
  }

  function toggleProviderInBar(id) {
    if (id === "codex") setPref("barCodex", !root.barCodex)
    else if (id === "claude") setPref("barClaude", !root.barClaude)
    else if (id === "gemini") setPref("barGemini", !root.barGemini)
    else if (id === "deepseek") setPref("barDeepseek", !root.barDeepseek)
  }

  function sparkBar(pct) {
    var blocks = ["▁", "▂", "▃", "▄", "▅", "▆", "▇", "█"]
    if (pct < 0) return ""
    var idx = Math.max(0, Math.min(blocks.length - 1, Math.floor(pct * blocks.length / 101)))
    return blocks[idx]
  }

  function isList(v) {
    return v !== null && v !== undefined && typeof v.length === "number"
  }

  function metricLongLabel(lbl) {
    if (lbl === "5h") return strings.t("window5hLong")
    if (lbl === "7d") return strings.t("window7dLong")
    if (lbl === "Balance") return strings.t("balance")
    return lbl
  }

  function metricResetText(m) {
    if (!m) return ""
    if (m.resetIn && m.resetIn.length > 0) return strings.t("resetsIn").arg(m.resetIn)
    return m.detail || ""
  }

  function formatBarMetricValue(p) {
    if (!p || !isList(p.metrics) || p.metrics.length === 0) return ""
    var m5 = findMetric(p, "5h")
    var m7 = findMetric(p, "7d")
    if (root.barMetric === "Both (5h & 7d)" && m5 && m7) {
      if (root.barFormat === "Labeled") {
        return strings.t("metric5h") + ":" + m5.value + " " + strings.t("metric7d") + ":" + m7.value
      }
      if (root.barFormat === "Bars") {
        return strings.t("metric5h") + " " + sparkBar(m5.percent) + m5.value + " " + strings.t("metric7d") + " " + sparkBar(m7.percent) + m7.value
      }
      return m5.value + "/" + m7.value
    }
    var single = root.pickBarMetric(p)
    if (!single) return ""
    if (root.barFormat === "Labeled" && (single.label === "5h" || single.label === "7d")) {
      var lbl = single.label === "7d" ? strings.t("metric7d") : strings.t("metric5h")
      return lbl + ":" + single.value
    }
    if (root.barFormat === "Bars" && single.percent >= 0) {
      var bLbl = single.label === "7d" ? strings.t("metric7d") : (single.label === "5h" ? strings.t("metric5h") : "")
      return (bLbl.length > 0 ? bLbl + " " : "") + sparkBar(single.percent) + " " + single.value
    }
    return single.value
  }

  function metricWindowLabel(mode) {
    if (mode === "Weekly (7d)") return strings.t("metric7d")
    if (mode === "Both (5h & 7d)") return strings.t("metricBoth")
    return strings.t("metric5h")
  }

  function findMetric(p, label) {
    if (!p || !isList(p.metrics)) return null
    for (var i = 0; i < p.metrics.length; i++) {
      if (p.metrics[i].label === label) return p.metrics[i]
    }
    return null
  }

  function pickBarMetric(p) {
    if (!p || !isList(p.metrics) || p.metrics.length === 0) return null
    if (root.barMetric === "Both (5h & 7d)") {
      var m5 = findMetric(p, "5h")
      var m7 = findMetric(p, "7d")
      if (m5 && m7) {
        var maxPct = Math.max(m5.percent, m7.percent)
        return {
          label: "5h/7d",
          value: m5.value + "/" + m7.value,
          percent: maxPct,
          detail: m5.detail,
          resetIn: m5.resetIn || "",
          severity: root.effectiveSeverity(maxPct, m5.severity)
        }
      }
      return m5 || m7 || p.metrics[0]
    }
    var wantWeekly = root.barMetric === "Weekly (7d)"
    var found = findMetric(p, wantWeekly ? "7d" : "5h")
    return found || p.metrics[0]
  }

  function visiblePopupMetrics(p) {
    if (!p || !isList(p.metrics)) return []
    var out = []
    for (var i = 0; i < p.metrics.length; i++) {
      var m = p.metrics[i]
      if (m.label === "5h" && !root.showQuota5h) continue
      if (m.label === "7d" && !root.showQuotaWeekly) continue
      out.push(m)
    }
    return out
  }

  // Neutralize markup-shaped characters before passing dynamic text to shared
  // Omarchy components (such as tooltips) whose internal Text format is not ours.
  function plainSafe(value, maxLen) {
    var s = String(value === undefined || value === null ? "" : value)
    s = s.replace(/[<>]/g, "").replace(/\s+/g, " ").trim()
    return maxLen > 0 ? s.slice(0, maxLen) : s
  }

  function formatCompactTokens(n) {
    var num = Number(n)
    if (!isFinite(num) || num <= 0) return "0"
    if (num >= 1000000) return Commons.I18n.formatNumber(num / 1000000, 1) + "M"
    if (num >= 1000) return Commons.I18n.formatNumber(num / 1000, 1) + "k"
    return Commons.I18n.formatNumber(Math.round(num))
  }

  function effectiveSeverity(percent, fallbackSev) {
    if (percent >= 0) {
      if (percent >= root.criticalThreshold) return "critical"
      if (percent >= root.warningThreshold) return "high"
      return "low"
    }
    return fallbackSev || "low"
  }

  function brandColor(id) {
    if (id === "codex") return "#10a37f"
    if (id === "claude") return "#d97757"
    if (id === "gemini") return "#4285f4"
    if (id === "deepseek") return "#6366f1"
    return Commons.Color.accent
  }

  function providerLogoSource(id, surfaceColor) {
    if (id === "codex") {
      var isLight = Util.luminance(surfaceColor || Commons.Color.background) >= 0.5
      return Qt.resolvedUrl(isLight ? "assets/codex-light.svg" : "assets/codex.svg")
    }
    if (id === "claude") return Qt.resolvedUrl("assets/claude.svg")
    if (id === "gemini") return Qt.resolvedUrl("assets/gemini.svg")
    if (id === "deepseek") return Qt.resolvedUrl("assets/deepseek.svg")
    return ""
  }

  function providerAccentColor(id, sev) {
    if (sev === "critical") return Commons.Color.urgent
    if (sev === "high" || sev === "mid") return Commons.Color.warning
    if (root.colorMode === "Brand") return brandColor(id)
    return Commons.Color.accent
  }

  function sanitizeMetrics(arr) {
    if (!isList(arr)) return []
    var out = []
    var limit = Math.min(arr.length, 4)
    for (var i = 0; i < limit; i++) {
      var m = arr[i]
      if (!m || typeof m !== "object") continue
      var pct = Number(m.percent)
      if (!isFinite(pct)) pct = -1
      else pct = Math.max(-1, Math.min(100, Math.round(pct)))
      var sev = String(m.severity || "low")
      if (sev !== "low" && sev !== "mid" && sev !== "high" && sev !== "critical") sev = "low"
      out.push({
        label: plainSafe(m.label, 24),
        value: plainSafe(m.value, 24),
        percent: pct,
        detail: plainSafe(m.detail, 48),
        resetIn: plainSafe(m.resetIn, 24),
        severity: sev
      })
    }
    return out
  }

  function applyResult(rawText) {
    try {
      var parsed = JSON.parse(rawText)
      if (!parsed || !Array.isArray(parsed.providers)) return
      var list = []
      var limit = Math.min(parsed.providers.length, 8)
      for (var i = 0; i < limit; i++) {
        var p = parsed.providers[i]
        if (!p || typeof p !== "object") continue
        var status = String(p.status || "unconfigured")
        if (status !== "ready" && status !== "unconfigured" && status !== "error") status = "error"
        var sev = String(p.severity || "low")
        if (sev !== "low" && sev !== "mid" && sev !== "high" && sev !== "critical") sev = "low"
        var tok = Number(p.todayTokens)
        var prm = Number(p.todayPrompts)
        list.push({
          id: plainSafe(p.id, 24),
          name: plainSafe(p.name, 32),
          short: plainSafe(p.short, 8),
          hintKey: plainSafe(p.hintKey, 32),
          status: status,
          plan: plainSafe(p.plan, 32),
          barValue: plainSafe(p.barValue, 16),
          severity: sev,
          metrics: sanitizeMetrics(p.metrics),
          todayTokens: isFinite(tok) && tok > 0 ? Math.round(tok) : 0,
          todayPrompts: isFinite(prm) && prm > 0 ? Math.round(prm) : 0
        })
      }
      root.providers = list
      root.updatedAt = plainSafe(parsed.updatedAt, 16)
    } catch (e) {
      // Keep previous state on parse error
    }
  }

  readonly property var orderedProviders: {
    var byId = {}
    for (var i = 0; i < root.providers.length; i++) {
      byId[root.providers[i].id] = root.providers[i]
    }
    var out = []
    for (var j = 0; j < root.orderedIds.length; j++) {
      var p = byId[root.orderedIds[j]]
      if (p) out.push(p)
    }
    return out
  }

  readonly property var enabledProviders: {
    var out = []
    for (var i = 0; i < root.orderedProviders.length; i++) {
      if (root.providerEnabled(root.orderedProviders[i].id)) out.push(root.orderedProviders[i])
    }
    return out
  }

  readonly property var popupProviders: {
    var out = []
    for (var i = 0; i < root.enabledProviders.length; i++) {
      var p = root.enabledProviders[i]
      if (p.status === "ready" || root.showUnconfigured) out.push(p)
    }
    return out
  }

  readonly property int totalTodayTokens: {
    var total = 0
    for (var i = 0; i < root.enabledProviders.length; i++) {
      var p = root.enabledProviders[i]
      if (p.status === "ready" && p.todayTokens > 0) total += p.todayTokens
    }
    return total
  }

  readonly property int totalTodayPrompts: {
    var total = 0
    for (var i = 0; i < root.enabledProviders.length; i++) {
      var p = root.enabledProviders[i]
      if (p.status === "ready" && p.todayPrompts > 0) total += p.todayPrompts
    }
    return total
  }

  readonly property bool hasCritical: {
    for (var i = 0; i < root.enabledProviders.length; i++) {
      var p = root.enabledProviders[i]
      if (p.status !== "ready") continue
      for (var j = 0; j < p.metrics.length; j++) {
        if (root.effectiveSeverity(p.metrics[j].percent, p.metrics[j].severity) === "critical") return true
      }
    }
    return false
  }

  readonly property var barEntries: {
    if (root.barDisplay === "Icon only") return []

    if (root.barDisplay === "Highest") {
      var best = null
      var bestPct = -2
      for (var h = 0; h < root.enabledProviders.length; h++) {
        var hp = root.enabledProviders[h]
        if (hp.status !== "ready" || !root.providerInBar(hp.id)) continue
        var hm = root.pickBarMetric(hp)
        if (!hm) continue
        var hText = root.formatBarMetricValue(hp)
        if (hm.percent > bestPct || best === null) {
          bestPct = hm.percent
          best = { id: hp.id, text: root.formatBarEntryText(hp, hText) }
        }
      }
      return best ? [best] : []
    }

    var out = []
    for (var i = 0; i < root.enabledProviders.length; i++) {
      var p = root.enabledProviders[i]
      if (!root.providerInBar(p.id)) continue
      if (p.status === "ready") {
        var valText = root.formatBarMetricValue(p)
        if (valText.length > 0 || !root.showBarValues) {
          out.push({ id: p.id, text: root.formatBarEntryText(p, valText) })
        }
      } else if (root.barDisplay === "All") {
        out.push({ id: p.id, text: root.formatBarEntryText(p, "—") })
      }
    }
    return out
  }

  readonly property string barSummary: {
    var glyph = root.iconGlyph(root.barIcon)
    var prefix = glyph.length > 0 ? (glyph + " ") : ""

    if (root.barDisplay === "Icon only") return glyph.length > 0 ? glyph : "󰚩"

    var parts = []
    for (var i = 0; i < root.barEntries.length; i++) {
      var t = root.barEntries[i].text
      parts.push(t.length > 0 ? t : root.providerDisplayName(root.barEntries[i].id))
    }
    if (parts.length === 0) return glyph.length > 0 ? glyph : "—"
    return prefix + parts.join(root.barSeparator)
  }

  readonly property string tooltipSummary: {
    if (root.checking && root.providers.length === 0) return strings.t("tooltipChecking")
    if (root.enabledProviders.length === 0) return strings.t("noProvidersVisible")
    var lines = []
    for (var i = 0; i < root.enabledProviders.length; i++) {
      var p = root.enabledProviders[i]
      if (p.status === "ready") {
        var metricParts = []
        for (var j = 0; j < p.metrics.length; j++) {
          metricParts.push(p.metrics[j].label + ": " + p.metrics[j].value)
        }
        lines.push(plainSafe(p.name + " — " + metricParts.join(" · "), 80))
      } else {
        var stateLabel = p.status === "unconfigured" ? strings.t("notConfigured") : strings.t("error")
        lines.push(plainSafe(p.name + " — " + stateLabel, 80))
      }
    }
    return lines.join("\n")
  }

  function refresh() {
    if (fetchProc.running) {
      refreshPending = true
    } else {
      checking = true
      fetchProc.running = true
    }
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  ShellIpc {
    target: "gabriel.ai-usage"

    function refresh(): void {
      root.broadcast("refresh")
    }
  }

  Process {
    id: fetchProc
    command: ["python3", root.scriptPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyResult(text)
    }
    onExited: function() {
      root.checking = false
      if (root.refreshPending) {
        root.refreshPending = false
        Qt.callLater(root.refresh)
      }
    }
  }

  readonly property bool online: Networking.connectivity === NetworkConnectivity.Full
  onOnlineChanged: if (online) root.refresh()

  Timer {
    interval: root.refreshIntervalSec * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barSummary
    labelVisible: button.vertical || root.barEntries.length === 0
    hasVisualContent: true
    fixedWidth: labelVisible ? -1 : Math.max(12, barContentRow.implicitWidth + scaledHorizontalMargin * 2)
    active: root.hasCritical
    tooltipText: root.tooltipSummary
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (!root.popupOnClick) {
          root.prefsOpen = true
          root.popupOpen = !root.popupOpen
        } else {
          root.refresh()
        }
      } else {
        if (!root.popupOnClick) {
          root.refresh()
        } else {
          root.popupOpen = !root.popupOpen
          if (!root.popupOpen) root.prefsOpen = false
        }
      }
    }

    Row {
      id: barContentRow
      visible: !button.labelVisible
      anchors.centerIn: parent
      spacing: 0
      scale: button.pressScale

      readonly property color textColor: button.active && button.useActiveColor ? button.activeColor : button.foreground
      readonly property real logoSize: Math.round(button.fontSize * 0.95)

      Text {
        visible: root.iconGlyph(root.barIcon).length > 0
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.iconGlyph(root.barIcon) + " "
        color: barContentRow.textColor
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
      }

      Repeater {
        model: root.barEntries

        Row {
          required property var modelData
          required property int index
          anchors.verticalCenter: parent.verticalCenter
          spacing: 0

          Text {
            visible: index > 0
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.barSeparator
            color: barContentRow.textColor
            font.family: button.fontFamily
            font.pixelSize: button.fontSize
            renderType: Text.NativeRendering
          }

          Image {
            id: barEntryLogo
            anchors.verticalCenter: parent.verticalCenter
            width: barContentRow.logoSize
            height: barContentRow.logoSize
            sourceSize.width: Math.ceil(barContentRow.logoSize * 2)
            sourceSize.height: Math.ceil(barContentRow.logoSize * 2)
            source: root.showProviderLogos ? root.providerLogoSource(modelData.id, Commons.Color.background) : ""
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            visible: root.showProviderLogos && status === Image.Ready
          }

          Item {
            visible: barEntryLogo.visible && modelData.text.length > 0
            width: Style.space(4)
            height: 1
          }

          Text {
            visible: modelData.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: modelData.text
            color: barContentRow.textColor
            font.family: button.fontFamily
            font.pixelSize: button.fontSize
            renderType: Text.NativeRendering
          }
        }
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(root.prefsOpen ? 420 : 385))
    contentHeight: popup.fittedContentHeight(cardColumn.implicitHeight)

    Column {
      id: cardColumn
      width: parent.width
      spacing: Style.space(10)

      // Header
      Row {
        width: parent.width
        spacing: Style.space(6)

        Column {
          width: parent.width - prefsBtn.implicitWidth - refreshBtn.implicitWidth - Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.prefsOpen ? strings.t("prefsTitle") : strings.t("title")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Text {
            width: parent.width
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.checking
              ? strings.t("checking")
              : (root.updatedAt.length > 0 ? strings.t("updatedAt").arg(root.updatedAt) : strings.t("tooltipEmpty"))
            color: Commons.Color.popups.text
            opacity: 0.65
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
          }
        }

        Button {
          id: prefsBtn
          anchors.verticalCenter: parent.verticalCenter
          iconText: root.prefsOpen ? "󰁍" : "󰒓"
          tooltipText: root.prefsOpen ? strings.t("back") : strings.t("preferences")
          onClicked: root.prefsOpen = !root.prefsOpen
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

      Rectangle {
        width: parent.width
        height: 1
        color: Commons.Color.popups.border
        opacity: 0.35
      }

      // Usage view
      Column {
        visible: !root.prefsOpen
        width: parent.width
        spacing: root.cardDensity === "Compact" ? Style.space(6) : Style.space(9)

        // Subtle total activity summary strip when active providers have today stats
        Rectangle {
          visible: root.cardDensity !== "Compact" && root.showTodayTokens && root.totalTodayTokens > 0
          width: parent.width
          height: totalRow.implicitHeight + Style.space(10)
          radius: Style.space(7)
          color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.10)
          border.width: 1
          border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.22)

          Row {
            id: totalRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            spacing: Style.space(6)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: "󱙺"
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.body
            }

            Text {
              width: parent.width - Style.space(22)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              elide: Text.ElideRight
              text: strings.t("todayTotal")
                .arg(root.formatCompactTokens(root.totalTodayTokens))
                .arg(Commons.I18n.formatNumber(root.totalTodayPrompts))
              color: Commons.Color.popups.text
              opacity: 0.9
              font.family: Style.font.family
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }

        Text {
          visible: root.popupProviders.length === 0
          width: parent.width
          textFormat: Text.PlainText
          text: strings.t("noProvidersVisible")
          color: Commons.Color.popups.text
          opacity: 0.6
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        Repeater {
          model: root.popupProviders

          Rectangle {
            id: providerCard
            required property var modelData
            required property int index
            width: cardColumn.width
            height: providerBlock.implicitHeight + (providerBlock.compact ? Style.space(12) : (providerBlock.isReady ? Style.space(20) : Style.space(14)))
            radius: Style.space(8)
            color: providerBlock.isReady
              ? Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.13)
              : Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.06)
            border.width: 1
            border.color: providerBlock.isReady
              ? Qt.rgba(providerBlock.accentCol.r, providerBlock.accentCol.g, providerBlock.accentCol.b, 0.28)
              : Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.18)

            Column {
              id: providerBlock
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(11)
              anchors.rightMargin: Style.space(11)
              spacing: compact ? Style.space(4) : Style.space(8)

              readonly property bool isReady: providerCard.modelData.status === "ready"
              readonly property var chosenMetric: root.pickBarMetric(providerCard.modelData)
              readonly property string chosenSev: chosenMetric
                ? root.effectiveSeverity(chosenMetric.percent, chosenMetric.severity)
                : providerCard.modelData.severity
              readonly property color accentCol: root.providerAccentColor(providerCard.modelData.id, chosenSev)
              readonly property bool compact: root.cardDensity === "Compact"

              // Provider title row
              Row {
                width: parent.width
                spacing: Style.space(7)

                Image {
                  id: providerLogo
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(providerBlock.isReady ? 18 : 15)
                  height: Style.space(providerBlock.isReady ? 18 : 15)
                  sourceSize.width: Math.ceil(width * 2)
                  sourceSize.height: Math.ceil(height * 2)
                  source: root.showProviderLogos ? root.providerLogoSource(providerCard.modelData.id, Commons.Color.popups.background) : ""
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  mipmap: true
                  opacity: providerBlock.isReady ? 1.0 : 0.55
                  visible: root.showProviderLogos && status === Image.Ready
                }

                Text {
                  id: providerName
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: providerCard.modelData.name
                  color: root.colorMode === "Brand" && providerBlock.isReady
                    ? root.brandColor(providerCard.modelData.id)
                    : Commons.Color.popups.text
                  opacity: providerBlock.isReady ? 1.0 : 0.6
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                // Plan badge pill
                Rectangle {
                  id: planPill
                  visible: !providerBlock.compact && providerCard.modelData.plan.length > 0
                  anchors.verticalCenter: parent.verticalCenter
                  width: planText.implicitWidth + Style.space(10)
                  height: planText.implicitHeight + Style.space(4)
                  radius: Style.space(4)
                  color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

                  Text {
                    id: planText
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: providerCard.modelData.plan
                    color: Commons.Color.popups.text
                    opacity: 0.78
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                }

                Item {
                  width: Math.max(0, parent.width
                    - (providerLogo.visible ? providerLogo.width + Style.space(7) : 0)
                    - providerName.implicitWidth
                    - (planPill.visible ? planPill.width + Style.space(7) : 0)
                    - statusPill.width
                    - Style.space(14))
                  height: 1
                }

                // Right-aligned status / peak percentage pill
                Rectangle {
                  id: statusPill
                  anchors.verticalCenter: parent.verticalCenter
                  width: statusBadge.implicitWidth + (providerBlock.isReady ? Style.space(12) : Style.space(6))
                  height: statusBadge.implicitHeight + Style.space(4)
                  radius: Style.space(5)
                  color: providerBlock.isReady
                    ? Qt.rgba(providerBlock.accentCol.r, providerBlock.accentCol.g, providerBlock.accentCol.b, 0.18)
                    : "transparent"

                  Text {
                    id: statusBadge
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: {
                      if (!providerBlock.isReady) {
                        return providerCard.modelData.status === "unconfigured" ? strings.t("notConfigured") : strings.t("error")
                      }
                      if (providerBlock.compact) {
                        var visMetrics = root.visiblePopupMetrics(providerCard.modelData)
                        if (visMetrics.length > 0) {
                          var parts = []
                          for (var i = 0; i < visMetrics.length; i++) {
                            var ml = visMetrics[i].label === "7d" ? strings.t("metric7d") : visMetrics[i].label
                            parts.push(ml + ":" + visMetrics[i].value)
                          }
                          return parts.join(" · ")
                        }
                      }
                      if (providerBlock.chosenMetric && providerBlock.chosenMetric.percent >= 0) {
                        return providerBlock.chosenMetric.percent + "%"
                      }
                      return providerCard.modelData.barValue
                    }
                    color: providerBlock.isReady ? providerBlock.accentCol : Commons.Color.popups.text
                    opacity: providerBlock.isReady ? 1.0 : 0.5
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: providerBlock.isReady
                  }
                }
              }

              // Metrics with progress bars for ready providers (Detailed mode)
              Repeater {
                model: !providerBlock.compact && providerBlock.isReady ? root.visiblePopupMetrics(providerCard.modelData) : []

                Column {
                  id: metricRow
                  required property var modelData
                  width: providerBlock.width
                  spacing: Style.space(4)

                  readonly property string mSev: root.effectiveSeverity(metricRow.modelData.percent, metricRow.modelData.severity)
                  readonly property color mColor: root.providerAccentColor(providerCard.modelData.id, mSev)
                  readonly property int remPct: metricRow.modelData.percent >= 0 ? Math.max(0, 100 - metricRow.modelData.percent) : -1
                  readonly property string resetStr: root.metricResetText(metricRow.modelData)

                  Row {
                    width: parent.width
                    spacing: Style.space(6)

                    Text {
                      id: metricLabel
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: root.metricLongLabel(metricRow.modelData.label)
                      color: Commons.Color.popups.text
                      opacity: 0.9
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }

                    Text {
                      id: metricRem
                      visible: metricRow.remPct >= 0
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: "· " + strings.t("remainingPct").arg(metricRow.remPct)
                      color: Commons.Color.popups.text
                      opacity: 0.55
                      font.family: Style.font.family
                      font.pixelSize: Math.max(10, Style.font.caption - 1)
                    }

                    Item {
                      width: Math.max(0, parent.width
                        - metricLabel.implicitWidth
                        - (metricRem.visible ? metricRem.implicitWidth + Style.space(6) : 0)
                        - metricVal.implicitWidth
                        - Style.space(12))
                      height: 1
                    }

                    Text {
                      id: metricVal
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: metricRow.modelData.value
                      color: metricRow.mColor
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                  }

                  // Smooth pill progress bar
                  Rectangle {
                    visible: root.showProgressBars && metricRow.modelData.percent >= 0
                    width: parent.width
                    height: Style.space(7)
                    radius: Style.space(3.5)
                    color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.28)
                    clip: true

                    Rectangle {
                      height: parent.height
                      width: metricRow.modelData.percent > 0
                        ? Math.max(Style.space(8), parent.width * Math.max(0, Math.min(100, metricRow.modelData.percent)) / 100)
                        : 0
                      radius: parent.radius
                      color: metricRow.mColor

                      Behavior on width {
                        NumberAnimation {
                          duration: Style.duration(220)
                          easing.type: Easing.Bezier
                          easing.bezierCurve: Style.easeOut
                        }
                      }
                    }
                  }

                  // Reset countdown line
                  Text {
                    visible: root.showResetTime && metricRow.resetStr.length > 0
                    width: parent.width
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    text: "󰥔 " + metricRow.resetStr
                    color: Commons.Color.popups.text
                    opacity: 0.55
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                }
              }

              // Today's local token & prompt activity chips
              Column {
                visible: !providerBlock.compact && providerBlock.isReady && root.showTodayTokens && providerCard.modelData.todayTokens > 0
                width: parent.width
                spacing: Style.space(6)

                Rectangle {
                  width: parent.width
                  height: 1
                  color: Commons.Color.popups.border
                  opacity: 0.22
                }

                Row {
                  width: parent.width
                  spacing: Style.space(8)

                  Rectangle {
                    width: tokTxt.implicitWidth + Style.space(12)
                    height: tokTxt.implicitHeight + Style.space(5)
                    radius: Style.space(4)
                    color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.18)

                    Text {
                      id: tokTxt
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "󰊢 " + strings.t("tokensCount").arg(root.formatCompactTokens(providerCard.modelData.todayTokens))
                      color: Commons.Color.popups.text
                      opacity: 0.8
                      font.family: Style.font.family
                      font.pixelSize: Math.max(10, Style.font.caption - 1)
                    }
                  }

                  Rectangle {
                    width: prmTxt.implicitWidth + Style.space(12)
                    height: prmTxt.implicitHeight + Style.space(5)
                    radius: Style.space(4)
                    color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.18)

                    Text {
                      id: prmTxt
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "󰭹 " + strings.t("promptsCount").arg(Commons.I18n.formatNumber(providerCard.modelData.todayPrompts))
                      color: Commons.Color.popups.text
                      opacity: 0.8
                      font.family: Style.font.family
                      font.pixelSize: Math.max(10, Style.font.caption - 1)
                    }
                  }
                }
              }

              // Setup hint when unconfigured
              Text {
                visible: !providerBlock.compact && providerCard.modelData.status === "unconfigured" && providerCard.modelData.hintKey.length > 0
                width: parent.width
                textFormat: Text.PlainText
                elide: Text.ElideRight
                text: strings.t(providerCard.modelData.hintKey)
                color: Commons.Color.popups.text
                opacity: 0.48
                font.family: Style.font.family
                font.pixelSize: Math.max(10, Style.font.caption - 1)
              }
            }
          }
        }
      }

      // Tabbed Preferences view
      Column {
        visible: root.prefsOpen
        width: parent.width
        spacing: Style.space(10)

        // Segmented category tabs inside a soft pill bar
        Rectangle {
          width: parent.width
          height: tabsRow.implicitHeight + Style.space(6)
          radius: Style.space(8)
          color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.14)
          border.width: 1
          border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

          Row {
            id: tabsRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.space(3)
            anchors.rightMargin: Style.space(3)
            spacing: Style.space(3)

            Button {
              width: (parent.width - Style.space(9)) / 4
              bordered: false
              selected: root.prefsTab === "bar"
              text: "󰕮 " + strings.t("tabBar")
              onClicked: root.prefsTab = "bar"
            }

            Button {
              width: (parent.width - Style.space(9)) / 4
              bordered: false
              selected: root.prefsTab === "providers"
              text: "󰚩 " + strings.t("tabProviders")
              onClicked: root.prefsTab = "providers"
            }

            Button {
              width: (parent.width - Style.space(9)) / 4
              bordered: false
              selected: root.prefsTab === "card"
              text: "󰀻 " + strings.t("tabCard")
              onClicked: root.prefsTab = "card"
            }

            Button {
              width: (parent.width - Style.space(9)) / 4
              bordered: false
              selected: root.prefsTab === "alerts"
              text: "󰂚 " + strings.t("tabAlerts")
              onClicked: root.prefsTab = "alerts"
            }
          }
        }

        // TAB 1: Bar appearance (scrollable so descriptions stay readable and popup never overflows)
        Flickable {
          visible: root.prefsTab === "bar"
          width: parent.width
          height: Math.min(barTabCol.implicitHeight, Style.space(520))
          contentWidth: width
          contentHeight: barTabCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          Column {
            id: barTabCol
            width: parent.width
            spacing: Style.space(9)

            // Live bar preview pill (accent tinted)
            Rectangle {
              width: parent.width
              height: previewCol.implicitHeight + Style.space(16)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.11)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.28)

              Column {
                id: previewCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(11)
                anchors.rightMargin: Style.space(11)
                spacing: Style.space(4)

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: "󰈈 " + strings.t("previewLabel")
                  color: Commons.Color.accent
                  font.family: Style.font.family
                  font.pixelSize: Math.max(10, Style.font.caption - 1)
                  font.bold: true
                }

                Text {
                  visible: root.barEntries.length === 0
                  width: parent.width
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  horizontalAlignment: Text.AlignHCenter
                  text: root.barSummary
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                Item {
                  visible: root.barEntries.length > 0
                  width: parent.width
                  height: previewRow.implicitHeight
                  clip: true

                  Row {
                    id: previewRow
                    anchors.centerIn: parent
                    spacing: 0

                    readonly property real logoSize: Math.round(Style.font.body * 0.95)

                    Text {
                      visible: root.iconGlyph(root.barIcon).length > 0
                      anchors.verticalCenter: parent.verticalCenter
                      textFormat: Text.PlainText
                      text: root.iconGlyph(root.barIcon) + " "
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                      font.bold: true
                    }

                    Repeater {
                      model: root.barEntries

                      Row {
                        required property var modelData
                        required property int index
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 0

                        Text {
                          visible: index > 0
                          anchors.verticalCenter: parent.verticalCenter
                          textFormat: Text.PlainText
                          text: root.barSeparator
                          color: Commons.Color.popups.text
                          font.family: Style.font.family
                          font.pixelSize: Style.font.body
                          font.bold: true
                        }

                        Image {
                          id: previewEntryLogo
                          anchors.verticalCenter: parent.verticalCenter
                          width: previewRow.logoSize
                          height: previewRow.logoSize
                          sourceSize.width: Math.ceil(previewRow.logoSize * 2)
                          sourceSize.height: Math.ceil(previewRow.logoSize * 2)
                          source: root.showProviderLogos ? root.providerLogoSource(modelData.id, Commons.Color.popups.background) : ""
                          fillMode: Image.PreserveAspectFit
                          smooth: true
                          mipmap: true
                          visible: root.showProviderLogos && status === Image.Ready
                        }

                        Item {
                          visible: previewEntryLogo.visible && modelData.text.length > 0
                          width: Style.space(4)
                          height: 1
                        }

                        Text {
                          visible: modelData.text.length > 0
                          anchors.verticalCenter: parent.verticalCenter
                          textFormat: Text.PlainText
                          text: modelData.text
                          color: Commons.Color.popups.text
                          font.family: Style.font.family
                          font.pixelSize: Style.font.body
                          font.bold: true
                        }
                      }
                    }
                  }
                }
              }
            }

            // Card 1: What to display
            Rectangle {
              width: parent.width
              height: barContentGroup.implicitHeight + Style.space(18)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.11)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

              Column {
                id: barContentGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(10)

                // Display mode
                Column {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefBarDisplay")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descBarDisplay")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(4)
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barDisplay === "Active"
                      text: strings.t("displayActive")
                      onClicked: root.setPref("barDisplay", "Active")
                    }
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barDisplay === "All"
                      text: strings.t("displayAll")
                      onClicked: root.setPref("barDisplay", "All")
                    }
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barDisplay === "Highest"
                      text: strings.t("displayHighest")
                      onClicked: root.setPref("barDisplay", "Highest")
                    }
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barDisplay === "Icon only"
                      text: strings.t("displayIconOnly")
                      onClicked: root.setPref("barDisplay", "Icon only")
                    }
                  }
                }

                // Quota window
                Column {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefBarMetric")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descBarMetric")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(4)
                    Button {
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.barMetric === "Session (5h)"
                      text: strings.t("metric5h")
                      onClicked: root.setPref("barMetric", "Session (5h)")
                    }
                    Button {
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.barMetric === "Weekly (7d)"
                      text: strings.t("metric7d")
                      onClicked: root.setPref("barMetric", "Weekly (7d)")
                    }
                    Button {
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.barMetric === "Both (5h & 7d)"
                      text: strings.t("metricBoth")
                      onClicked: root.setPref("barMetric", "Both (5h & 7d)")
                    }
                  }
                }

                // Format
                Column {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefBarFormat")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descBarFormat")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(4)
                    Button {
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.barFormat === "Compact"
                      text: strings.t("formatCompact")
                      onClicked: root.setPref("barFormat", "Compact")
                    }
                    Button {
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.barFormat === "Labeled"
                      text: strings.t("formatLabeled")
                      onClicked: root.setPref("barFormat", "Labeled")
                    }
                    Button {
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.barFormat === "Bars"
                      text: strings.t("formatBars")
                      onClicked: root.setPref("barFormat", "Bars")
                    }
                  }
                }
              }
            }

            // Card 2: Icons, names, separator
            Rectangle {
              width: parent.width
              height: barStyleGroup.implicitHeight + Style.space(18)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.11)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

              Column {
                id: barStyleGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(10)

                // Icon picker
                Column {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefBarIcon")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descBarIcon")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(4)
                    Repeater {
                      model: [
                        { key: "robot", label: "󰚩" },
                        { key: "brain", label: "󰧑" },
                        { key: "spark", label: "󱙺" },
                        { key: "code", label: "󰘦" },
                        { key: "none", label: "✕" }
                      ]
                      Button {
                        required property var modelData
                        width: (parent.width - Style.space(16)) / 5
                        bordered: true
                        selected: root.barIcon === modelData.key
                        text: modelData.label
                        onClicked: root.setPref("barIcon", modelData.key)
                      }
                    }
                  }
                }

                // Label style
                Column {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefBarLabelStyle")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descBarLabelStyle")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(4)
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barLabelStyle === "Short"
                      text: strings.t("labelShort")
                      onClicked: root.setPref("barLabelStyle", "Short")
                    }
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barLabelStyle === "Full"
                      text: strings.t("labelFull")
                      onClicked: root.setPref("barLabelStyle", "Full")
                    }
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barLabelStyle === "Minimal"
                      text: strings.t("labelMinimal")
                      onClicked: root.setPref("barLabelStyle", "Minimal")
                    }
                    Button {
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.barLabelStyle === "None"
                      text: strings.t("labelNone")
                      onClicked: root.setPref("barLabelStyle", "None")
                    }
                  }
                }

                // Separator
                Column {
                  width: parent.width
                  spacing: Style.space(4)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefBarSeparator")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descBarSeparator")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(4)
                    Repeater {
                      model: [
                        { key: " · ", label: "·" },
                        { key: " | ", label: "|" },
                        { key: " / ", label: "/" },
                        { key: "  ", label: "␣" }
                      ]
                      Button {
                        required property var modelData
                        width: (parent.width - Style.space(12)) / 4
                        bordered: true
                        selected: root.barSeparator === modelData.key
                        text: modelData.label
                        onClicked: root.setPref("barSeparator", modelData.key)
                      }
                    }
                  }
                }
              }
            }

            // Card 3: Quick toggles
            Rectangle {
              width: parent.width
              height: barTogglesGroup.implicitHeight + Style.space(18)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.11)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

              Column {
                id: barTogglesGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(9)

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - provLogosBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: strings.t("prefProviderLogos")
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("descProviderLogos")
                      color: Commons.Color.popups.text
                      opacity: 0.58
                      font.family: Style.font.family
                      font.pixelSize: Math.max(10, Style.font.caption - 1)
                    }
                  }
                  Button {
                    id: provLogosBtn
                    anchors.verticalCenter: parent.verticalCenter
                    bordered: true
                    selected: root.showProviderLogos
                    text: root.showProviderLogos ? strings.t("on") : strings.t("off")
                    onClicked: root.setPref("showProviderLogos", !root.showProviderLogos)
                  }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - barValsBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: strings.t("prefShowBarValues")
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("descShowBarValues")
                      color: Commons.Color.popups.text
                      opacity: 0.58
                      font.family: Style.font.family
                      font.pixelSize: Math.max(10, Style.font.caption - 1)
                    }
                  }
                  Button {
                    id: barValsBtn
                    anchors.verticalCenter: parent.verticalCenter
                    bordered: true
                    selected: root.showBarValues
                    text: root.showBarValues ? strings.t("on") : strings.t("off")
                    onClicked: root.setPref("showBarValues", !root.showBarValues)
                  }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - popupClickBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      text: strings.t("prefPopupOnClick")
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.caption
                      font.bold: true
                    }
                    Text {
                      width: parent.width
                      textFormat: Text.PlainText
                      wrapMode: Text.WordWrap
                      text: strings.t("descPopupOnClick")
                      color: Commons.Color.popups.text
                      opacity: 0.58
                      font.family: Style.font.family
                      font.pixelSize: Math.max(10, Style.font.caption - 1)
                    }
                  }
                  Button {
                    id: popupClickBtn
                    anchors.verticalCenter: parent.verticalCenter
                    bordered: true
                    selected: root.popupOnClick
                    text: root.popupOnClick ? strings.t("on") : strings.t("off")
                    onClicked: root.setPref("popupOnClick", !root.popupOnClick)
                  }
                }
              }
            }
          }
        }

        // TAB 2: Providers & order
        Column {
          visible: root.prefsTab === "providers"
          width: parent.width
          spacing: Style.space(8)

          Text {
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: strings.t("descProvidersIntro")
            color: Commons.Color.popups.text
            opacity: 0.65
            font.family: Style.font.family
            font.pixelSize: Math.max(10, Style.font.caption - 1)
          }

          Repeater {
            model: root.orderedIds

            Rectangle {
              id: orderCard
              required property string modelData
              required property int index
              width: cardColumn.width
              height: orderRow.implicitHeight + Style.space(12)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, root.providerEnabled(orderCard.modelData) ? 0.13 : 0.06)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

              Row {
                id: orderRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(8)
                anchors.rightMargin: Style.space(8)
                spacing: Style.space(5)

                Image {
                  id: orderLogo
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(16)
                  height: Style.space(16)
                  sourceSize.width: Math.ceil(width * 2)
                  sourceSize.height: Math.ceil(height * 2)
                  source: root.providerLogoSource(orderCard.modelData, Commons.Color.popups.background)
                  fillMode: Image.PreserveAspectFit
                  smooth: true
                  mipmap: true
                  opacity: root.providerEnabled(orderCard.modelData) ? 1.0 : 0.45
                }

                Button {
                  id: toggleProvBtn
                  width: orderRow.width - orderLogo.width - pinBtn.implicitWidth - upBtn.implicitWidth - downBtn.implicitWidth - Style.space(20)
                  bordered: true
                  leftAlign: true
                  selected: root.providerEnabled(orderCard.modelData)
                  text: (root.providerEnabled(orderCard.modelData) ? "󰄲 " : "󰄱 ") + root.providerDisplayName(orderCard.modelData)
                  onClicked: root.toggleProvider(orderCard.modelData)
                }

                Button {
                  id: pinBtn
                  bordered: true
                  selected: root.providerInBar(orderCard.modelData)
                  enabled: root.providerEnabled(orderCard.modelData)
                  opacity: enabled ? (root.providerInBar(orderCard.modelData) ? 1.0 : 0.45) : 0.25
                  iconText: "󰐃"
                  tooltipText: strings.t("pinInBar")
                  onClicked: root.toggleProviderInBar(orderCard.modelData)
                }

                Button {
                  id: upBtn
                  bordered: true
                  enabled: orderCard.index > 0
                  opacity: enabled ? 1.0 : 0.3
                  iconText: "󰁝"
                  onClicked: root.moveProvider(orderCard.modelData, -1)
                }

                Button {
                  id: downBtn
                  bordered: true
                  enabled: orderCard.index < root.orderedIds.length - 1
                  opacity: enabled ? 1.0 : 0.3
                  iconText: "󰁅"
                  onClicked: root.moveProvider(orderCard.modelData, 1)
                }
              }
            }
          }
        }

        // TAB 3: Popup card
        Flickable {
          visible: root.prefsTab === "card"
          width: parent.width
          height: Math.min(cardTabCol.implicitHeight, Style.space(520))
          contentWidth: width
          contentHeight: cardTabCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          Column {
            id: cardTabCol
            width: parent.width
            spacing: Style.space(9)

            // Layout & color card
            Rectangle {
              width: parent.width
              height: cardStyleGroup.implicitHeight + Style.space(18)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.11)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

              Column {
                id: cardStyleGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(10)

                Column {
                  width: parent.width
                  spacing: Style.space(4)
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefCardDensity")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descCardDensity")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(6)
                    Button {
                      width: (parent.width - Style.space(6)) / 2
                      bordered: true
                      selected: root.cardDensity === "Detailed"
                      text: strings.t("densityDetailed")
                      onClicked: root.setPref("cardDensity", "Detailed")
                    }
                    Button {
                      width: (parent.width - Style.space(6)) / 2
                      bordered: true
                      selected: root.cardDensity === "Compact"
                      text: strings.t("densityCompact")
                      onClicked: root.setPref("cardDensity", "Compact")
                    }
                  }
                }

                Column {
                  width: parent.width
                  spacing: Style.space(4)
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: strings.t("prefColorMode")
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.bold: true
                  }
                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    text: strings.t("descColorMode")
                    color: Commons.Color.popups.text
                    opacity: 0.58
                    font.family: Style.font.family
                    font.pixelSize: Math.max(10, Style.font.caption - 1)
                  }
                  Row {
                    width: parent.width
                    spacing: Style.space(6)
                    Button {
                      width: (parent.width - Style.space(6)) / 2
                      bordered: true
                      selected: root.colorMode === "Theme"
                      text: strings.t("colorTheme")
                      onClicked: root.setPref("colorMode", "Theme")
                    }
                    Button {
                      width: (parent.width - Style.space(6)) / 2
                      bordered: true
                      selected: root.colorMode === "Brand"
                      text: strings.t("colorBrand")
                      onClicked: root.setPref("colorMode", "Brand")
                    }
                  }
                }
              }
            }

            // Visible elements card
            Rectangle {
              width: parent.width
              height: cardTogglesGroup.implicitHeight + Style.space(18)
              radius: Style.space(8)
              color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.11)
              border.width: 1
              border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

              Column {
                id: cardTogglesGroup
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(10)
                anchors.rightMargin: Style.space(10)
                spacing: Style.space(9)

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - q5hBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("prefQuota5h"); color: Commons.Color.popups.text; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
                    Text { width: parent.width; textFormat: Text.PlainText; wrapMode: Text.WordWrap; text: strings.t("descQuota5h"); color: Commons.Color.popups.text; opacity: 0.58; font.family: Style.font.family; font.pixelSize: Math.max(10, Style.font.caption - 1) }
                  }
                  Button { id: q5hBtn; anchors.verticalCenter: parent.verticalCenter; bordered: true; selected: root.showQuota5h; text: root.showQuota5h ? strings.t("on") : strings.t("off"); onClicked: root.setPref("showQuota5h", !root.showQuota5h) }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - q7dBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("prefQuotaWeekly"); color: Commons.Color.popups.text; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
                    Text { width: parent.width; textFormat: Text.PlainText; wrapMode: Text.WordWrap; text: strings.t("descQuotaWeekly"); color: Commons.Color.popups.text; opacity: 0.58; font.family: Style.font.family; font.pixelSize: Math.max(10, Style.font.caption - 1) }
                  }
                  Button { id: q7dBtn; anchors.verticalCenter: parent.verticalCenter; bordered: true; selected: root.showQuotaWeekly; text: root.showQuotaWeekly ? strings.t("on") : strings.t("off"); onClicked: root.setPref("showQuotaWeekly", !root.showQuotaWeekly) }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - barsBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("prefProgressBars"); color: Commons.Color.popups.text; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
                    Text { width: parent.width; textFormat: Text.PlainText; wrapMode: Text.WordWrap; text: strings.t("descProgressBars"); color: Commons.Color.popups.text; opacity: 0.58; font.family: Style.font.family; font.pixelSize: Math.max(10, Style.font.caption - 1) }
                  }
                  Button { id: barsBtn; anchors.verticalCenter: parent.verticalCenter; bordered: true; selected: root.showProgressBars; text: root.showProgressBars ? strings.t("on") : strings.t("off"); onClicked: root.setPref("showProgressBars", !root.showProgressBars) }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - resetBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("prefResetTime"); color: Commons.Color.popups.text; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
                    Text { width: parent.width; textFormat: Text.PlainText; wrapMode: Text.WordWrap; text: strings.t("descResetTime"); color: Commons.Color.popups.text; opacity: 0.58; font.family: Style.font.family; font.pixelSize: Math.max(10, Style.font.caption - 1) }
                  }
                  Button { id: resetBtn; anchors.verticalCenter: parent.verticalCenter; bordered: true; selected: root.showResetTime; text: root.showResetTime ? strings.t("on") : strings.t("off"); onClicked: root.setPref("showResetTime", !root.showResetTime) }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - unconfBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("prefShowUnconfigured"); color: Commons.Color.popups.text; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
                    Text { width: parent.width; textFormat: Text.PlainText; wrapMode: Text.WordWrap; text: strings.t("descShowUnconfigured"); color: Commons.Color.popups.text; opacity: 0.58; font.family: Style.font.family; font.pixelSize: Math.max(10, Style.font.caption - 1) }
                  }
                  Button { id: unconfBtn; anchors.verticalCenter: parent.verticalCenter; bordered: true; selected: root.showUnconfigured; text: root.showUnconfigured ? strings.t("on") : strings.t("off"); onClicked: root.setPref("showUnconfigured", !root.showUnconfigured) }
                }

                Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

                Row {
                  width: parent.width
                  spacing: Style.space(8)
                  Column {
                    width: parent.width - tokBtn.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Style.space(1)
                    Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("prefShowTodayTokens"); color: Commons.Color.popups.text; font.family: Style.font.family; font.pixelSize: Style.font.caption; font.bold: true }
                    Text { width: parent.width; textFormat: Text.PlainText; wrapMode: Text.WordWrap; text: strings.t("descShowTodayTokens"); color: Commons.Color.popups.text; opacity: 0.58; font.family: Style.font.family; font.pixelSize: Math.max(10, Style.font.caption - 1) }
                  }
                  Button { id: tokBtn; anchors.verticalCenter: parent.verticalCenter; bordered: true; selected: root.showTodayTokens; text: root.showTodayTokens ? strings.t("on") : strings.t("off"); onClicked: root.setPref("showTodayTokens", !root.showTodayTokens) }
                }
              }
            }
          }
        }

        // TAB 4: Refresh & alerts
        Column {
          visible: root.prefsTab === "alerts"
          width: parent.width
          spacing: Style.space(9)

          Rectangle {
            width: parent.width
            height: alertsGroup.implicitHeight + Style.space(18)
            radius: Style.space(8)
            color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.11)
            border.width: 1
            border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.22)

            Column {
              id: alertsGroup
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(10)

              Column {
                width: parent.width
                spacing: Style.space(4)
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: strings.t("prefRefresh")
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  wrapMode: Text.WordWrap
                  text: strings.t("descRefresh")
                  color: Commons.Color.popups.text
                  opacity: 0.58
                  font.family: Style.font.family
                  font.pixelSize: Math.max(10, Style.font.caption - 1)
                }
                Row {
                  width: parent.width
                  spacing: Style.space(4)
                  Repeater {
                    model: [60, 300, 900, 1800]
                    Button {
                      required property int modelData
                      width: (parent.width - Style.space(12)) / 4
                      bordered: true
                      selected: root.refreshIntervalSec === modelData
                      text: strings.t("intervalShort").arg(Commons.I18n.formatNumber(Math.round(modelData / 60)))
                      onClicked: root.setPref("refreshIntervalSec", modelData)
                    }
                  }
                }
              }

              Rectangle { width: parent.width; height: 1; color: Commons.Color.popups.border; opacity: 0.18 }

              Column {
                width: parent.width
                spacing: Style.space(4)
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: strings.t("prefThresholds")
                  color: Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.caption
                  font.bold: true
                }
                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  wrapMode: Text.WordWrap
                  text: strings.t("descThresholds")
                  color: Commons.Color.popups.text
                  opacity: 0.58
                  font.family: Style.font.family
                  font.pixelSize: Math.max(10, Style.font.caption - 1)
                }
                Row {
                  width: parent.width
                  spacing: Style.space(4)
                  Repeater {
                    model: [
                      { w: 60, c: 80 },
                      { w: 75, c: 90 },
                      { w: 80, c: 95 }
                    ]
                    Button {
                      required property var modelData
                      width: (parent.width - Style.space(8)) / 3
                      bordered: true
                      selected: root.warningThreshold === modelData.w && root.criticalThreshold === modelData.c
                      text: strings.t("prefThresholdValue")
                        .arg(Commons.I18n.formatNumber(modelData.w))
                        .arg(Commons.I18n.formatNumber(modelData.c))
                      onClicked: root.setThresholds(modelData.w, modelData.c)
                    }
                  }
                }
              }
            }
          }

          Rectangle {
            width: parent.width
            height: resetGroup.implicitHeight + Style.space(16)
            radius: Style.space(8)
            color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.08)
            border.width: 1
            border.color: Qt.rgba(Commons.Color.popups.border.r, Commons.Color.popups.border.g, Commons.Color.popups.border.b, 0.2)

            Column {
              id: resetGroup
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(10)
              anchors.rightMargin: Style.space(10)
              spacing: Style.space(6)

              Text {
                width: parent.width
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                text: strings.t("descResetPrefs")
                color: Commons.Color.popups.text
                opacity: 0.58
                font.family: Style.font.family
                font.pixelSize: Math.max(10, Style.font.caption - 1)
              }

              Button {
                width: parent.width
                bordered: true
                iconText: "󰁯"
                text: strings.t("resetPrefs")
                onClicked: root.resetAllPrefs()
              }
            }
          }
        }
      }
    }
  }
}
