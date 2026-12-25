import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel

// Enhanced Omarchy app dock: pinned Hub + separate unpinned running apps area,
// hover info & interactive window picker, Fedora-style multi-window dots,
// floating-only visibility mode, hover magnification, and quick actions.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string homeDir: Quickshell.env("HOME")
  property string omarchyPath: Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy"
  readonly property string pluginDir: homeDir + "/.config/omarchy/plugins/" + (manifest && manifest.id ? manifest.id : "dandiccf.dock")
  readonly property string settingsPath: pluginDir + "/settings.json"
  readonly property string userIconsPath: (Quickshell.env("XDG_DATA_HOME") || (homeDir + "/.local/share")) + "/icons/"

  // Cloned plugins receive the capability-scoped PluginShellApi which does not
  // expose shellConfig or defaultsConfig directly, so we watch shell.json and
  // defaults directly to stay 100% in sync with `omarchy dock ...` commands.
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
    path: root.userIconsPath + "icons.revision"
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

  readonly property var userShellConfig: root.shell && root.shell.shellConfig
    ? root.shell.shellConfig
    : parseJsonObject(userShellConfigFile.text)

  readonly property var defaultShellConfig: root.shell && root.shell.defaultsConfig
    ? root.shell.defaultsConfig
    : parseJsonObject(defaultShellConfigFile.text)

  readonly property var dockConfig: userShellConfig && userShellConfig.dock ? userShellConfig.dock : ({})
  readonly property var defaultDockConfig: defaultShellConfig && defaultShellConfig.dock ? defaultShellConfig.dock : ({})

  // Plugin-local settings (stored in settings.json inside this plugin folder
  // so shell.json never receives unknown keys that could interfere with updates).
  readonly property var defaultPluginSettings: ({
    visibilityOverride: "floating",
    iconSize: 36,
    magnification: "subtle",
    indicatorStyle: "dots",
    showWindowPopover: true,
    showSeparator: true,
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
    return (isFinite(s) && s >= 24 && s <= 72) ? Math.round(s) : 36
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
  readonly property bool showSeparator: pluginSettings.showSeparator !== false
  readonly property bool scrollToCycle: pluginSettings.scrollToCycle !== false
  readonly property bool clickActiveMinimizes: pluginSettings.clickActiveMinimizes === true

  // Built-in AppLibrary fallback for cloned service plugins (where
  // PluginShellApi does not inject shell.appLibrary).
  QtObject {
    id: localAppLibrary

    signal appsChanged()
    signal removalNeedsTerminal()

    readonly property string themeRev: String(iconRevisionFile.text || "").trim()

    function entryName(entry) {
      return entry ? String(entry.name || entry.id || "") : ""
    }

    function entrySubtext(entry) {
      return entry ? String(entry.genericName || entry.comment || "") : ""
    }

    function iconSource(icon) {
      var rev = themeRev
      function lookup(name) {
        var value = String(name || "").trim()
        if (value.length === 0) return ""
        if (value.indexOf("file://") === 0 || value.indexOf("image://") === 0) return value
        if (value.charAt(0) === "/") {
          return Util.fileUrl(value) + (rev && value.indexOf(root.userIconsPath) === 0 ? "?theme=" + rev : "")
        }
        var themed = Quickshell.iconPath(value, true)
        if (themed && themed.length > 0) {
          if (rev && themed.indexOf(root.userIconsPath) >= 0) return themed + "?theme=" + rev
          return themed
        }
        return ""
      }
      var candidates = Array.isArray(icon) ? icon : [icon]
      for (var i = 0; i < candidates.length; i++) {
        var resolved = lookup(candidates[i])
        if (resolved.length > 0) return resolved
      }
      return Quickshell.iconPath("application-x-executable", true)
    }

    function sortedEntries(query) {
      var q = String(query || "").trim().toLowerCase()
      var values = DesktopEntries.applications.values
      var out = []
      for (var i = 0; i < values.length; i++) {
        var e = values[i]
        if (!e || e.noDisplay) continue
        if (q.length > 0) {
          var hay = (String(e.name || "") + " " + String(e.genericName || "") + " " + String(e.comment || "") + " " + String(e.id || "")).toLowerCase()
          if (hay.indexOf(q) < 0) continue
        }
        out.push(e)
      }
      out.sort(function(a, b) {
        return String(a.name || a.id || "").localeCompare(String(b.name || b.id || ""))
      })
      return out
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
      var id = String(desktopId || "")
      if (id === "omarchy-terminal" || id === "omarchy-agent") return "new"
      return ""
    }

    function refreshIcons() {}
    function refreshVersions() {}
    function version(entry) { return "" }
    function remove(desktopId, name) {}
  }

  readonly property var appLibrary: root.shell && root.shell.appLibrary ? root.shell.appLibrary : localAppLibrary

  readonly property string position: DockModel.normalizePosition(dockConfig.position)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string baseVisibility: DockModel.normalizeVisibility(dockConfig.visibility, dockConfig.autohide)
  // If shell.json turns the dock completely off, honor that; otherwise apply
  // our local visibilityOverride (e.g. "floating") when configured.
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

  // Auto unless set to glassy or none, or turned on or off as the
  // backdrop it used to be.
  readonly property string background: dockConfig.background || (dockConfig.backdrop === false ? "none" : dockConfig.backdrop === true ? "glassy" : "auto")
  readonly property bool blurred: background !== "none" && visibility !== "off"
  onBlurredChanged: Util.execDetached("omarchy-dock sync-glass")

  // A dock being dragged by its apps button: the screen it is on, the edge it
  // would land on, and its size, for the outline that previews the move.
  property var moveScreen: null
  property string moveEdge: ""
  property real moveLength: 0
  property real moveThickness: 0

  // The dock's order for the session, as desktop ids.
  property var order: []
  property var pendingPins: null
  onDockConfigChanged: {
    if (!pendingPins && !DockModel.orderKeepsPins(order, DockModel.pinnedIds(dockConfig, defaultDockConfig))) order = []
    pendingPins = null
  }

  // Entries that can claim a terminal app's window.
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

  // Entries that name a web app's window.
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

  // Pinned apps (Hub) come first, followed by unpinned running apps in their
  // own separate area.
  readonly property var items: {
    var appsRevision = DesktopEntries.applications.values.length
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
      windows.push({
        key: entry ? DockModel.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        workspaceName: workspace ? String(workspace.name || workspace.id) : "",
        minimized: minimized,
        address: hyprWin.address,
        toplevel: toplevel
      })
    }

    return DockModel.orderItems(DockModel.buildItems(pinned, windows), root.order)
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

  onItemsChanged: syncItemModel()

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

  // An app launched from the dock pulses until a new window shows up or 10s pass.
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
    if (changed) root.launches = next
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

  function launch(item) {
    var entry = entryFor(item)
    if (!entry) return
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    root.launchEntry(entry)
  }

  function launchEntry(entry) {
    if (entry && root.appLibrary) root.appLibrary.launch(entry.id, entry.name)
  }

  function activate(item) {
    if (!item) return
    var monitor = Hyprland.focusedMonitor
    var workspaceId = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
    var mode = root.appLibrary && typeof root.appLibrary.dockClickMode === "function"
      ? root.appLibrary.dockClickMode(item.key) : ""
    // Optional GNOME-style toggle: clicking an already-focused single-window app minimizes it.
    if (root.clickActiveMinimizes && mode !== "new" && item.windows.length === 1) {
      var only = item.windows[0]
      if (!only.minimized && only.toplevel && only.toplevel.activated) {
        root.minimizeWindow(only)
        return
      }
    }
    var index = DockModel.pickClickWindow(mode, item.windows.map(function(window) {
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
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
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
    }), workspaceId, delta < 0 ? -1 : 1)
    if (index >= 0) root.bringForward(item.windows[index])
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

  Component.onDestruction: flushNoAnimUnsets()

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

  // A minimized window first comes back to the workspace in front of the user.
  function bringForward(window) {
    if (!window) return
    var address = normalizedAddress(window)
    if (!address) {
      if (window.toplevel) window.toplevel.activate()
      return
    }
    var target = "window = \"address:" + address + "\""
    if (window.minimized) {
      var monitor = Hyprland.focusedMonitor
      var workspace = monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
      if (!(workspace >= 1)) return
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + workspace + "\", " + target + " })")
      scheduleNoAnimUnset(address)
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch(`function()
      local window = hl.get_window("address:${address}")
      if window and window.floating then
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = window }))
      end
    end`)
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

  // Moves an app to a slot in the dock's order, pinning it there; the pins are
  // saved in the new order.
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

  // Dragging within the pinned Hub reorders pins; dragging an unpinned app into
  // the Hub pins it at that slot (macOS style); dragging an unpinned app within
  // the unpinned section just reorders it there without pinning it.
  function moveItem(fromIndex, toIndex) {
    if (fromIndex === toIndex) return
    var keys = root.shownKeys()
    var key = keys[fromIndex]
    if (!key) return
    var item = root.itemFor(key)
    var wasPinned = !!(item && item.pinned)
    var pCount = root.pinnedCount
    if (wasPinned) {
      var clamped = Math.max(0, Math.min(Math.max(0, pCount - 1), toIndex))
      root.placeAt(key, clamped)
    } else if (toIndex < pCount) {
      root.placeAt(key, toIndex)
    } else {
      root.order = DockModel.orderWithKeyAt(keys, key, toIndex)
    }
  }

  // An app dropped before the slot at index, counted as the slots stand.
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

  // Workspace layout tracking ("floating", "dwindle", "scrolling", etc.).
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
    refresh()
    syncItemModel()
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
      if (name === "configreloaded") root.refresh()
      else if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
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
          workspaceId: w.workspaceId,
          mode: root.modes[w.workspaceId] || "",
          floating: w.floating,
          occupied: w.occupied,
          fullscreenMode: w.fullscreenMode,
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
