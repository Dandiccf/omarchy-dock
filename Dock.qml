import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import qs.Commons
import qs.Commons as Commons
import "DockModel.js" as DockModel
import "DockStrings.js" as Strings

// Enhanced Omarchy app dock backend:
// - Pinned Hub + separate unpinned running apps (with optional workspace isolation)
// - Live Lumi unread mail + desktop notification & Hyprland urgent badges
// - Downloads stack & Trash monitoring + actions
// - Workspace layout tracking (floating vs tiling/scrolling) + window-dodge geometry refresh
// - Isolated plugin settings (settings.json) + shell.json watcher for full CLI compatibility
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string homeDir: Quickshell.env("HOME")
  property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property string pluginDir: {
    var local = String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/+$/, "")
    return local.length > 0 ? local : (homeDir + "/.config/omarchy/plugins/" + (manifest && manifest.id ? manifest.id : "dandiccf.dock"))
  }
  // Keep runtime state & rendered SVGs under XDG_STATE_HOME (outside pluginDir)
  // so writing settings or re-rendering theme icons never triggers
  // PluginRegistry's plugin-folder file watcher reload loop!
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")) + "/omarchy/dandiccf.dock"
  readonly property string settingsPath: stateDir + "/settings.json"
  readonly property string renderedIconsDir: stateDir + "/icons"
  readonly property string opticalCachePath: stateDir + "/optical-scales.json"
  readonly property string userIconsPath: (Quickshell.env("XDG_DATA_HOME") || (homeDir + "/.local/share")) + "/icons/"
  readonly property string notifDir: (Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")) + "/omarchy/notifications"
  readonly property double startEpochSec: Date.now() / 1000

  WatchedFile {
    id: userShellConfigFile
    path: root.homeDir + "/.config/omarchy/shell.json"
  }

  WatchedFile {
    id: defaultShellConfigFile
    path: root.omarchyPath + "/config/omarchy/shell.json"
  }

  WatchedFile {
    id: pluginSettingsFile
    path: root.settingsPath
  }

  WatchedFile {
    id: iconRevisionFile
    path: root.homeDir + "/.local/state/omarchy/current/icons.revision"
  }

  WatchedFile {
    id: liveNotifsFile
    path: root.notifDir + "/live.json"
  }

  WatchedFile {
    id: historyNotifsFile
    path: root.notifDir + "/history.json"
  }

  WatchedFile {
    id: launcherHidesFile
    path: root.omarchyPath + "/default/omarchy/launcher.hides"
  }

  function parseJsonObject(text) {
    if (!text || !text.trim()) return ({})
    try {
      var parsed = JSON.parse(text)
      return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : ({})
    } catch (e) {
      return ({})
    }
  }

  function parseJsonArray(text) {
    if (!text || !text.trim()) return []
    try {
      var parsed = JSON.parse(text)
      return Array.isArray(parsed) ? parsed : []
    } catch (e) {
      return []
    }
  }

  readonly property var userShellConfig: root.shell && root.shell.shellConfig
    ? root.shell.shellConfig
    : parseJsonObject(userShellConfigFile.text)

  readonly property var defaultShellConfig: root.shell && root.shell.defaultsConfig
    ? root.shell.defaultsConfig
    : parseJsonObject(defaultShellConfigFile.text)

  readonly property var dockConfig: userShellConfig && userShellConfig.dock ? userShellConfig.dock : ({})
  readonly property var defaultDockConfig: defaultShellConfig && defaultShellConfig.dock ? defaultShellConfig.dock : ({})

  readonly property var defaultPluginSettings: ({
    visibilityOverride: "floating",
    iconSize: 32,
    magnification: "subtle",
    indicatorStyle: "dots",
    showWindowPopover: true,
    livePreviews: true,
    dodgeWindows: true,
    bounceAnimation: true,
    dragOffUnpin: true,
    showBadges: true,
    opticalNormalize: true,
    isolateWorkspace: false,
    showSeparator: true,
    showStacks: true,
    scrollToCycle: true,
    clickActiveMinimizes: false
  })

  property var pendingPluginSettings: null
  readonly property var pluginSettings: {
    var base = Object.assign({}, defaultPluginSettings)
    var disk = parseJsonObject(pluginSettingsFile.text)
    for (var k in disk) base[k] = disk[k]
    if (pendingPluginSettings) {
      for (var p in pendingPluginSettings) base[p] = pendingPluginSettings[p]
    }
    return base
  }

  Connections {
    target: pluginSettingsFile
    function onTextChanged() { root.pendingPluginSettings = null }
  }

  function setPluginSetting(key, value) {
    var next = Object.assign({}, root.pluginSettings)
    next[key] = value
    root.pendingPluginSettings = next
    var json = JSON.stringify(next, null, 2)
    Util.execArgv([
      "sh", "-c",
      "mkdir -p \"$(dirname \"$1\")\" && tmp=$(mktemp \"$1.XXXXXX\") && printf '%s\\n' \"$2\" > \"$tmp\" && mv \"$tmp\" \"$1\"",
      "--", root.settingsPath, json
    ])
  }

  property real liveIconSize: 0
  readonly property int configuredIconSize: {
    var s = Number(pluginSettings.iconSize)
    return (isFinite(s) && s >= 24 && s <= 72) ? Math.round(s) : 32
  }
  readonly property real effectiveIconSize: liveIconSize >= 24 && liveIconSize <= 72 ? liveIconSize : configuredIconSize
  readonly property string magnification: {
    var m = String(pluginSettings.magnification || "subtle").toLowerCase()
    return (m === "off" || m === "subtle" || m === "macos") ? m : "subtle"
  }
  readonly property string indicatorStyle: {
    var s = String(pluginSettings.indicatorStyle || "dots").toLowerCase()
    return (s === "dots" || s === "dashes" || s === "single") ? s : "dots"
  }
  readonly property bool showWindowPopover: pluginSettings.showWindowPopover !== false
  readonly property bool livePreviews: pluginSettings.livePreviews !== false
  readonly property bool dodgeWindows: pluginSettings.dodgeWindows !== false
  readonly property bool bounceAnimation: pluginSettings.bounceAnimation !== false
  readonly property bool dragOffUnpin: pluginSettings.dragOffUnpin !== false
  readonly property bool showBadges: pluginSettings.showBadges !== false
  readonly property bool opticalNormalize: pluginSettings.opticalNormalize !== false
  readonly property bool isolateWorkspace: pluginSettings.isolateWorkspace === true
  readonly property bool showSeparator: pluginSettings.showSeparator !== false
  readonly property bool showStacks: pluginSettings.showStacks !== false
  readonly property bool scrollToCycle: pluginSettings.scrollToCycle !== false
  readonly property bool clickActiveMinimizes: pluginSettings.clickActiveMinimizes === true

  // Built-in AppLibrary fallback for cloned service plugins
  property var desktopHiddenIds: ({})
  property var desktopClickModes: ({})
  property var localIconIndex: ({})
  property bool iconIndexQueued: false

  function refreshLocalIconIndex() {
    if (localIconIndexProc.running) root.iconIndexQueued = true
    else localIconIndexProc.running = true
  }

  Process {
    id: localIconIndexProc
    command: [
      "python3", "-c",
      "import os, json\nhome = os.path.expanduser('~')\nstate_icons = os.path.join(os.environ.get('XDG_STATE_HOME') or os.path.join(home, '.local/state'), 'omarchy/current/icons')\nuser_apps = os.path.join(os.environ.get('XDG_DATA_HOME') or os.path.join(home, '.local/share'), 'icons/hicolor/scalable/apps')\nidx = {}\nfor d in (user_apps, state_icons):\n  if not os.path.isdir(d): continue\n  try:\n    for f in os.listdir(d):\n      p = os.path.join(d, f)\n      if not os.path.isfile(p): continue\n      stem, ext = os.path.splitext(f)\n      if ext.lower() in ('.svg', '.png', '.xpm') and stem:\n        idx[stem] = p\n  except OSError: pass\nprint(json.dumps(idx))"
    ]
      stdout: StdioCollector {
        onStreamFinished: {
          root.localIconIndex = root.parseJsonObject(text)
          root.queueOpticalScaleProbe()
        }
      }
    onExited: {
      if (root.iconIndexQueued) {
        root.iconIndexQueued = false
        localIconIndexProc.running = true
      }
    }
  }

  readonly property var configuredHiddenIds: {
    var map = ({})
    var lines = String(launcherHidesFile.text || "").split(/\n/)
    for (var i = 0; i < lines.length; i++) {
      var id = DockModel.normalizeId(lines[i])
      if (id.length > 0) map[id] = true
    }
    return map
  }

  Process {
    id: desktopEntryScanProc
    command: [root.omarchyPath + "/shell/services/desktop-entries.sh", Quickshell.env("XDG_CURRENT_DESKTOP") || "Hyprland"]
    stdout: StdioCollector {
      onStreamFinished: {
        var hidden = ({})
        var clicks = ({})
        var lines = String(text || "").split(/\n/)
        for (var i = 0; i < lines.length; i++) {
          var fields = lines[i].split("\t")
          var id = DockModel.normalizeId(fields[fields.length - 1])
          if (!id) continue
          if (fields[0] === "hidden") hidden[id] = true
          else if (fields[0] === "dock-click") clicks[id] = fields[1]
        }
        root.desktopHiddenIds = hidden
        root.desktopClickModes = clicks
        localAppLibrary.appsChanged()
      }
    }
  }

  Component {
    id: appRemovalProc
    Process {
      stdout: SplitParser {
        onRead: function(line) { if (line === "terminal") localAppLibrary.removalNeedsTerminal() }
      }
      onExited: destroy()
    }
  }

  Connections {
    target: DesktopEntries.applications
    function onValuesChanged() {
      if (!desktopEntryScanProc.running) desktopEntryScanProc.running = true
      root.refreshLocalIconIndex()
      localAppLibrary.appsChanged()
    }
  }

  QtObject {
    id: localAppLibrary

    signal appsChanged()
    signal removalNeedsTerminal()

    readonly property string themeRev: String(iconRevisionFile.text || "").trim()

    function isHidden(entry) {
      if (!entry || entry.noDisplay) return true
      var id = DockModel.normalizeId(entry.id)
      return root.configuredHiddenIds[id] === true || root.desktopHiddenIds[id] === true
    }

    function entryName(entry) {
      return entry ? String(entry.name || entry.id || "") : ""
    }

    function entrySubtext(entry) {
      return entry ? String(entry.genericName || entry.comment || "") : ""
    }

    function iconSource(icon) {
      var rev = themeRev
      var idx = root.localIconIndex
      function lookup(name) {
        var value = String(name || "").trim()
        if (value.length === 0) return ""
        if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
        if (value.charAt(0) === "/") {
          return Util.fileUrl(value) + (rev ? "?theme=" + encodeURIComponent(rev) : "")
        }
        if (idx && Object.prototype.hasOwnProperty.call(idx, value)) {
          return Util.fileUrl(idx[value]) + (rev ? "?theme=" + encodeURIComponent(rev) : "")
        }
        var themed = Quickshell.iconPath(value, true)
        if (themed && themed.length > 0) return themed
        return ""
      }
      var candidates = Array.isArray(icon) ? icon : [icon]
      for (var i = 0; i < candidates.length; i++) {
        var resolved = lookup(candidates[i])
        if (resolved.length > 0) return resolved
      }
      if (idx && Object.prototype.hasOwnProperty.call(idx, "application-x-executable")) {
        return Util.fileUrl(idx["application-x-executable"]) + (rev ? "?theme=" + encodeURIComponent(rev) : "")
      }
      return Quickshell.iconPath("application-x-executable", true)
    }

    // AppGrid.qml expects rows of `{ entry }` objects:
    // `rows.map(function(row) { return row.entry })`
    function sortedEntries(query) {
      var q = String(query || "").trim().toLowerCase()
      var values = DesktopEntries.applications.values || []
      var scored = []
      for (var i = 0; i < values.length; i++) {
        var e = values[i]
        if (isHidden(e)) continue
        var name = String(e.name || e.id || "")
        var lowerName = name.toLowerCase()
        var rank = 2
        if (q.length > 0) {
          if (lowerName.indexOf(q) === 0) {
            rank = 0
          } else if (lowerName.indexOf(q) > 0) {
            rank = 1
          } else {
            var hay = (String(e.genericName || "") + " " + String(e.comment || "") + " " + String(e.id || "") + " " + (e.keywords ? e.keywords.join(" ") : "")).toLowerCase()
            if (hay.indexOf(q) < 0) continue
          }
        }
        scored.push({ entry: e, name: name, rank: rank })
      }
      scored.sort(function(a, b) {
        if (a.rank !== b.rank) return a.rank - b.rank
        return a.name.localeCompare(b.name)
      })
      return scored
    }

    function terminalCommand(entry) {
      if (!entry || !entry.runInTerminal) return []
      return (entry.command || []).filter(function(word) { return !/^%[a-zA-Z]$/.test(String(word)) })
    }

    function launch(desktopId, name) {
      var id = String(desktopId || "")
      if (!id) return
      var entry = DesktopEntries.byId(id)
      var command = terminalCommand(entry)
      if (command.length > 0) {
        Util.execArgv(["omarchy-launch-tui"].concat(command))
        return
      }
      Util.execArgv(["uwsm-app", "--", "gtk-launch", "--", id + ".desktop"])
    }

    function dockClickMode(desktopId) {
      var id = DockModel.normalizeId(desktopId)
      if (root.desktopClickModes[id]) return root.desktopClickModes[id]
      if (id === "omarchy-terminal" || id === "omarchy-agent") return "new"
      return ""
    }

    function refreshIcons() { root.refreshLocalIconIndex() }
    function refreshVersions() {}
    function version(entry) { return "" }
    function remove(desktopId, name) {
      var id = String(desktopId || "")
      if (!id) return
      appRemovalProc.createObject(root, {
        command: ["bash", "-lc", "exec \"$@\"", "bash", root.omarchyPath + "/bin/omarchy-remove-launcher-entry", id, String(name || id)],
        running: true
      })
    }
  }

  readonly property var appLibrary: root.shell && root.shell.appLibrary ? root.shell.appLibrary : localAppLibrary

  readonly property string position: DockModel.normalizePosition(dockConfig.position)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string baseVisibility: DockModel.normalizeVisibility(dockConfig.visibility, dockConfig.autohide)
  readonly property string visibility: {
    if (baseVisibility === "off") return "off"
    var override = String(pluginSettings.visibilityOverride || "").trim().toLowerCase()
    if (override === "floating") return "floating"
    return baseVisibility
  }

  function setVisibilityMode(mode) {
    if (mode === "floating") {
      root.setPluginSetting("visibilityOverride", "floating")
      if (root.baseVisibility === "off") Util.execDetached("omarchy-dock visibility first-app")
    } else {
      root.setPluginSetting("visibilityOverride", "")
      Util.execDetached("omarchy-dock visibility " + mode)
    }
  }

  readonly property string background: dockConfig.background || (dockConfig.backdrop === false ? "none" : dockConfig.backdrop === true ? "glassy" : "auto")
  readonly property bool blurred: background !== "none" && visibility !== "off"
  onBlurredChanged: Util.execDetached("omarchy-dock sync-glass")

  property var moveScreen: null
  property string moveEdge: ""
  property real moveLength: 0
  property real moveThickness: 0

  property var order: []
  property var pendingPins: null
  onDockConfigChanged: {
    if (!pendingPins && !DockModel.orderKeepsPins(order, DockModel.pinnedIds(dockConfig, defaultDockConfig))) order = []
    pendingPins = null
  }

  // ---- Lumi SystemTray live unread mail counter ----
  readonly property var lumiTrayItem: {
    var items = SystemTray.items.values
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].id === "io.github.Dandiccf.Lumi") return items[i]
    }
    return null
  }

  QsMenuOpener {
    id: lumiMenu
    menu: root.lumiTrayItem ? root.lumiTrayItem.menu : null
  }

  readonly property int lumiUnreadCount: {
    if (!root.lumiTrayItem) return 0
    var children = lumiMenu.children ? lumiMenu.children.values : []
    var groups = [[]]
    var limit = Math.min(children.length, 64)
    for (var i = 0; i < limit; i++) {
      var entry = children[i]
      if (!entry) continue
      if (entry.isSeparator) groups.push([])
      else groups[groups.length - 1].push(entry)
    }
    var mailGroup = groups.length >= 4 ? groups[1] : []
    var summary = mailGroup[0] || null
    if (summary) {
      if (summary.enabled !== true) return 0
      var sm = String(summary.text || "").replace(/[.,\s](?=[0-9]{3}\b)/g, "").match(/[0-9]+/)
      if (sm) return Math.max(1, Number(sm[0]))
      var tm = String(root.lumiTrayItem.tooltipDescription || root.lumiTrayItem.tooltipTitle || "").replace(/[.,\s](?=[0-9]{3}\b)/g, "").match(/[0-9]+/)
      if (tm && Number(tm[0]) > 0) return Number(tm[0])
      return Math.max(1, mailGroup.length - 1)
    }
    var tip = String(root.lumiTrayItem.tooltipDescription || root.lumiTrayItem.tooltipTitle || "").replace(/[.,\s](?=[0-9]{3}\b)/g, "")
    var m = tip.match(/[0-9]+/)
    return (m && Number(m[0]) > 0) ? Number(m[0]) : 0
  }

  // ---- Desktop notifications & urgent window badges ----
  property var appSeenAt: ({})
  property var urgentAddresses: ({})
  property int geometryRevision: 0
  property int monitorRevision: 0

  readonly property var recentNotifications: {
    var live = parseJsonArray(liveNotifsFile.text)
    var hist = parseJsonArray(historyNotifsFile.text)
    var seen = ({})
    var out = []
    function addAll(list) {
      for (var i = 0; i < list.length; i++) {
        var n = list[i]
        if (!n) continue
        var k = String(n.key || (String(n.app || "") + ":" + String(n.ts || i)))
        if (seen[k]) continue
        seen[k] = true
        out.push(n)
      }
    }
    addAll(live)
    addAll(hist)
    return out
  }

  function normToken(s) {
    return String(s || "").trim().toLowerCase().replace(/\.desktop$/, "")
  }

  function itemTokens(item) {
    var tokens = []
    if (!item) return tokens
    var k = normToken(item.key)
    if (k) {
      tokens.push(k)
      var dot = k.lastIndexOf(".")
      if (dot >= 0 && dot < k.length - 1) tokens.push(k.slice(dot + 1))
    }
    var entry = entryFor(item)
    if (entry) {
      var n = normToken(entry.name)
      if (n) tokens.push(n)
      var ic = normToken(entry.icon)
      if (ic) tokens.push(ic)
      var sc = normToken(entry.startupClass)
      if (sc) tokens.push(sc)
    }
    return tokens
  }

  function notifMatchesTokens(notif, tokens) {
    if (!notif || tokens.length === 0) return false
    var gk = normToken(notif.groupKey)
    if (gk.indexOf("app:") === 0) gk = gk.slice(4)
    var app = normToken(notif.app)
    var icon = normToken(notif.appIcon)
    for (var i = 0; i < tokens.length; i++) {
      var t = tokens[i]
      if (!t) continue
      if (t === gk || t === app || t === icon) return true
    }
    return false
  }

  function markAppSeen(key) {
    if (!key) return
    var next = Object.assign({}, root.appSeenAt)
    next[key] = Date.now() / 1000
    root.appSeenAt = next
  }

  function clearUrgentAddress(rawAddr) {
    var addr = String(rawAddr || "").trim().replace(/^0x/i, "").toLowerCase()
    if (!addr || !root.urgentAddresses[addr]) return
    var next = Object.assign({}, root.urgentAddresses)
    delete next[addr]
    root.urgentAddresses = next
  }

  function isUrgent(item) {
    if (!item || !item.windows) return false
    for (var i = 0; i < item.windows.length; i++) {
      var w = item.windows[i]
      if (w.urgent) return true
      var norm = String(w.address || "").trim().replace(/^0x/i, "").toLowerCase()
      if (norm && root.urgentAddresses[norm]) return true
    }
    return false
  }

  function badgeCountFor(item) {
    if (!root.showBadges || !item) return 0
    // Authoritative live unread mail count for Lumi via SystemTray
    if (item.key === "io.github.Dandiccf.Lumi" && root.lumiTrayItem) {
      return root.lumiUnreadCount
    }
    var since = Math.max(root.startEpochSec, Number(root.appSeenAt[item.key] || 0))
    var tokens = itemTokens(item)
    var count = 0
    var notifs = root.recentNotifications
    for (var i = 0; i < notifs.length; i++) {
      var n = notifs[i]
      var ts = Number(n.ts || 0)
      if (ts <= since) continue
      if (notifMatchesTokens(n, tokens)) count++
    }
    if (count === 0 && isUrgent(item)) return 1
    return count
  }

  // ---- Theme-adaptive custom SVG icons for Downloads & Trash ----
  property int dockIconsRev: 0
  property bool hasCustomRenderedIcons: false
  property bool iconRenderQueued: false

  function renderDockIcons() {
    if (dockIconsRenderProc.running) root.iconRenderQueued = true
    else dockIconsRenderProc.running = true
  }

  Process {
    id: dockIconsRenderProc
    command: [root.pluginDir + "/icons/render-icons.sh"]
    onExited: function(code) {
      if (root.iconRenderQueued) {
        root.iconRenderQueued = false
        dockIconsRenderProc.running = true
        return
      }
      checkRenderedIconsProc.running = true
    }
  }

  Process {
    id: checkRenderedIconsProc
    command: ["sh", "-c", "[ -f \"$1/downloads.svg\" ] && echo yes || echo no", "--", root.renderedIconsDir]
    stdout: StdioCollector {
      onStreamFinished: {
        root.hasCustomRenderedIcons = text.trim() === "yes"
        root.dockIconsRev++
        root.queueOpticalScaleProbe()
      }
    }
  }

  Connections {
    target: iconRevisionFile
    function onTextChanged() {
      root.iconOpticalScales = ({})
      root.refreshLocalIconIndex()
      root.renderDockIcons()
    }
  }

  // ---- Bi-directional optical icon size normalization (~84% macOS squircle grid) ----
  property var iconOpticalScales: ({})
  property bool opticalProbeQueued: false

  function iconTokenFromUrl(urlStr) {
    var raw = String(urlStr || "").split("?")[0].trim()
    if (!raw) return ""
    if (raw.indexOf("file://") === 0) {
      try {
        return decodeURIComponent(raw.slice(7))
      } catch (e) {
        return raw.slice(7)
      }
    }
    if (raw.indexOf("image://icon/") === 0) {
      var name = raw.slice(13)
      try {
        name = decodeURIComponent(name)
      } catch (e2) {}
      return name ? ("icon:" + name) : ""
    }
    return raw.charAt(0) === "/" ? raw : ""
  }

  function opticalScaleFor(urlStr) {
    var map = root.iconOpticalScales
    if (!root.opticalNormalize) return 1.0
    var token = root.iconTokenFromUrl(urlStr)
    if (!token) return 1.0
    var s = map[token]
    return (typeof s === "number" && isFinite(s) && s >= 0.75 && s <= 1.2) ? s : 1.0
  }

  function queueOpticalScaleProbe() {
    if (!root.opticalNormalize) return
    opticalProbeTimer.restart()
  }

  Timer {
    id: opticalProbeTimer
    interval: 35
    onTriggered: root.runOpticalScaleProbe()
  }

  function runOpticalScaleProbe() {
    if (!root.opticalNormalize) return
    if (opticalScaleProc.running) {
      root.opticalProbeQueued = true
      return
    }
    var seen = ({})
    var missing = []
    function consider(urlStr) {
      var p = root.iconTokenFromUrl(urlStr)
      if (!p || seen[p] || root.iconOpticalScales[p] !== undefined) return
      seen[p] = true
      missing.push(p)
    }
    for (var i = 0; i < root.items.length; i++) {
      consider(root.iconFor(root.items[i]))
    }
    consider(root.downloadsIconSource)
    consider(root.trashIconSource)
    if (missing.length === 0) return
    opticalScaleProc.command = ["python3", root.pluginDir + "/icons/optical-scales.py", root.opticalCachePath, root.vertical ? "v" : "h"].concat(missing)
    opticalScaleProc.running = true
  }

  Process {
    id: opticalScaleProc
    stdout: StdioCollector {
      onStreamFinished: {
        var measured = root.parseJsonObject(text)
        var keys = Object.keys(measured)
        if (keys.length > 0) {
          root.iconOpticalScales = Object.assign({}, root.iconOpticalScales, measured)
        }
      }
    }
    onExited: {
      if (root.opticalProbeQueued) {
        root.opticalProbeQueued = false
        opticalProbeTimer.restart()
      }
    }
  }

  readonly property string downloadsIconSource: {
    var _rev = root.dockIconsRev
    if (root.hasCustomRenderedIcons) {
      return Util.fileUrl(root.renderedIconsDir + "/downloads.svg") + "?rev=" + _rev
    }
    return root.iconByName(["folder-download", "folder-downloads", "folder"])
  }

  readonly property string trashIconSource: {
    var _rev = root.dockIconsRev
    var full = root.trashCount > 0
    if (root.hasCustomRenderedIcons) {
      var file = full ? "trash-full.svg" : "trash-empty.svg"
      return Util.fileUrl(root.renderedIconsDir + "/" + file) + "?rev=" + _rev
    }
    return root.iconByName(full ? ["user-trash-full", "user-trash"] : ["user-trash"])
  }

  // ---- Downloads stack & Trash monitoring ----
  property var downloadEntries: []
  property string downloadsDir: root.homeDir + "/Downloads"
  property int trashCount: 0
  property string trashError: ""
  property string emptyTrashStderr: ""

  function refreshStacks() {
    if (!root.showStacks) return
    if (!downloadsProc.running) downloadsProc.running = true
    if (!trashProc.running) trashProc.running = true
  }

  function openDownload(path) {
    if (!path) return
    root.holdNoWarp(1800)
    Util.execArgv(["xdg-open", String(path)])
  }

  function openDownloadsFolder() {
    root.holdNoWarp(1800)
    Util.execArgv(["xdg-open", root.downloadsDir])
  }

  function openTrash() {
    root.holdNoWarp(1800)
    Util.execArgv(["gio", "open", "trash:///"])
  }

  function emptyTrash() {
    if (emptyTrashProc.running) return
    root.trashError = ""
    root.emptyTrashStderr = ""
    trashErrorClearTimer.stop()
    emptyTrashProc.running = true
  }

  Process {
    id: downloadsProc
    command: [
      "python3", "-c",
      "import os, json, subprocess\nd = os.path.expanduser('~/Downloads')\ntry:\n  r = subprocess.run(['xdg-user-dir', 'DOWNLOAD'], capture_output=True, text=True, timeout=1)\n  cand = r.stdout.strip()\n  if cand and os.path.isdir(cand): d = cand\nexcept Exception: pass\nout = []\nif os.path.isdir(d):\n  entries = []\n  for name in os.listdir(d):\n    if name.startswith('.'): continue\n    p = os.path.join(d, name)\n    try:\n      st = os.lstat(p)\n      entries.append((st.st_mtime, name, p, os.path.isdir(p), st.st_size))\n    except OSError: pass\n  entries.sort(reverse=True)\n  for mtime, name, p, is_dir, sz in entries[:12]:\n    if is_dir: sz_s = ''\n    elif sz < 1024: sz_s = f'{sz} B'\n    elif sz < 1048576: sz_s = f'{sz/1024:.0f} KB'\n    elif sz < 1073741824: sz_s = f'{sz/1048576:.1f} MB'\n    else: sz_s = f'{sz/1073741824:.1f} GB'\n    out.append({'name': name, 'path': p, 'isDir': is_dir, 'size': sz_s})\nprint(json.dumps({'dir': d, 'entries': out}))"
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        var res = root.parseJsonObject(text)
        if (res.dir) root.downloadsDir = String(res.dir)
        root.downloadEntries = Array.isArray(res.entries) ? res.entries : []
      }
    }
  }

  Process {
    id: trashProc
    command: [
      "sh", "-c",
      "dir=\"${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files\"; [ -d \"$dir\" ] && ls -A1 \"$dir\" 2>/dev/null | wc -l || echo 0"
    ]
    stdout: StdioCollector {
      onStreamFinished: {
        var n = parseInt(text.trim(), 10)
        root.trashCount = isFinite(n) && n >= 0 ? n : 0
      }
    }
  }

  Process {
    id: emptyTrashProc
    command: ["gio", "trash", "--empty"]
    stderr: StdioCollector {
      onStreamFinished: root.emptyTrashStderr = String(text || "").trim()
    }
    onExited: function(exitCode) {
      root.refreshStacks()
      if (exitCode !== 0) {
        var detail = root.emptyTrashStderr || ("gio trash --empty failed (exit " + exitCode + ")")
        root.trashError = detail
        trashErrorClearTimer.restart()
        console.warn("dock: emptyTrash failed:", detail)
        Util.execArgv([
          "notify-send", "-u", "normal", "-a", "Enhanced Dock",
          Strings.tr(Commons.I18n.language, "emptyTrashFailed"),
          detail
        ])
      } else {
        root.trashError = ""
      }
    }
  }

  Timer {
    id: trashErrorClearTimer
    interval: 15000
    repeat: false
    onTriggered: root.trashError = ""
  }

  Timer {
    id: stackPollTimer
    interval: 12000
    repeat: true
    running: root.showStacks
    onTriggered: root.refreshStacks()
  }

  // ---- Desktop entry matching & dock items ----
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: entry.id, startupClass: entry.startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries) || DockModel.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  readonly property int activeWorkspaceId: {
    var m = Hyprland.focusedMonitor
    return m && m.activeWorkspace ? m.activeWorkspace.id : -1
  }

  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
    var _geom = root.geometryRevision
    var pinned = (root.pendingPins || DockModel.pinnedIds(dockConfig, defaultDockConfig)).filter(function(id) {
      return !!DesktopEntries.byId(id)
    })

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var hyprWin = toplevels[i]
      var toplevel = hyprWin.wayland
      if (!toplevel || !toplevel.appId) continue
      var workspace = hyprWin.workspace
      var minimized = !!workspace && DockModel.isMinimizedWorkspace(workspace.name)
      if (toplevel.parent && !minimized) continue
      var entry = root.entryForAppId(toplevel.appId)
      var ipc = hyprWin.lastIpcObject
      var focusHistoryID = (ipc && typeof ipc.focusHistoryID === "number" && isFinite(ipc.focusHistoryID))
        ? ipc.focusHistoryID : 999999
      windows.push({
        key: entry ? DockModel.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        workspaceName: workspace ? String(workspace.name || workspace.id) : "",
        minimized: minimized,
        urgent: !!(ipc && ipc.urgent),
        focusHistoryID: focusHistoryID,
        address: hyprWin.address,
        toplevel: toplevel
      })
    }

    var built = DockModel.orderItems(DockModel.buildItems(pinned, windows), root.order)
    if (root.isolateWorkspace && root.activeWorkspaceId >= 1) {
      var ws = root.activeWorkspaceId
      built = built.filter(function(item) {
        if (item.pinned) return true
        for (var k = 0; k < item.windows.length; k++) {
          if (item.windows[k].minimized || item.windows[k].workspaceId === ws) return true
        }
        return false
      })
    }
    return built
  }

  readonly property int pinnedCount: DockModel.pinnedCount(root.items)
  readonly property int separatorIndex: root.showSeparator ? DockModel.separatorIndex(root.items) : -1

  readonly property var itemsByKey: {
    var byKey = {}
    for (var i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  property alias itemModel: itemModel
  ListModel { id: itemModel }

  onItemsChanged: {
    syncItemModel()
    queueOpticalScaleProbe()
  }
  onOpticalNormalizeChanged: if (opticalNormalize) queueOpticalScaleProbe()
  onVerticalChanged: {
    iconOpticalScales = ({})
    queueOpticalScaleProbe()
  }
  onTrashCountChanged: queueOpticalScaleProbe()

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // Launching pulse/bounce tracking
  property var launches: ({})
  readonly property int launchTimeout: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var next = {}
    var changed = false
    var now = Date.now()
    for (var key in root.launches) {
      var launch = root.launches[key]
      var item = root.itemsByKey[key]
      var windows = item ? item.windows.length : 0
      if (windows > launch.windows || now - launch.at > root.launchTimeout) changed = true
      else next[key] = launch
    }
    if (changed) {
      root.launches = next
      if (Object.keys(next).length === 0 && root.noWarpHeld) {
        // Keep no_warps briefly past window map so late focus events don't warp.
        noWarpReleaseTimer.interval = 350
        noWarpReleaseTimer.restart()
      }
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  Connections {
    target: root.shell ? root.shell.bar : null
    ignoreUnknownSignals: true
    function onActivePopoutChanged() {
      if (root.shell.bar.activePopout && Object.keys(root.launches).length > 0) root.launches = ({})
    }
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function displayNameFor(item) {
    if (!item) return ""
    var entry = entryFor(item)
    if (entry && entry.name) return String(entry.name)
    return DockModel.fallbackName(item.key)
  }

  function actionsFor(item) {
    var entry = entryFor(item)
    if (!entry || !entry.actions) return []
    var out = []
    for (var i = 0; i < entry.actions.length; i++) {
      var act = entry.actions[i]
      if (act && act.name) out.push(act)
    }
    return out
  }

  function runAction(action) {
    if (!action) return
    root.holdNoWarp(2500)
    try {
      action.execute()
    } catch (e) {
      console.warn("dock: desktop action failed:", e)
    }
  }

  function iconFor(item) {
    var entry = entryFor(item)
    var candidates = DockModel.iconCandidates(entry ? entry.icon : "", item ? item.key : "")
    if (root.appLibrary) return root.appLibrary.iconSource(candidates)
    for (var i = 0; i < candidates.length; i++) {
      var themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function iconByName(candidates) {
    if (root.appLibrary) return root.appLibrary.iconSource(candidates)
    var list = Array.isArray(candidates) ? candidates : [candidates]
    for (var i = 0; i < list.length; i++) {
      var themed = Quickshell.iconPath(list[i], true)
      if (themed && themed.length > 0) return themed
    }
    return Quickshell.iconPath("folder", true)
  }

  function launch(item) {
    var entry = entryFor(item)
    if (!entry) return
    root.keepRevealedUntil = Date.now() + 800
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    root.launchEntry(entry)
  }

  function launchEntry(entry) {
    if (!entry || !root.appLibrary) return
    root.holdNoWarp(root.launchTimeout)
    root.appLibrary.launch(entry.id, entry.name)
  }

  function activate(item) {
    if (!item) return
    root.markAppSeen(item.key)
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    // Always focus/cycle existing running windows on left-click (macOS / GNOME behavior)
    // instead of spawning duplicate windows for Terminal / Agent apps. Middle-click,
    // right-click "New Window", and the hover preview "+" button remain for fresh windows.
    var mode = root.isolateWorkspace ? "workspace" : ""

    if (root.clickActiveMinimizes && item.windows.length === 1) {
      var only = item.windows[0]
      if (!only.minimized && only.toplevel && only.toplevel.activated) {
        root.minimizeWindow(only)
        return
      }
    }
    var index = DockModel.pickClickWindow(mode, item.windows.map(function(window) {
      return {
        workspaceId: window.workspaceId,
        minimized: window.minimized,
        activated: window.toplevel.activated,
        focusHistoryID: window.focusHistoryID
      }
    }), workspaceId)
    if (index < 0) {
      root.launch(item)
      return
    }
    root.bringForward(item.windows[index])
  }

  function cycleWindow(item, delta) {
    if (!item || !item.windows || item.windows.length === 0) return
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var index = DockModel.pickWindow(item.windows.map(function(window) {
      return {
        workspaceId: window.workspaceId,
        minimized: window.minimized,
        activated: window.toplevel.activated,
        focusHistoryID: window.focusHistoryID
      }
    }), workspaceId, delta < 0 ? -1 : 1)
    if (index >= 0) root.bringForward(item.windows[index])
  }

  // Temporarily suppresses Hyprland cursor warping while the dock launches or
  // focuses windows, so clicking an icon in the dock leaves the mouse pointer
  // right where the user clicked instead of jumping into the window.
  property bool noWarpHeld: false
  // Timestamp (ms) until which a dock-initiated window activation or launch
  // keeps an auto-hiding dock revealed across a workspace switch so the dock
  // stays right under the user's pointer on the clicked icon.
  property double keepRevealedUntil: 0

  function holdNoWarp(durationMs) {
    if (!root.noWarpHeld) {
      root.noWarpHeld = true
      Hyprland.dispatch(`function()
        if _G._omarchy_dock_prev_no_warps == nil then
          _G._omarchy_dock_prev_no_warps = hl.get_config("cursor.no_warps")
        end
        hl.config({ cursor = { no_warps = true } })
      end`)
    }
    noWarpReleaseTimer.interval = Math.max(300, Number(durationMs) || 2000)
    noWarpReleaseTimer.restart()
  }

  function releaseNoWarp() {
    noWarpReleaseTimer.stop()
    root.noWarpHeld = false
    Hyprland.dispatch(`function()
      if _G._omarchy_dock_prev_no_warps ~= nil then
        local prev = _G._omarchy_dock_prev_no_warps
        _G._omarchy_dock_prev_no_warps = nil
        hl.config({ cursor = { no_warps = prev } })
      end
    end`)
  }

  Timer {
    id: noWarpReleaseTimer
    interval: 1500
    repeat: false
    onTriggered: {
      if (Object.keys(root.launches).length > 0) {
        noWarpReleaseTimer.interval = 500
        noWarpReleaseTimer.restart()
        return
      }
      root.releaseNoWarp()
    }
  }

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (var i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  Component.onDestruction: {
    flushNoAnimUnsets()
    releaseNoWarp()
  }

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  function normalizedAddress(win) {
    var address = String(win && win.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    return /^0x[0-9a-f]+$/i.test(address) ? address : ""
  }

  function bringForward(window) {
    if (!window) return
    root.keepRevealedUntil = Date.now() + 800
    if (window.key) root.markAppSeen(window.key)
    root.clearUrgentAddress(window.address)
    var address = normalizedAddress(window)
    if (!address) {
      if (window.toplevel) {
        root.holdNoWarp(350)
        window.toplevel.activate()
      }
      return
    }
    var restoreWorkspace = -1
    if (window.minimized) {
      var monitor = Hyprland.focusedMonitor
      restoreWorkspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(restoreWorkspace >= 1)) return
    }
    Hyprland.dispatch(`function()
      local prev_nw = hl.get_config("cursor.no_warps")
      local prev_ws = hl.get_config("cursor.warp_on_change_workspace")
      hl.config({ cursor = { no_warps = true, warp_on_change_workspace = 0 } })
      local ok, err = pcall(function()
        local target = "address:${address}"
        if ${restoreWorkspace >= 1 ? "true" : "false"} then
          hl.dispatch(hl.dsp.window.set_prop({ prop = "no_anim", value = "1", window = target }))
          hl.dispatch(hl.dsp.window.move({ workspace = "${restoreWorkspace}", window = target }))
        end
        hl.dispatch(hl.dsp.focus({ window = target }))
        local w = hl.get_window(target)
        if w and w.floating then
          hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = w }))
        end
      end)
      hl.config({ cursor = { no_warps = prev_nw, warp_on_change_workspace = prev_ws } })
      if not ok then error(err) end
    end`)
    if (restoreWorkspace >= 1) scheduleNoAnimUnset(address)
  }

  function minimizeWindow(window) {
    if (!window || window.minimized) return
    var address = normalizedAddress(window)
    if (!address) return
    Util.execDetached("omarchy-hyprland-window-minimize " + Util.shellQuote(address))
  }

  function minimizeAll(item) {
    if (!item || !item.windows) return
    for (var i = 0; i < item.windows.length; i++) {
      if (!item.windows[i].minimized) root.minimizeWindow(item.windows[i])
    }
  }

  function closeWindow(window) {
    if (window && window.toplevel) window.toplevel.close()
  }

  function quit(item) {
    if (!item) return
    var windows = item.windows.slice()
    for (var i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  function openApps() {
    if (root.shell) root.shell.hide("omarchy.menu")
    appGrid.open()
  }

  function closeApps() {
    if (appGrid.opened) appGrid.close()
  }

  readonly property var pinnedKeys: root.pendingPins || DockModel.pinnedIds(root.dockConfig, root.defaultDockConfig)

  function isPinned(key) {
    return root.pinnedKeys.indexOf(key) >= 0
  }

  function placeAt(key, index) {
    if (!key) return
    root.order = DockModel.orderWithKeyAt(root.shownKeys(), key, index)
    var pinned = {}
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[key] = true
    root.savePins(DockModel.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  function savePins(pins) {
    root.pendingPins = pins
    Util.execDetached("omarchy-dock pinned " + pins.map(function(id) { return Util.shellQuote(id) }).join(" "))
  }

  function moveItem(fromIndex, toIndex, pinIntoHub) {
    var keys = root.shownKeys()
    var key = keys[fromIndex]
    if (!key) return
    var item = root.itemFor(key)
    var wasPinned = !!(item && item.pinned)
    var pCount = root.pinnedCount
    if (wasPinned) {
      if (fromIndex === toIndex) return
      var clamped = Math.max(0, Math.min(Math.max(0, pCount - 1), toIndex))
      root.placeAt(key, clamped)
    } else if (pinIntoHub || toIndex < pCount) {
      var pinTarget = Math.max(0, Math.min(pCount, toIndex))
      root.placeAt(key, pinTarget)
    } else {
      if (fromIndex === toIndex) return
      root.order = DockModel.orderWithKeyAt(keys, key, toIndex)
    }
  }

  function pinAt(key, index) {
    var from = root.shownKeys().indexOf(key)
    var target = from >= 0 && from < index ? index - 1 : index
    target = Math.max(0, Math.min(root.pinnedCount, target))
    root.placeAt(key, target)
  }

  function setPinned(key, pinned) {
    if (!key) return
    if (pinned) {
      root.placeAt(key, root.pinnedCount)
    } else {
      root.pendingPins = root.pinnedKeys.filter(function(other) { return other !== key })
      Util.execDetached("omarchy-dock unpin " + Util.shellQuote(key))
    }
  }

  // ---- Workspace layout tracking ("floating", "dwindle", "scrolling") ----
  property var modes: ({})
  property var readModes: ({})
  property var pendingModes: []
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function isFloating(workspaceId) {
    return root.modes[workspaceId] === "floating"
  }

  function readMode(workspaceId) {
    if (!(workspaceId >= 1) || root.readModes[workspaceId]) return
    root.readModes[workspaceId] = true
    root.pendingModes.push(workspaceId)
    root.readNextMode()
  }

  function readNextMode() {
    if (modeProc.running || root.pendingModes.length === 0) return
    root.modeProcWorkspace = root.pendingModes.shift()
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(root.modeProcWorkspace)]
    modeProc.running = true
  }

  function refresh() {
    root.readModes = ({})
    root.pendingModes = []
    root.modeGeneration++
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      if (monitors[i].activeWorkspace) root.readMode(monitors[i].activeWorkspace.id)
    }
    var workspaces = Hyprland.workspaces.values
    for (var j = 0; j < workspaces.length; j++) root.readMode(workspaces[j].id)
  }

  Component.onCompleted: {
    releaseNoWarp()
    desktopEntryScanProc.running = true
    refreshLocalIconIndex()
    renderDockIcons()
    refresh()
    syncItemModel()
    refreshStacks()
    Util.execDetached("omarchy-dock sync-glass")
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        if (root.modeProcGeneration !== root.modeGeneration) return
        if (!mode) {
          delete root.readModes[root.modeProcWorkspace]
          return
        }
        var next = Object.assign({}, root.modes)
        next[root.modeProcWorkspace] = mode
        root.modes = next
      }
    }
    onExited: Qt.callLater(root.readNextMode)
  }

  Timer {
    id: geometryRefreshTimer
    interval: 80
    repeat: false
    onTriggered: {
      Hyprland.refreshToplevels()
      root.geometryRevision++
    }
  }

  Timer {
    id: monitorResyncTimer
    interval: 250
    repeat: false
    onTriggered: {
      Hyprland.refreshMonitors()
      Hyprland.refreshWorkspaces()
      Hyprland.refreshToplevels()
      root.monitorRevision++
      root.refresh()
    }
  }

  Connections {
    target: Hyprland.monitors
    function onValuesChanged() {
      root.monitorRevision++
      root.refresh()
    }
  }

  Connections {
    target: Hyprland.workspaces
    function onValuesChanged() {
      var workspaces = Hyprland.workspaces.values
      for (var i = 0; i < workspaces.length; i++) root.readMode(workspaces[i].id)
    }
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      var data = event && event.data !== undefined ? String(event.data).trim() : ""
      if (name === "configreloaded") {
        root.refresh()
      } else if (name === "monitoradded" || name === "monitoraddedv2" || name === "monitorremoved" || name === "monitorremovedv2" || name === "focusedmon" || name === "focusedmonv2") {
        monitorResyncTimer.restart()
      } else if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
        root.geometryRevision++
      } else if (name === "urgent") {
        var addr = data.replace(/^0x/i, "").toLowerCase()
        if (addr) {
          var nextU = Object.assign({}, root.urgentAddresses)
          nextU[addr] = true
          root.urgentAddresses = nextU
        }
        geometryRefreshTimer.restart()
      } else if (name === "activewindowv2") {
        root.clearUrgentAddress(data)
        // Mark the newly focused app as seen to clear its notification badge.
        var toplevels = Hyprland.toplevels.values
        var normFocus = data.replace(/^0x/i, "").toLowerCase()
        for (var i = 0; i < toplevels.length; i++) {
          var hw = toplevels[i]
          if (String(hw.address || "").replace(/^0x/i, "").toLowerCase() === normFocus) {
            if (hw.wayland && hw.wayland.appId) {
              var entry = root.entryForAppId(hw.wayland.appId)
              var k = entry ? DockModel.standInKey(entry.id, entry.categories, root.pinnedKeys) : hw.wayland.appId
              root.markAppSeen(k)
            }
            break
          }
        }
        geometryRefreshTimer.restart()
      } else if (name === "openwindow" || name === "closewindow" || name === "movewindow" || name === "movewindowv2" || name === "changefloatingmode" || name === "workspacev2") {
        geometryRefreshTimer.restart()
      }
    }
  }

  ShellIpc {
    target: "omarchy.dock"

    function refresh(): void { root.refresh() }
    function apps(): void { appGrid.opened ? appGrid.close() : root.openApps() }
    function status(): string {
      var windows = []
      for (var i = 0; i < docks.instances.length; i++) {
        var w = docks.instances[i]
        windows.push({
          screen: w.screen ? w.screen.name : "",
          monitorName: w.monitor ? String(w.monitor.name || "") : "",
          workspaceId: w.workspaceId,
          mode: root.modes[w.workspaceId] || "",
          floating: w.floating,
          occupied: w.occupied,
          overlapped: w.windowOverlapsDock,
          fullscreenMode: w.fullscreenMode,
          present: w.present,
          visible: w.visible,
          autohide: w.autohide,
          revealed: w.revealed,
          tucked: w.tucked,
          contentShown: w.contentShown
        })
      }
      return JSON.stringify({
        visibility: root.visibility,
        baseVisibility: root.baseVisibility,
        indicatorStyle: root.indicatorStyle,
        lumiUnreadCount: root.lumiUnreadCount,
        trashCount: root.trashCount,
        downloadsCount: root.downloadEntries.length,
        appGridEntries: root.appLibrary ? root.appLibrary.sortedEntries("").length : 0,
        modes: root.modes,
        windows: windows
      })
    }
  }

  function dockOn(screen) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) return windows[i]
    }
    return null
  }

  function moveExternalDrag(screen, x, y) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) windows[i].moveExternalDrag(x, y)
      else windows[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key) {
    var target = root.dockOn(screen)
    if (target) target.dropExternalDrag(x, y, key)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) windows[i].endExternalDrag()
  }

  Variants {
    id: docks
    model: Quickshell.screens

    delegate: Component {
      DockWindow {
        required property var modelData

        screen: modelData
        dock: root
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      DockMovePreview {
        required property var modelData

        screen: modelData
        showOn: modelData
        dock: root
      }
    }
  }

  AppGrid {
    id: appGrid
    appLibrary: root.appLibrary
    dock: root
  }
}
