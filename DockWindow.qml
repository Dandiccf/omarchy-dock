import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel
import "DockStrings.js" as Strings

// One screen's enhanced dock:
// - Floating-only visibility mode + Intellihide (dodge overlapping floating windows)
// - Live Wayland window preview cards (ScreencopyView) + text fallback picker
// - Fedora GNOME multi-window running dots + focused app backdrop
// - macOS Pinned Hub | Running Apps | Downloads Stack & Trash with live drag-to-resize dividers
// - Unread mail (Lumi SystemTray) & desktop notification / urgent badges
// - macOS launch & attention bounce, drag-off-dock to unpin, workspace isolation, EN/DE i18n
PanelWindow {
  id: window
  visible: window.present
  Binding { target: window.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: window.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

  property var dock: null

  function tr(key, arg1) {
    return Strings.tr(Commons.I18n.language, key, arg1)
  }

  readonly property string position: dock ? dock.position : "bottom"
  readonly property bool vertical: dock ? dock.vertical : false
  readonly property var monitor: {
    var _tick = window.monitorResolveTick
    var _rev = dock ? dock.monitorRevision : 0
    var _mons = Hyprland.monitors.values
    var _focused = Hyprland.focusedMonitor
    var sName = screen ? String(screen.name || "") : ""
    var direct = screen ? Hyprland.monitorFor(screen) : null
    if (direct) return direct
    if (sName) {
      for (var i = 0; i < _mons.length; i++) {
        if (_mons[i] && String(_mons[i].name || "") === sName) return _mons[i]
      }
    }
    if (_mons.length === 1 && sName !== "" && sName !== "FALLBACK") return _mons[0]
    return null
  }
  property int monitorResolveTick: 0
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1

  // Self-healing monitor/workspace rebind after OLED/DPMS sleep or HDMI/DP hotplug.
  // Automatically stops (0% CPU) as soon as monitor & active workspace resolve.
  Timer {
    id: monitorRecoverTimer
    interval: 500
    repeat: true
    running: !!window.screen && String(window.screen.name || "") !== "" && (!window.monitor || window.workspaceId < 1)
    onTriggered: {
      Hyprland.refreshMonitors()
      Hyprland.refreshWorkspaces()
      window.monitorResolveTick++
      if (window.dock) window.dock.refresh()
    }
  }
  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  function covered() {
    return currentFullscreenMode() >= 2
  }

  readonly property bool floating: !!dock && dock.isFloating(workspaceId)
  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }

  // Intellihide: checks if any visible window on this floating workspace
  // intersects the dock's resting shelf rectangle.
  property int dodgeTick: 0
  readonly property bool windowOverlapsDock: {
    var _rev = dock ? dock.geometryRevision : 0
    var _tick = window.dodgeTick
    if (!dock || !dock.dodgeWindows || !floating || workspaceId < 1 || !screen) return false
    var mIpc = monitor && monitor.lastIpcObject ? monitor.lastIpcObject : null
    var mx = mIpc && mIpc.x !== undefined ? mIpc.x : 0
    var my = mIpc && mIpc.y !== undefined ? mIpc.y : 0
    var reserved = mIpc && mIpc.reserved ? mIpc.reserved : [0, 0, 0, 0]
    var dw = window.vertical
      ? Math.max(window.slotDepth, slots.implicitWidth)
      : Math.max(window.slotSpan * 2, slots.implicitWidth)
    var dh = window.vertical
      ? Math.max(window.slotSpan * 2, slots.implicitHeight)
      : Math.max(window.slotDepth, slots.implicitHeight)
    var dx = 0
    var dy = 0
    if (window.position === "bottom") {
      dx = (screen.width - dw) / 2
      dy = screen.height - (reserved[3] || 0) - dh + window.shelfInset
    } else if (window.position === "top") {
      dx = (screen.width - dw) / 2
      dy = (reserved[1] || 0) + window.shelfInset
    } else if (window.position === "left") {
      dx = (reserved[0] || 0) + window.shelfInset
      dy = (screen.height - dh) / 2
    } else {
      dx = screen.width - (reserved[2] || 0) - dw + window.shelfInset
      dy = (screen.height - dh) / 2
    }

    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var hw = toplevels[i]
      if (!hw.workspace || hw.workspace.id !== workspaceId) continue
      var ipc = hw.lastIpcObject
      if (!ipc || !ipc.at || !ipc.size || ipc.hidden || ipc.mapped === false) continue
      var wx = ipc.at[0] - mx
      var wy = ipc.at[1] - my
      var ww = ipc.size[0]
      var wh = ipc.size[1]
      if (wx < dx + dw - 2 && wx + ww > dx + 2 && wy < dy + dh - 2 && wy + wh > dy + 2) return true
    }
    return false
  }

  // Light periodic poll ONLY while on an occupied floating workspace with
  // dodgeWindows enabled, so dragging a floating window over the dock reacts live.
  Timer {
    interval: 300
    repeat: true
    running: window.present && window.floating && window.occupied && !!window.dock && window.dock.dodgeWindows && !window.resizingDock
    onTriggered: {
      Hyprland.refreshToplevels()
      window.dodgeTick++
    }
  }

  readonly property bool glassy: !!dock && (dock.background === "glassy" || (dock.background === "auto" && occupied))
  readonly property bool present: !!dock && dock.visibility !== "off" && (floating || !!workspace)
  readonly property bool shown: present && fullscreenMode < 2

  readonly property bool autohide: !!dock && (
    dock.visibility === "hidden"
    || fullscreenMode === 1
    || (dock.visibility === "floating" && (!floating || (dock.dodgeWindows && windowOverlapsDock)))
    || (dock.visibility === "first-app" && occupied)
  )

  property bool revealed: false
  property bool downloadsOpen: false
  property string specialMenuKind: "" // "" | "downloads" | "trash"
  property bool confirmEmptyTrash: false
  readonly property bool menuOpen: menuItem !== null || settingsMenu || specialMenuKind !== ""
  readonly property bool hoverCardActive: !window.menuOpen && !window.downloadsOpen && !window.dragging && !window.movingDock && !window.resizingDock && hoveredSlot !== null && hoveredKey !== ""
  readonly property bool tucked: autohide && !(revealed || menuOpen || downloadsOpen || hoverCardActive || dragging || movingDock || resizingDock || holdOpen || insertIndex >= 0)
  readonly property bool contentShown: shown && !tucked
  readonly property bool hoverCardOpen: contentShown && hoverCardActive

  readonly property int gap: Style.spacing.xs
  readonly property real iconSize: (dock ? dock.effectiveIconSize : 32) * Style.fontScale
  readonly property int shelfInset: Math.max(1, Math.round(2 * Style.fontScale))
  readonly property real highlightPad: Math.max(3, Math.round(iconSize * 0.10))
  readonly property int inwardShelfClear: Math.max(3, Math.round(iconSize * 0.10))
  readonly property int edgeDotReserve: Math.max(6, Math.round(iconSize * 0.19))
  // Cross-axis thickness (perpendicular to screen edge): balanced macOS Sequoia /
  // Fedora GNOME ratio (~68% nominal, ~58% normalized visual artwork-to-shelf height)
  // with symmetric breathing room around icons, active highlight tile, badges, and dots.
  readonly property real slotDepth: iconSize + (shelfInset + highlightPad) * 2 + inwardShelfClear + edgeDotReserve
  // Along-axis pitch (icon center to icon center): crisp macOS/GNOME inter-icon rhythm.
  readonly property real iconGap: Math.max(6, Math.round(iconSize * 0.22))
  readonly property real slotSpan: iconSize + iconGap
  readonly property int maxIconSize: Math.ceil(72 * Style.fontScale)
  readonly property int maxSlotDepth: maxIconSize + (shelfInset + Math.ceil(maxIconSize * 0.10)) * 2 + Math.ceil(maxIconSize * 0.10) + Math.ceil(maxIconSize * 0.19)
  readonly property int leftInset: position === "left" ? gap : 0
  readonly property int topInset: position === "top" ? gap : 0
  readonly property real iconX: window.vertical
    ? (leftInset + (position === "left" ? (shelfInset + edgeDotReserve + highlightPad) : (shelfInset + inwardShelfClear + highlightPad)))
    : ((slotSpan - iconSize) / 2)
  readonly property real iconY: window.vertical
    ? ((slotSpan - iconSize) / 2)
    : (topInset + (position === "top" ? (shelfInset + edgeDotReserve + highlightPad) : (shelfInset + inwardShelfClear + highlightPad)))

  readonly property int separatorIndex: dock ? dock.separatorIndex : -1
  readonly property int separatorExtent: separatorIndex > 0 ? Math.max(14, Math.round(iconSize * 0.44)) : 0
  readonly property bool stacksShown: !!dock && dock.showStacks
  readonly property int stackDividerExtent: stacksShown ? Math.max(14, Math.round(iconSize * 0.44)) : 0
  readonly property int appCount: dock ? dock.items.length : 0
  readonly property real pulseOpacity: 0.7

  // Generous inward room for live preview cards, Downloads stack, and menus.
  // Unused transparent space passes clicks straight through via PanelWindow.mask.
  readonly property int popupRoom: Math.max(Style.space(420), Style.spacing.popupRowHeight * 12 + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2)
  readonly property int submenuRoom: Math.max(Style.space(220), Math.ceil(submenu.widestOf(false))) + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap

  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  // Visual slot index for hover magnification wave:
  // -2 = Apps button, 0..appCount-1 = app slots, appCount = Downloads, appCount+1 = Trash
  property int hoveredSlotIndex: -1

  function slotScale(slotIdx, isLifted) {
    if (isLifted) return window.dragUnpinReady ? 0.82 : 1.18
    if (window.dragging || window.resizingDock || window.hoverStale) return 1.0
    var mode = window.dock ? window.dock.magnification : "subtle"
    if (mode === "off") return 1.0
    if (window.hoveredSlotIndex === -1) return 1.0
    var normH = window.hoveredSlotIndex === -2 ? -1 : window.hoveredSlotIndex
    var normS = slotIdx === -2 ? -1 : slotIdx
    var dist = Math.abs(normS - normH)
    if (mode === "macos") {
      if (dist === 0) return 1.36
      if (dist === 1) return 1.18
      if (dist === 2) return 1.07
      return 1.0
    }
    if (dist === 0) return 1.2
    if (dist === 1) return 1.07
    return 1.0
  }

  function slotAxisPos(idx) {
    var base = window.slotSpan + idx * window.slotSpan
    if (window.separatorIndex > 0 && idx >= window.separatorIndex) base += window.separatorExtent
    return base
  }

  readonly property real stackDividerPos: window.slotSpan * (window.appCount + 1) + window.separatorExtent
  readonly property real downloadsSlotPos: stackDividerPos + window.stackDividerExtent
  readonly property real trashSlotPos: downloadsSlotPos + window.slotSpan

  // Drag / reorder / drag-off-to-unpin state
  property int dragIndex: -1
  property int dropIndex: -1
  property real dragOffset: 0
  property real dragCrossOffset: 0
  property bool draggedItemPinned: false
  property bool dragPinTarget: false
  property Item draggedSlotItem: null
  readonly property bool dragging: dragIndex >= 0
  readonly property bool dragUnpinReady: dragging && draggedItemPinned && !!dock && dock.dragOffUnpin && dragCrossOffset > window.slotDepth * 1.1
  property bool animateShifts: true
  property bool hoverStale: false
  property point dropPoint
  property int insertIndex: -1
  property bool movingDock: false
  property bool resizingDock: false
  property Item resizingDivider: null
  property bool holdOpen: false

  // Hover tooltip & window preview popover state
  property Item hoveredSlot: null
  property string hoveredKey: ""
  property Item pendingHoverSlot: null
  property string pendingHoverKey: ""
  property bool hoverCardHovered: false
  property bool hoverBridgeHovered: false

  function scheduleHoverCard(slot, key) {
    if (window.menuOpen || window.downloadsOpen || window.dragging || window.movingDock || window.resizingDock) return
    hoverCloseTimer.stop()
    window.pendingHoverSlot = slot
    window.pendingHoverKey = key
    if (window.hoveredSlot !== null) {
      window.hoveredSlot = slot
      window.hoveredKey = key
      hoverOpenTimer.stop()
    } else {
      hoverOpenTimer.restart()
    }
  }

  function scheduleCloseHoverCard() {
    hoverOpenTimer.stop()
    window.pendingHoverSlot = null
    window.pendingHoverKey = ""
    hoverCloseTimer.restart()
  }

  function clearHoverCard() {
    hoverOpenTimer.stop()
    hoverCloseTimer.stop()
    window.pendingHoverSlot = null
    window.pendingHoverKey = ""
    window.hoveredSlot = null
    window.hoveredKey = ""
    window.hoveredSlotIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  Timer {
    id: hoverOpenTimer
    interval: 150
    onTriggered: {
      if (window.menuOpen || window.downloadsOpen || window.dragging || window.movingDock || window.resizingDock) return
      if (window.pendingHoverSlot && window.pendingHoverKey) {
        window.hoveredSlot = window.pendingHoverSlot
        window.hoveredKey = window.pendingHoverKey
      }
    }
  }

  Timer {
    id: hoverCloseTimer
    interval: 220
    onTriggered: {
      if (!window.hoverCardHovered && !window.hoverBridgeHovered && !window.pendingHoverSlot) {
        window.hoveredSlot = null
        window.hoveredKey = ""
        if (window.autohide) hideTimer.restart()
      }
    }
  }

  function holdOpenBriefly() {
    window.holdOpen = true
    holdTimer.restart()
  }

  property bool moveRequested: false

  function moveTo(edge) {
    window.moveRequested = true
    window.holdOpenBriefly()
    Util.execDetached("omarchy-dock position " + edge)
  }

  onPositionChanged: {
    if (!window.moveRequested) return
    window.moveRequested = false
    window.holdOpenBriefly()
  }

  Timer {
    id: holdTimer
    interval: 1000
    onTriggered: {
      window.holdOpen = false
      if (window.autohide) hideTimer.restart()
    }
  }

  function trackMove(point) {
    if (!window.dock) return
    window.dock.moveScreen = window.screen
    window.dock.moveLength = window.vertical ? body.height : body.width
    window.dock.moveThickness = window.slotDepth
    window.dock.moveEdge = DockModel.nearestEdge(point.x, point.y, window.screen.width, window.screen.height, window.barEdge)
  }

  function endMove() {
    window.movingDock = false
    if (!window.dock) return
    window.dock.moveEdge = ""
    window.dock.moveScreen = null
  }

  readonly property string barEdge: dock && dock.shell && dock.shell.bar && !dock.shell.bar.barHidden ? String(dock.shell.bar.position || "top") : ""

  function origin() {
    var reserved = monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]
    var left = reserved[0] || 0, top = reserved[1] || 0, right = reserved[2] || 0, bottom = reserved[3] || 0
    var x = window.position === "right" ? screen.width - right - window.width : left
    var y = window.position === "bottom" ? screen.height - bottom - window.height : top
    return Qt.point(x, y)
  }

  function moveExternalDrag(screenX, screenY) {
    var at = window.origin()
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = window.slotDepth
    var along = window.vertical ? point.y : point.x
    var across = window.vertical ? point.x : point.y
    var length = window.vertical ? body.height : body.width
    var depth = window.vertical ? body.width : body.height
    var near = along >= -window.slotSpan && along <= length + window.slotSpan && across >= -reach && across <= depth + reach
    if (window.shown && window.autohide && near) window.revealed = true
    window.insertIndex = window.shown && near ? window.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    window.moveExternalDrag(screenX, screenY)
    window.settleShifts()
    if (window.insertIndex >= 0 && key && window.dock) window.dock.pinAt(key, window.insertIndex)
    window.endExternalDrag()
  }

  function endExternalDrag() {
    window.insertIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    var first = window.slotSpan
    var adjusted = along - first
    var pCount = window.dock ? window.dock.pinnedCount : 0
    return Math.max(0, Math.min(pCount, Math.round(adjusted / window.slotSpan)))
  }

  property var menuItem: null
  property Item menuSlot: null
  property bool settingsMenu: false
  property string openSubmenu: ""
  readonly property bool submenuBefore: submenu.x < menu.x

  function shouldKeepRevealed() {
    return (!!window.dock && Date.now() < window.dock.keepRevealedUntil)
      || bodyHover.hovered
      || edgeHover.hovered
  }

  onWorkspaceIdChanged: {
    var keepOut = window.shouldKeepRevealed()
    window.resizingDock = false
    window.resizingDivider = null
    window.downloadsOpen = false
    if (dock) dock.liveIconSize = 0
    window.clearHoverCard()
    window.closeMenu()
    window.revealed = keepOut
    if (keepOut) postSwitchCheckTimer.restart()
    if (dock) dock.readMode(workspaceId)
  }
  onShownChanged: {
    if (shown) return
    window.resizingDock = false
    window.resizingDivider = null
    window.downloadsOpen = false
    if (dock) dock.liveIconSize = 0
    closeMenu()
    clearHoverCard()
    endMove()
    window.revealed = false
  }
  Component.onCompleted: if (dock) dock.readMode(workspaceId)

  function openMenu(item, slot) {
    clearHoverCard()
    window.downloadsOpen = false
    window.settingsMenu = false
    window.specialMenuKind = ""
    window.menuItem = item
    window.menuSlot = slot
  }

  function openSettingsMenu(slot) {
    clearHoverCard()
    window.downloadsOpen = false
    window.menuItem = null
    window.specialMenuKind = ""
    window.openSubmenu = ""
    window.settingsMenu = true
    window.menuSlot = slot
  }

  function openSpecialMenu(kind, slot) {
    clearHoverCard()
    window.downloadsOpen = false
    window.menuItem = null
    window.settingsMenu = false
    window.openSubmenu = ""
    window.confirmEmptyTrash = false
    confirmEmptyTrashTimer.stop()
    window.specialMenuKind = kind
    window.menuSlot = slot
  }

  function toggleDownloads() {
    closeMenu()
    clearHoverCard()
    if (!window.downloadsOpen && window.dock) window.dock.refreshStacks()
    window.downloadsOpen = !window.downloadsOpen
    if (!window.downloadsOpen && window.autohide) hideTimer.restart()
  }

  function setLayout(mode) {
    var command = "omarchy-hyprland-workspace-layout-toggle " + mode
      + " && if [[ $(omarchy-hyprland-workspace-layout-default) != \"" + mode + "\" ]]; then omarchy-hyprland-workspace-layout-default " + mode + "; fi"
    if (window.monitor && !window.monitor.focused)
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + window.monitor.name + "\" })") + " >/dev/null && { " + command + "; }"
    Util.execDetached(command)
  }

  function settleShifts() {
    window.animateShifts = false
    Qt.callLater(function() { window.animateShifts = true })
  }

  function endDrag() {
    window.settleShifts()
    window.hoverStale = true
    window.dragIndex = -1
    window.dropIndex = -1
    window.dragOffset = 0
    window.dragCrossOffset = 0
    window.draggedItemPinned = false
    window.dragPinTarget = false
    window.draggedSlotItem = null
  }

  function closeMenu() {
    window.menuItem = null
    window.settingsMenu = false
    window.specialMenuKind = ""
    window.openSubmenu = ""
    window.confirmEmptyTrash = false
    confirmEmptyTrashTimer.stop()
    window.menuSlot = null
    if (window.autohide) hideTimer.restart()
  }

  Timer {
    id: confirmEmptyTrashTimer
    interval: 5000
    repeat: false
    onTriggered: window.confirmEmptyTrash = false
  }

  function closeAllPopups() {
    window.downloadsOpen = false
    window.closeMenu()
  }

  function popupX(slot, popup) {
    if (!slot) return 0
    var maxX = Math.max(window.gap, window.width - popup.width - window.gap)
    if (window.position === "left") return Math.max(window.gap, Math.min(maxX, body.x + body.width + window.gap))
    if (window.position === "right") return Math.max(window.gap, Math.min(maxX, body.x - window.gap - popup.width))
    var center = slot.mapToItem(window.contentItem, slot.width / 2, 0).x
    return Math.max(window.gap, Math.min(maxX, center - popup.width / 2))
  }

  function submenuX(popup) {
    var after = menu.x + menu.width - Style.normalBorderWidth
    var before = menu.x - popup.width + Style.normalBorderWidth
    if (window.position === "left") return after
    if (window.position === "right") return before
    if (Commons.I18n.rightToLeft) return before >= window.gap ? before : after
    return after + popup.width <= window.width - window.gap ? after : before
  }

  function submenuY(row, popup) {
    if (!row) return 0
    var top = menu.y + menuColumn.y + row.y - popup.contentTopInset
    var low = window.position === "top" ? body.y + body.height + window.gap : window.gap
    var high = window.position === "bottom" ? body.y - window.gap - popup.height : window.height - popup.height - window.gap
    return Math.max(low, Math.min(high, top))
  }

  function popupY(slot, popup) {
    if (!slot) return 0
    var maxY = Math.max(window.gap, window.height - popup.height - window.gap)
    if (window.position === "top") return Math.max(window.gap, Math.min(maxY, body.y + body.height + window.gap))
    if (window.position === "bottom") return Math.max(window.gap, Math.min(maxY, body.y - window.gap - popup.height))
    var center = slot.mapToItem(window.contentItem, 0, slot.height / 2).y
    return Math.max(window.gap, Math.min(maxY, center - popup.height / 2))
  }

  color: "transparent"
  WlrLayershell.namespace: "omarchy-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.gap + window.maxSlotDepth + window.popupRoom + window.submenuRoom : 0
  implicitHeight: window.vertical ? 0 : window.gap + window.maxSlotDepth + window.popupRoom

  mask: Region {
    item: (window.resizingDock || window.dragging) ? window.contentItem : (window.contentShown ? body : null)

    Region { item: !window.resizingDock && !window.dragging && window.shown && window.autohide ? edgeTrigger : null }
    Region { item: !window.resizingDock && !window.dragging && menu.visible ? menu : null }
    Region { item: !window.resizingDock && !window.dragging && submenu.visible ? submenu : null }
    Region { item: !window.resizingDock && !window.dragging && downloadsPopover.visible ? downloadsPopover : null }
    Region { item: !window.resizingDock && !window.dragging && hoverCard.visible ? hoverCard : null }
    Region { item: !window.resizingDock && !window.dragging && hoverBridge.visible ? hoverBridge : null }
  }

  onAutohideChanged: {
    if (!autohide) {
      window.revealed = false
    } else if (window.shouldKeepRevealed()) {
      window.revealed = true
      postSwitchCheckTimer.restart()
    } else {
      window.revealed = false
    }
  }

  Timer {
    id: postSwitchCheckTimer
    interval: 850
    onTriggered: if (window.autohide) hideTimer.restart()
  }

  Timer {
    id: hideTimer
    interval: 180
    onTriggered: {
      // A click holds the dock out briefly. If the pointer already left, no other
      // event will come to hide it, so check again once the hold has run out.
      var holdLeft = window.dock ? window.dock.keepRevealedUntil - Date.now() : 0
      if (holdLeft > 0) {
        holdExpiryTimer.interval = Math.ceil(holdLeft) + 20
        holdExpiryTimer.restart()
        return
      }
      if (!bodyHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.downloadsOpen && !window.hoverCardOpen && !window.dragging && !window.movingDock && !window.resizingDock && !window.holdOpen) {
        window.revealed = false
      }
    }
  }

  Timer {
    id: holdExpiryTimer
    onTriggered: if (window.autohide) hideTimer.restart()
  }

  Item {
    id: edgeTrigger

    readonly property int margin: Math.round((window.slotDepth + window.gap) / 2)
    readonly property int depth: window.tucked ? (window.gap + Style.spacing.xxs) * 2 : window.gap + window.slotDepth + margin
    readonly property int length: (window.vertical ? body.height : body.width) + margin * 2

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : body.x - margin
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : body.y - margin
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.menuOpen || window.downloadsOpen
    windows: [window]
    onCleared: window.closeAllPopups()
  }

  // Glassy shelf behind icons, indicators, dividers, and stacks
  Rectangle {
    readonly property int inset: window.shelfInset
    readonly property int past: Math.max(4, Math.round(window.iconSize * 0.14))

    id: shelf

    property bool on: false
    readonly property bool leaving: window.tucked && body.tuck < body.tuckTarget

    function place() {
      if (!(window.glassy && leaving)) on = window.glassy
    }

    onLeavingChanged: place()
    Component.onCompleted: place()

    Connections {
      target: window
      function onGlassyChanged() { Qt.callLater(shelf.place) }
      function onShownChanged() { Qt.callLater(shelf.place) }
    }

    visible: on && window.present && body.tuck < window.slotDepth + window.gap
    opacity: body.opacity
    color: Util.alpha(Commons.Color.background, 0.42)
    border.width: Style.normalBorderWidth
    border.color: Util.alpha(Commons.Color.popups.border, 0.35)
    radius: Math.round((window.slotDepth - inset * 2) * 0.28)
    x: window.vertical ? body.x + window.leftInset + inset : body.x - past
    y: window.vertical ? body.y - past : body.y + window.topInset + inset
    width: window.vertical ? window.slotDepth - inset * 2 : body.width + past * 2
    height: window.vertical ? body.height + past * 2 : window.slotDepth - inset * 2
  }

  Item {
    id: body

    opacity: window.movingDock ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    width: slots.implicitWidth
    height: slots.implicitHeight

    readonly property real tuckTarget: window.tucked ? window.slotDepth + window.gap : 0
    property real tuck: 0
    property int tuckWorkspace: -1

    function placeTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      if (window.present && tuckWorkspace === window.workspaceId) {
        tuckMotion.to = tuckTarget
        tuckMotion.start()
      } else {
        tuck = tuckTarget
      }
    }

    function catchUpTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      tuck = tuckTarget
    }

    function settleWorkspace() {
      tuckWorkspace = window.workspaceId
    }

    onTuckTargetChanged: placeTuck()
    Component.onCompleted: {
      settleWorkspace()
      tuck = tuckTarget
    }

    Connections {
      target: window
      function onWorkspaceIdChanged() { Qt.callLater(body.settleWorkspace) }
      function onShownChanged() { body.catchUpTuck() }
    }

    NumberAnimation {
      id: tuckMotion
      target: body
      property: "tuck"
      duration: Style.duration(tuckMotion.to > 0 ? 156 : 180)
      easing.type: Easing.OutCubic
    }

    x: window.position === "left" ? -tuck
      : window.position === "right" ? window.width - width + tuck
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? -tuck
      : window.position === "bottom" ? window.height - height + tuck
      : Math.round((window.height - height) / 2)

    HoverHandler {
      id: bodyHover
      onHoveredChanged: {
        if (!hovered) {
          window.hoveredSlotIndex = -1
          window.scheduleCloseHoverCard()
          if (window.autohide) hideTimer.restart()
        }
      }
      onPointChanged: {
        if (!window.hoverStale || window.dragging) return
        var at = point.position
        if (Math.hypot(at.x - window.dropPoint.x, at.y - window.dropPoint.y) > Style.space(4)) window.hoverStale = false
      }
    }

    // Explicitly positioned slot strip:
    // [Apps] [Pinned Hub...] [| Resize Divider |] [Unpinned Running...] [| Resize Divider |] [Downloads] [Trash]
    Item {
      id: slots
      anchors.centerIn: parent
      readonly property real stacksLength: window.stacksShown ? (window.stackDividerExtent + window.slotSpan * 2) : 0
      readonly property real mainLength: window.slotSpan * (appRepeater.count + 1) + window.separatorExtent + stacksLength
      readonly property real crossLength: window.slotDepth + window.gap
      implicitWidth: window.vertical ? crossLength : mainLength
      implicitHeight: window.vertical ? mainLength : crossLength

      AppsSlot {
        x: 0
        y: 0
      }

      readonly property real trailingInsertShift: window.insertIndex >= 0 ? window.slotSpan / 2 : 0

      // Divider 1: separates Pinned Hub from Unpinned Running apps (drag to resize)
      DockDivider {
        id: sectionDivider
        visible: window.separatorIndex > 0
        axisPos: window.slotSpan + window.separatorIndex * window.slotSpan + slots.trailingInsertShift + (window.dragPinTarget ? window.slotSpan : 0)
        extent: window.separatorExtent
      }

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null

        delegate: AppSlot {}
      }

      // Divider 2: separates apps from Downloads Stack & Trash (also drag to resize!)
      DockDivider {
        id: stackDivider
        visible: window.stacksShown
        axisPos: window.stackDividerPos + slots.trailingInsertShift
        extent: window.stackDividerExtent
      }

      // Downloads Stack slot
      Slot {
        id: downloadsSlot
        visible: window.stacksShown
        property real displayedShift: slots.trailingInsertShift
        Behavior on displayedShift {
          enabled: window.animateShifts
          NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
        x: window.vertical ? 0 : window.downloadsSlotPos + displayedShift
        y: window.vertical ? window.downloadsSlotPos + displayedShift : 0

        onHoveredChanged: {
          if (hovered) {
            window.hoveredSlotIndex = window.appCount
            window.scheduleHoverCard(downloadsSlot, "__downloads__")
          } else {
            if (window.hoveredSlotIndex === window.appCount) window.hoveredSlotIndex = -1
            if (window.hoveredSlot === downloadsSlot || window.pendingHoverSlot === downloadsSlot) window.scheduleCloseHoverCard()
          }
        }

        mouse.onClicked: function(event) {
          if (event.button === Qt.RightButton) {
            window.openSpecialMenu("downloads", downloadsSlot)
            return
          }
          if (event.button === Qt.MiddleButton) {
            window.closeAllPopups()
            if (window.dock) window.dock.openDownloadsFolder()
            return
          }
          window.toggleDownloads()
        }

        AppIcon {
          x: window.iconX
          y: window.iconY
          width: window.iconSize
          height: window.iconSize
          source: window.dock ? window.dock.downloadsIconSource : ""
          scale: window.slotScale(window.appCount, false)
          transformOrigin: window.popOrigin
          Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
        }
      }

      // Trash slot
      Slot {
        id: trashSlot
        visible: window.stacksShown
        property real displayedShift: slots.trailingInsertShift
        Behavior on displayedShift {
          enabled: window.animateShifts
          NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
        }
        x: window.vertical ? 0 : window.trashSlotPos + displayedShift
        y: window.vertical ? window.trashSlotPos + displayedShift : 0

        onHoveredChanged: {
          if (hovered) {
            window.hoveredSlotIndex = window.appCount + 1
            window.scheduleHoverCard(trashSlot, "__trash__")
          } else {
            if (window.hoveredSlotIndex === window.appCount + 1) window.hoveredSlotIndex = -1
            if (window.hoveredSlot === trashSlot || window.pendingHoverSlot === trashSlot) window.scheduleCloseHoverCard()
          }
        }

        mouse.onClicked: function(event) {
          if (event.button === Qt.RightButton) {
            window.openSpecialMenu("trash", trashSlot)
            return
          }
          window.closeAllPopups()
          window.clearHoverCard()
          if (window.dock) window.dock.openTrash()
        }

        AppIcon {
          x: window.iconX
          y: window.iconY
          width: window.iconSize
          height: window.iconSize
          source: window.dock ? window.dock.trashIconSource : ""
          scale: window.slotScale(window.appCount + 1, false)
          transformOrigin: window.popOrigin
          Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
        }
      }
    }
  }

  // Reusable macOS-style drag-to-resize divider component
  component DockDivider: Item {
    id: divider
    property real axisPos: 0
    property int extent: Style.space(14)
    property real pressCoord: 0
    property int startSize: 32

    x: window.vertical ? 0 : axisPos
    y: window.vertical ? axisPos : 0
    width: window.vertical ? (window.slotDepth + window.gap) : extent
    height: window.vertical ? extent : (window.slotDepth + window.gap)

    Behavior on x { enabled: window.animateShifts && !window.resizingDock; NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
    Behavior on y { enabled: window.animateShifts && !window.resizingDock; NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

    Rectangle {
      readonly property int barLength: Math.round(window.iconSize * 0.62)
      readonly property int barThick: (divMouse.containsMouse || (window.resizingDock && window.resizingDivider === divider)) ? 3 : 2

      x: window.vertical
        ? window.leftInset + Math.round((window.slotDepth - barLength) / 2)
        : Math.round((parent.width - barThick) / 2)
      y: window.vertical
        ? Math.round((parent.height - barThick) / 2)
        : window.topInset + Math.round((window.slotDepth - barLength) / 2)
      width: window.vertical ? barLength : barThick
      height: window.vertical ? barThick : barLength
      radius: barThick / 2
      color: (window.resizingDock && window.resizingDivider === divider)
        ? Commons.Color.accent
        : divMouse.containsMouse
          ? Util.alpha(Commons.Color.bar.text, 0.65)
          : Util.alpha(Commons.Color.bar.text, 0.30)

      Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
    }

    MouseArea {
      id: divMouse
      anchors.fill: parent
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: window.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor

      onEntered: {
        window.hoveredSlotIndex = -1
        if (!window.resizingDock) window.scheduleCloseHoverCard()
      }

      onClicked: function(event) {
        if (event.button === Qt.RightButton) {
          window.openSettingsMenu(divider)
        }
      }

      onPressed: function(event) {
        if (event.button !== Qt.LeftButton || !window.dock) return
        window.closeAllPopups()
        window.clearHoverCard()
        var pt = divider.mapToItem(window.contentItem, event.x, event.y)
        divider.pressCoord = window.vertical ? pt.x : pt.y
        divider.startSize = window.dock.configuredIconSize
        window.dock.liveIconSize = divider.startSize
        window.resizingDivider = divider
        window.resizingDock = true
      }

      onPositionChanged: function(event) {
        if (!window.resizingDock || window.resizingDivider !== divider || !window.dock) return
        var pt = divider.mapToItem(window.contentItem, event.x, event.y)
        var current = window.vertical ? pt.x : pt.y
        var rawDelta = 0
        if (window.position === "bottom") rawDelta = divider.pressCoord - current
        else if (window.position === "top") rawDelta = current - divider.pressCoord
        else if (window.position === "left") rawDelta = current - divider.pressCoord
        else rawDelta = divider.pressCoord - current

        var scaledDelta = rawDelta / Math.max(0.5, Style.fontScale)
        window.dock.liveIconSize = Math.max(24, Math.min(72, divider.startSize + scaledDelta))
      }

      onReleased: function(event) {
        if (!window.resizingDock || window.resizingDivider !== divider || !window.dock) return
        var finalSize = Math.round(window.dock.liveIconSize)
        window.resizingDock = false
        window.resizingDivider = null
        window.dock.liveIconSize = 0
        if (finalSize >= 24 && finalSize <= 72 && finalSize !== divider.startSize) {
          window.dock.setPluginSetting("iconSize", finalSize)
        }
        if (window.autohide) hideTimer.restart()
      }

      onCanceled: {
        if (!window.resizingDock || window.resizingDivider !== divider || !window.dock) return
        window.resizingDock = false
        window.resizingDivider = null
        window.dock.liveIconSize = 0
        if (window.autohide) hideTimer.restart()
      }

      onDoubleClicked: {
        if (!window.dock) return
        window.resizingDock = false
        window.resizingDivider = null
        window.dock.liveIconSize = 0
        window.dock.setPluginSetting("iconSize", 32)
      }
    }
  }

  component Slot: Item {
    id: slot

    property bool hovered: mouse.containsMouse && !window.hoverStale && !window.dragging && !window.resizingDock
    property bool pressed: mouse.pressed
    property alias mouse: mouse

    width: window.vertical ? (window.slotDepth + window.gap) : window.slotSpan
    height: window.vertical ? window.slotSpan : (window.slotDepth + window.gap)

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    }
  }

  component AppsSlot: Slot {
    id: appsSlot

    property real displayedShift: window.insertIndex >= 0 ? -window.slotSpan / 2 : 0
    property point pressPoint
    property bool dragged: false

    mouse.cursorShape: window.movingDock ? Qt.ClosedHandCursor : Qt.PointingHandCursor

    onHoveredChanged: {
      if (hovered) {
        window.hoveredSlotIndex = -2
        window.scheduleHoverCard(appsSlot, "__apps__")
      } else {
        if (window.hoveredSlotIndex === -2) window.hoveredSlotIndex = -1
        if (window.hoveredSlot === appsSlot || window.pendingHoverSlot === appsSlot) window.scheduleCloseHoverCard()
      }
    }

    function screenPoint(event) {
      var at = window.origin()
      var point = appsSlot.mapToItem(window.contentItem, event.x, event.y)
      return Qt.point(at.x + point.x, at.y + point.y)
    }

    mouse.onPressed: function(event) {
      if (!window.movingDock) appsSlot.dragged = false
      if (event.button === Qt.LeftButton) appsSlot.pressPoint = Qt.point(event.x, event.y)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appsSlot.mouse.pressedButtons & Qt.LeftButton)) return
      if (!window.movingDock) {
        if (Math.hypot(event.x - appsSlot.pressPoint.x, event.y - appsSlot.pressPoint.y) < Style.space(6)) return
        window.closeAllPopups()
        window.clearHoverCard()
        appsSlot.dragged = true
        window.movingDock = true
      }
      window.trackMove(appsSlot.screenPoint(event))
    }

    mouse.onReleased: function(event) {
      if (!window.movingDock || event.button !== Qt.LeftButton) return
      window.trackMove(appsSlot.screenPoint(event))
      var edge = window.dock ? window.dock.moveEdge : ""
      window.endMove()
      if (edge && edge !== window.position) window.moveTo(edge)
      else if (window.autohide) hideTimer.restart()
    }

    mouse.onCanceled: {
      window.endMove()
      if (window.autohide) hideTimer.restart()
    }

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: window.vertical ? 0 : appsSlot.displayedShift
      y: window.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      if (appsSlot.dragged) {
        appsSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openSettingsMenu(appsSlot)
        return
      }
      window.closeAllPopups()
      window.clearHoverCard()
      if (window.dock) window.dock.openApps()
    }

    Item {
      x: window.iconX
      y: window.iconY
      width: window.iconSize
      height: window.iconSize
      scale: window.slotScale(-2, false)
      transformOrigin: window.popOrigin

      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      Grid {
        readonly property real square: Math.round(window.iconSize * 0.20 * Screen.devicePixelRatio) / Screen.devicePixelRatio
        property color tint: Commons.Color.bar.text

        Behavior on tint { ColorAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }

        anchors.centerIn: parent
        columns: 3
        spacing: Math.round(window.iconSize * 0.088)

        Repeater {
          model: 9

          delegate: Rectangle {
            width: parent.square
            height: parent.square
            radius: Math.max(1, Math.round(parent.square * 0.2))
            color: parent.tint
          }
        }
      }
    }
  }

  component AppSlot: Slot {
    id: appSlot

    required property int index
    required property string key
    readonly property var modelData: window.dock ? window.dock.itemFor(key) : null
    readonly property var winList: modelData && modelData.windows ? modelData.windows : []
    readonly property var localWinList: {
      if (!window.dock || !window.dock.isolateWorkspace) return winList
      var out = []
      for (var i = 0; i < winList.length; i++) {
        if (winList[i].minimized || winList[i].workspaceId === window.workspaceId) out.push(winList[i])
      }
      return out
    }
    readonly property int winCount: winList.length
    readonly property int displayWinCount: localWinList.length
    readonly property bool onlyOtherWorkspace: !!window.dock && window.dock.isolateWorkspace && winCount > 0 && displayWinCount === 0
    readonly property string indStyle: window.dock ? window.dock.indicatorStyle : "dots"
    readonly property int dotCount: indStyle === "single"
      ? (displayWinCount > 0 ? 1 : 0)
      : Math.min(displayWinCount, 4)
    readonly property bool appFocused: {
      for (var i = 0; i < winList.length; i++) {
        if (winList[i] && winList[i].toplevel && winList[i].toplevel.activated) return true
      }
      return false
    }
    readonly property bool allMinimized: {
      if (localWinList.length === 0) return false
      for (var i = 0; i < localWinList.length; i++) {
        if (localWinList[i] && !localWinList[i].minimized) return false
      }
      return true
    }
    readonly property bool appUrgent: !!window.dock && window.dock.isUrgent(modelData)
    readonly property int badgeCount: !!window.dock && modelData ? window.dock.badgeCountFor(modelData) : 0
    readonly property bool launching: !!window.dock && window.dock.isLaunching(key)
    readonly property bool shouldBounce: !!window.dock && window.dock.bounceAnimation && !Style.reduceMotion && (launching || appUrgent)
    readonly property bool lifted: window.dragIndex === index
    property point pressPoint
    property bool dragged: false
    property real pulse: 1
    property real bounceOffset: 0
    property double lastWheelMs: 0

    x: window.vertical ? 0 : window.slotAxisPos(index)
    y: window.vertical ? window.slotAxisPos(index) : 0

    onHoveredChanged: {
      if (hovered) {
        window.hoveredSlotIndex = appSlot.index
        window.scheduleHoverCard(appSlot, appSlot.key)
      } else {
        if (window.hoveredSlotIndex === appSlot.index) window.hoveredSlotIndex = -1
        if (window.hoveredSlot === appSlot || window.pendingHoverSlot === appSlot) window.scheduleCloseHoverCard()
      }
    }

    readonly property real shift: window.insertIndex >= 0 ? (index >= window.insertIndex ? 1 : -1) * window.slotSpan / 2
      : !window.dragging ? 0
      : lifted ? window.dragOffset
      : window.dragUnpinReady ? 0
      : (window.dragIndex < index && index <= window.dropIndex) ? -window.slotSpan
      : (window.dropIndex <= index && index < window.dragIndex) ? window.slotSpan
      : 0
    property real displayedShift: shift

    // Inward pull offset when dragging a pinned app off the dock to unpin it
    readonly property real crossShift: lifted ? window.dragCrossOffset : 0
    readonly property real iconTranslateX: (window.vertical ? 0 : displayedShift)
      + (window.position === "left" ? (crossShift + bounceOffset)
        : window.position === "right" ? -(crossShift + bounceOffset)
        : 0)
    readonly property real iconTranslateY: (window.vertical ? displayedShift : 0)
      + (window.position === "top" ? (crossShift + bounceOffset)
        : window.position === "bottom" ? -(crossShift + bounceOffset)
        : 0)

    Behavior on displayedShift {
      enabled: window.animateShifts && ((window.dragging && !appSlot.lifted) || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    z: lifted ? 3 : (hovered ? 1 : 0)

    function bodyPoint(event) {
      return appSlot.mapToItem(body, event.x, event.y)
    }

    mouse.onPressed: function(event) {
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appSlot.mouse.pressedButtons & Qt.LeftButton)) return
      var point = appSlot.bodyPoint(event)
      var delta = window.vertical ? point.y - appSlot.pressPoint.y : point.x - appSlot.pressPoint.x
      var crossDelta = window.position === "bottom" ? (appSlot.pressPoint.y - point.y)
        : window.position === "top" ? (point.y - appSlot.pressPoint.y)
        : window.position === "left" ? (point.x - appSlot.pressPoint.x)
        : (appSlot.pressPoint.x - point.x)

      if (Math.hypot(point.x - appSlot.pressPoint.x, point.y - appSlot.pressPoint.y) > Style.space(4)) appSlot.dragged = true
      if (!window.dragging) {
        if (Math.abs(delta) < Style.space(6) && crossDelta < Style.space(10)) return
        window.closeAllPopups()
        window.clearHoverCard()
        window.draggedItemPinned = !!(appSlot.modelData && appSlot.modelData.pinned)
        window.dragPinTarget = false
        window.draggedSlotItem = iconContainer
        window.dropIndex = appSlot.index
        window.dragIndex = appSlot.index
      }
      if (!appSlot.lifted) return
      window.dragOffset = delta
      window.dragCrossOffset = (window.draggedItemPinned && window.dock && window.dock.dragOffUnpin && crossDelta > Style.space(16))
        ? crossDelta : 0
      var pCount = window.dock ? window.dock.pinnedCount : 0
      if (window.draggedItemPinned) {
        window.dragPinTarget = false
        var pinnedDrop = DockModel.dropIndex(appSlot.index, delta, window.slotSpan, appRepeater.count)
        window.dropIndex = Math.max(0, Math.min(Math.max(0, pCount - 1), pinnedDrop))
      } else {
        var canPin = !!window.dock && !!window.dock.entryFor(appSlot.modelData) && pCount > 0
        var dragCenter = window.slotAxisPos(appSlot.index) + window.slotSpan / 2 + delta
        var dividerCenter = window.slotSpan + pCount * window.slotSpan + window.separatorExtent / 2
        if (canPin) {
          if (!window.dragPinTarget && dragCenter < dividerCenter - 2) window.dragPinTarget = true
          else if (window.dragPinTarget && dragCenter > dividerCenter + 2) window.dragPinTarget = false
        } else {
          window.dragPinTarget = false
        }
        if (window.dragPinTarget) {
          var pinSlot = Math.floor(dragCenter / window.slotSpan - 0.5)
          window.dropIndex = Math.max(0, Math.min(pCount, pinSlot))
        } else {
          var unpinnedDrop = DockModel.dropIndex(appSlot.index, delta, window.slotSpan, appRepeater.count)
          window.dropIndex = Math.max(pCount, Math.min(appRepeater.count - 1, unpinnedDrop))
        }
      }
    }

    mouse.onReleased: function(event) {
      if (!appSlot.lifted) return
      window.dropPoint = appSlot.mapToItem(body, event.x, event.y)
      var from = window.dragIndex
      var to = window.dropIndex
      var unpin = window.dragUnpinReady
      var pinIntoHub = window.dragPinTarget
      var itemKey = appSlot.key
      appSlot.dragged = true
      window.endDrag()
      if (unpin) window.dock.setPinned(itemKey, false)
      else window.dock.moveItem(from, to, pinIntoHub)
    }

    mouse.onCanceled: if (appSlot.lifted) window.endDrag()

    mouse.onClicked: function(event) {
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
      window.closeAllPopups()
      window.clearHoverCard()
      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData)
    }

    mouse.onWheel: function(wheel) {
      if (!window.dock || !window.dock.scrollToCycle || appSlot.winCount === 0) return
      var now = Date.now()
      if (now - appSlot.lastWheelMs < 140) return
      var delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x
      if (delta === 0) return
      appSlot.lastWheelMs = now
      window.dock.cycleWindow(appSlot.modelData, delta > 0 ? -1 : 1)
    }

    // Subtle GNOME Dash-to-Dock highlight behind the currently focused app icon
    Rectangle {
      readonly property real pad: window.highlightPad
      x: window.iconX - pad
      y: window.iconY - pad
      width: window.iconSize + pad * 2
      height: window.iconSize + pad * 2
      radius: Math.max(4, Math.round((window.iconSize + pad * 2) * 0.22))
      color: Util.alpha(Commons.Color.bar.text, 0.13)
      opacity: appSlot.appFocused && !appSlot.lifted ? 1 : 0
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }

      Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
    }

    // App Icon + Unread/Urgent Badge wrapper (moves & scales together cleanly)
    Item {
      id: iconContainer
      x: window.iconX
      y: window.iconY
      width: window.iconSize
      height: window.iconSize
      opacity: (appSlot.lifted && window.dragUnpinReady) ? 0.52
        : (appSlot.launching && !(window.dock && window.dock.bounceAnimation)) ? appSlot.pulse
        : appSlot.onlyOtherWorkspace ? 0.72
        : 1
      scale: window.slotScale(appSlot.index, appSlot.lifted)
      transformOrigin: window.popOrigin
      transform: Translate {
        x: appSlot.iconTranslateX
        y: appSlot.iconTranslateY
      }

      Behavior on scale { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      AppIcon {
        anchors.fill: parent
        source: window.dock && appSlot.modelData ? window.dock.iconFor(appSlot.modelData) : ""
      }

      // Unread / Mail (Lumi) / Urgent badge in top-right corner of the icon
      Rectangle {
        visible: appSlot.badgeCount > 0 && !(appSlot.lifted && window.dragUnpinReady)
        readonly property string badgeText: appSlot.badgeCount > 99 ? "99+" : String(appSlot.badgeCount)
        readonly property int h: Math.max(16, Math.min(24, Math.round(window.iconSize * 0.53)))
        readonly property int padX: Math.max(5, Math.round(h * 0.34))
        anchors.top: parent.top
        anchors.topMargin: -Math.round(h * 0.16)
        anchors.right: parent.right
        anchors.rightMargin: -Math.round(h * 0.16)
        height: h
        width: badgeText.length <= 1 ? h : Math.max(h, Math.ceil(badgeLabel.implicitWidth) + padX * 2)
        radius: h / 2
        color: Commons.Color.urgent
        border.width: 1
        border.color: Commons.Color.background

        Text {
          id: badgeLabel
          anchors.centerIn: parent
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          textFormat: Text.PlainText
          text: parent.badgeText
          color: "#ffffff"
          font.family: Style.font.family
          font.pixelSize: parent.badgeText.length >= 3
            ? Math.max(8, Math.round(parent.h * 0.52))
            : Math.max(9, Math.round(parent.h * 0.58))
          font.weight: Font.Bold
        }
      }
    }

    // Fedora GNOME Dash-to-Dock style running indicator dots
    Item {
      id: indicatorWrap
      visible: (appSlot.dotCount > 0 || appSlot.onlyOtherWorkspace || appSlot.launching) && !appSlot.lifted
      readonly property bool dashes: appSlot.indStyle === "dashes"
      readonly property int dotThick: dashes ? 3 : (window.iconSize < 36 ? 3 : 4)
      readonly property int dotLong: dashes ? (appSlot.dotCount === 1 ? 10 : appSlot.dotCount === 2 ? 7 : 5) : dotThick
      readonly property int dotGap: dashes ? 2 : 3
      readonly property real edgeOffset: window.shelfInset + Math.max(1.5, (window.edgeDotReserve - dotThick) / 2)

      width: window.vertical ? dotThick : window.slotSpan
      height: window.vertical ? window.slotSpan : dotThick

      x: window.position === "left"
        ? window.leftInset + edgeOffset
        : window.position === "right"
          ? window.leftInset + window.slotDepth - edgeOffset - dotThick
          : 0
      y: window.position === "top"
        ? window.topInset + edgeOffset
        : window.position === "bottom"
          ? window.topInset + window.slotDepth - edgeOffset - dotThick
          : 0

      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift
        y: window.vertical ? appSlot.displayedShift : 0
      }

      // Pulsing dot while launching with 0 windows
      Rectangle {
        visible: appSlot.winCount === 0 && appSlot.launching
        anchors.centerIn: parent
        width: indicatorWrap.dotThick
        height: indicatorWrap.dotThick
        radius: indicatorWrap.dotThick / 2
        color: Commons.Color.accent
        opacity: appSlot.pulse
      }

      // Faint dot when workspace isolation is on and app only runs on another workspace
      Rectangle {
        visible: appSlot.onlyOtherWorkspace && !appSlot.launching
        anchors.centerIn: parent
        width: indicatorWrap.dotThick
        height: indicatorWrap.dotThick
        radius: indicatorWrap.dotThick / 2
        color: Util.alpha(Commons.Color.bar.text, 0.25)
      }

      Row {
        visible: !window.vertical && appSlot.dotCount > 0
        anchors.centerIn: parent
        spacing: indicatorWrap.dotGap

        Repeater {
          model: !window.vertical ? appSlot.dotCount : 0

          delegate: Rectangle {
            required property int index
            readonly property var win: index < appSlot.localWinList.length ? appSlot.localWinList[index] : null
            readonly property bool isMin: appSlot.indStyle === "single" ? appSlot.allMinimized : (!!win && win.minimized)

            width: indicatorWrap.dotLong
            height: indicatorWrap.dotThick
            radius: indicatorWrap.dotThick / 2
            antialiasing: true
            color: appSlot.appFocused
              ? (isMin ? Util.alpha(Commons.Color.accent, 0.45) : Commons.Color.accent)
              : (isMin ? Util.alpha(Commons.Color.bar.text, 0.35) : Util.alpha(Commons.Color.bar.text, 0.78))

            Behavior on color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
          }
        }
      }

      Column {
        visible: window.vertical && appSlot.dotCount > 0
        anchors.centerIn: parent
        spacing: indicatorWrap.dotGap

        Repeater {
          model: window.vertical ? appSlot.dotCount : 0

          delegate: Rectangle {
            required property int index
            readonly property var win: index < appSlot.localWinList.length ? appSlot.localWinList[index] : null
            readonly property bool isMin: appSlot.indStyle === "single" ? appSlot.allMinimized : (!!win && win.minimized)

            width: indicatorWrap.dotThick
            height: indicatorWrap.dotLong
            radius: indicatorWrap.dotThick / 2
            antialiasing: true
            color: appSlot.appFocused
              ? (isMin ? Util.alpha(Commons.Color.accent, 0.45) : Commons.Color.accent)
              : (isMin ? Util.alpha(Commons.Color.bar.text, 0.35) : Util.alpha(Commons.Color.bar.text, 0.78))

            Behavior on color { ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
          }
        }
      }
    }

    // macOS-style springy bounce animation on launch or urgent attention
    SequentialAnimation {
      running: appSlot.shouldBounce && !appSlot.lifted
      loops: Animation.Infinite
      onRunningChanged: if (!running) appSlot.bounceOffset = 0

      NumberAnimation { target: appSlot; property: "bounceOffset"; to: Math.round(window.iconSize * 0.28); duration: 200; easing.type: Easing.OutQuad }
      NumberAnimation { target: appSlot; property: "bounceOffset"; to: 0; duration: 210; easing.type: Easing.InQuad }
      NumberAnimation { target: appSlot; property: "bounceOffset"; to: Math.round(window.iconSize * 0.12); duration: 120; easing.type: Easing.OutQuad }
      NumberAnimation { target: appSlot; property: "bounceOffset"; to: 0; duration: 120; easing.type: Easing.InQuad }
      PauseAnimation { duration: 480 }
    }

    // Fallback opacity pulse when bounce is turned off
    SequentialAnimation {
      running: appSlot.launching && !Style.reduceMotion
      loops: Animation.Infinite
      onRunningChanged: if (!running) appSlot.pulse = 1

      NumberAnimation { target: appSlot; property: "pulse"; from: 1; to: window.pulseOpacity; duration: Style.duration(500); easing.type: Easing.InOutSine }
      NumberAnimation { target: appSlot; property: "pulse"; to: 1; duration: Style.duration(500); easing.type: Easing.InOutSine }
    }
  }

  component AppIcon: Item {
    id: appIcon

    property url source
    // Bi-directional optical scale normalization (~84% macOS squircle grid):
    // shrinks 100% full-bleed third-party PNGs (e.g. TradingView/Chrome) and gently
    // lifts compact glyphs so every icon carries uniform visual weight & margin.
    readonly property real opticalScale: window.dock ? window.dock.opticalScaleFor(appIcon.source) : 1.0

    function reveal() {
      if (current.status !== Image.Loading && previous.source.toString() !== "") fadeIn.restart()
    }

    onSourceChanged: {
      fadeIn.stop()
      if (current.status === Image.Ready) previous.source = current.source
      current.opacity = previous.source.toString() !== "" ? 0 : 1
      current.source = appIcon.source
      appIcon.reveal()
    }
    Component.onCompleted: current.source = appIcon.source

    Image {
      id: previous
      anchors.fill: parent
      scale: appIcon.opticalScale
      sourceSize: current.sourceSize
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
    }

    Image {
      id: current
      anchors.fill: parent
      scale: appIcon.opticalScale
      sourceSize: Qt.size(window.maxIconSize * 2, window.maxIconSize * 2)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
      onStatusChanged: appIcon.reveal()
    }

    NumberAnimation {
      id: fadeIn
      target: current
      property: "opacity"
      to: 1
      duration: Style.duration(250)
      easing.type: Easing.OutCubic
      onFinished: previous.source = ""
    }
  }

  // Invisible hover bridge between hovered icon and window picker / preview popover
  Item {
    id: hoverBridge
    visible: hoverCard.visible && hoverCard.interactive
    x: window.position === "left" ? body.x + body.width
      : window.position === "right" ? hoverCard.x + hoverCard.width
      : hoverCard.x
    y: window.position === "top" ? body.y + body.height
      : window.position === "bottom" ? hoverCard.y + hoverCard.height
      : hoverCard.y
    width: window.vertical ? window.gap + Style.space(4) : hoverCard.width
    height: window.vertical ? hoverCard.height : window.gap + Style.space(4)

    HoverHandler {
      onHoveredChanged: {
        window.hoverBridgeHovered = hovered
        if (hovered) hoverCloseTimer.stop()
        else hoverCloseTimer.restart()
      }
    }
  }

  // Top-level crisp "Release to unpin" floating badge (unscaled & full opacity,
  // clamped cleanly inside PanelWindow on all 4 dock positions)
  BorderSurface {
    id: unpinBadge
    visible: window.contentShown && window.dragUnpinReady && !!window.draggedSlotItem
    width: unpinBadgeText.implicitWidth + Style.spacing.controlPaddingX * 2 + padding * 2
    height: unpinBadgeText.implicitHeight + Style.spacing.xxs * 2 + padding * 2
    readonly property point anchorPt: {
      // Reference dragIndex/dragOffset/dragCrossOffset so position updates live during drag
      var _dx = window.dragOffset
      var _dy = window.dragCrossOffset
      return window.draggedSlotItem
        ? window.draggedSlotItem.mapToItem(window.contentItem, window.draggedSlotItem.width / 2, window.draggedSlotItem.height / 2)
        : Qt.point(0, 0)
    }
    x: {
      var raw = window.position === "left" ? (anchorPt.x + window.iconSize * 0.55 + Style.spacing.xs)
        : window.position === "right" ? (anchorPt.x - window.iconSize * 0.55 - Style.spacing.xs - width)
        : (anchorPt.x - width / 2)
      return Math.max(window.gap, Math.min(window.width - width - window.gap, raw))
    }
    y: {
      var raw = window.position === "top" ? (anchorPt.y + window.iconSize * 0.55 + Style.spacing.xs)
        : window.position === "bottom" ? (anchorPt.y - window.iconSize * 0.55 - Style.spacing.xs - height)
        : (anchorPt.y - height / 2)
      return Math.max(window.gap, Math.min(window.height - height - window.gap, raw))
    }
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.urgent, Style.normalBorderWidth)
    padding: Style.spacing.xs

    Text {
      id: unpinBadgeText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: window.tr("releaseToUnpin")
      color: Commons.Color.urgent
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.weight: Font.Medium
    }
  }

  // Live size pill shown while drag-resizing either divider
  BorderSurface {
    id: resizeBadge
    visible: window.contentShown && window.resizingDock && !!window.dock && !!window.resizingDivider
    width: resizeBadgeText.implicitWidth + Style.spacing.controlPaddingX * 2 + padding * 2
    height: resizeBadgeText.implicitHeight + Style.spacing.xxs * 2 + padding * 2
    x: window.popupX(window.resizingDivider, resizeBadge)
    y: window.popupY(window.resizingDivider, resizeBadge)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.xs

    Text {
      id: resizeBadgeText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: window.dock ? (Math.round(window.dock.effectiveIconSize) + " px") : ""
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      font.weight: Font.Medium
    }
  }

  // Hover Info Tooltip & Live Window Preview / Picker Popover
  BorderSurface {
    id: hoverCard

    readonly property bool isAppsButton: window.hoveredKey === "__apps__"
    readonly property bool isDownloads: window.hoveredKey === "__downloads__"
    readonly property bool isTrash: window.hoveredKey === "__trash__"
    readonly property bool isSpecial: isAppsButton || isDownloads || isTrash
    readonly property var item: !isSpecial && window.dock && window.hoveredKey ? window.dock.itemFor(window.hoveredKey) : null
    readonly property var winList: item && item.windows ? item.windows : []
    readonly property bool interactive: !isSpecial && winList.length > 0 && !!window.dock && window.dock.showWindowPopover
    readonly property bool showThumbs: interactive && !!window.dock && window.dock.livePreviews
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property string appName: isAppsButton ? window.tr("applications")
      : isDownloads ? window.tr("downloads")
      : isTrash ? window.tr("trash")
      : (window.dock && item ? window.dock.displayNameFor(item) : "")
    readonly property string specialSubtext: {
      if (isDownloads && window.dock) {
        var dc = window.dock.downloadEntries.length
        return dc === 0 ? window.tr("trashEmpty") : (dc === 1 ? window.tr("trashOne") : window.tr("trashMany", dc))
      }
      if (isTrash && window.dock) {
        if (window.dock.trashError) return window.tr("emptyTrashFailed")
        var tc = window.dock.trashCount
        return tc === 0 ? window.tr("trashEmpty") : (tc === 1 ? window.tr("trashOne") : window.tr("trashMany", tc))
      }
      return ""
    }
    readonly property string entrySubtext: {
      if (isSpecial) return specialSubtext
      if (!item || !window.dock) return ""
      var e = window.dock.entryFor(item)
      return e && e.genericName && e.genericName !== appName ? String(e.genericName) : ""
    }

    readonly property int maxThumbCols: window.vertical ? 2 : 4
    readonly property int thumbCols: Math.max(1, Math.min(winList.length, maxThumbCols))
    readonly property int thumbCardW: Style.space(192)
    readonly property int thumbCardH: Style.space(140)
    readonly property int thumbGridW: thumbCols * thumbCardW + Math.max(0, thumbCols - 1) * Style.spacing.xs

    onWinListChanged: {
      if (window.hoverCardHovered && !isSpecial && winList.length === 0) {
        window.clearHoverCard()
      }
    }

    visible: window.hoverCardOpen && appName !== ""
    width: showThumbs
      ? Math.min(window.width - window.gap * 4, Math.max(Style.space(220), thumbGridW) + padding * 2)
      : interactive
        ? Math.max(Style.space(240), Math.min(Style.space(320), hoverCol.implicitWidth + padding * 2))
        : Math.min(Style.space(260), hoverCol.implicitWidth + padding * 2)
    height: hoverCol.implicitHeight + padding * 2
    x: window.popupX(window.hoveredSlot, hoverCard)
    y: window.popupY(window.hoveredSlot, hoverCard)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: interactive ? Style.spacing.sm : Style.spacing.xs

    HoverHandler {
      onHoveredChanged: {
        window.hoverCardHovered = hovered
        if (hovered) hoverCloseTimer.stop()
        else hoverCloseTimer.restart()
      }
    }

    Column {
      id: hoverCol
      x: hoverCard.contentLeftInset
      y: hoverCard.contentTopInset
      width: hoverCard.interactive ? (hoverCard.width - hoverCard.contentLeftInset - hoverCard.contentRightInset) : implicitWidth
      spacing: Style.spacing.xs

      // Header row
      Item {
        width: hoverCard.interactive ? parent.width : Math.max(headerRow.implicitWidth + Style.spacing.controlPaddingX * 2, subtitleText.visible ? subtitleText.implicitWidth + Style.spacing.controlPaddingX * 2 : 0)
        height: headerRow.implicitHeight + (subtitleText.visible ? subtitleText.implicitHeight + 2 : 0) + Style.spacing.xxs * 2

        Row {
          id: headerRow
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.right: hoverCard.interactive && newWinBtn.visible ? newWinBtn.left : undefined
          anchors.rightMargin: Style.spacing.xs
          anchors.top: parent.top
          anchors.topMargin: Style.spacing.xxs
          spacing: Style.spacing.xs

          Text {
            textFormat: Text.PlainText
            text: hoverCard.appName
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.weight: Font.Medium
            elide: Text.ElideRight
            width: hoverCard.interactive ? Math.min(implicitWidth, parent.width - (countBadge.visible ? countBadge.width + Style.spacing.xs : 0)) : implicitWidth
            anchors.verticalCenter: parent.verticalCenter
          }

          Rectangle {
            id: countBadge
            visible: hoverCard.winList.length > 0
            width: countText.implicitWidth + Style.spacing.xs * 2
            height: countText.implicitHeight + 2
            radius: height / 2
            color: Util.alpha(Commons.Color.accent, 0.2)
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: countText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: String(hoverCard.winList.length)
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.Medium
            }
          }
        }

        Text {
          id: subtitleText
          visible: !hoverCard.interactive && (hoverCard.entrySubtext !== "" || hoverCard.winList.length > 0)
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.top: headerRow.bottom
          anchors.topMargin: 2
          textFormat: Text.PlainText
          text: hoverCard.winList.length === 1
            ? (hoverCard.winList[0].toplevel && hoverCard.winList[0].toplevel.title ? hoverCard.winList[0].toplevel.title : window.tr("openWindow"))
            : hoverCard.winList.length > 1
              ? window.tr("openWindows", hoverCard.winList.length)
              : hoverCard.entrySubtext
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
          width: Math.min(implicitWidth, Style.space(220))
        }

        // Quick "+" button to open a new window
        Rectangle {
          id: newWinBtn
          visible: hoverCard.interactive && hoverCard.hasEntry
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.xxs
          anchors.verticalCenter: headerRow.verticalCenter
          width: Style.space(22)
          height: Style.space(22)
          radius: Style.cornerRadius
          color: newWinMouse.containsMouse ? Style.hoverFill : "transparent"

          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: "+"
            color: newWinMouse.containsMouse ? Commons.Color.popups.text : Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.weight: Font.Medium
          }

          MouseArea {
            id: newWinMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              if (window.dock && hoverCard.item) window.dock.launch(hoverCard.item)
              window.clearHoverCard()
            }
          }
        }
      }

      Rectangle {
        visible: hoverCard.interactive
        width: parent.width
        height: 1
        color: Util.alpha(Commons.Color.popups.border, 0.45)
      }

      // MODE A: Live Wayland Window Preview Thumbnails (ScreencopyView)
      Flickable {
        visible: hoverCard.showThumbs
        width: parent.width
        readonly property int maxHeight: hoverCard.thumbCardH * 2 + Style.spacing.xs
        height: Math.min(thumbGrid.implicitHeight, maxHeight)
        contentWidth: width
        contentHeight: thumbGrid.implicitHeight
        clip: true
        interactive: contentHeight > height

        Grid {
          id: thumbGrid
          columns: hoverCard.thumbCols
          spacing: Style.spacing.xs
          width: parent.width

          Repeater {
            model: hoverCard.showThumbs ? hoverCard.winList : []

            delegate: Rectangle {
              id: previewCard
              required property var modelData
              readonly property bool isActive: !!modelData && !!modelData.toplevel && modelData.toplevel.activated
              readonly property bool isMin: !!modelData && modelData.minimized
              readonly property bool onCurrentWs: !!modelData && !isMin && modelData.workspaceId === window.workspaceId
              readonly property string rawTitle: modelData && modelData.toplevel && modelData.toplevel.title ? String(modelData.toplevel.title) : hoverCard.appName
              readonly property string wsBadge: isMin ? window.tr("minimizedTag") : (modelData && modelData.workspaceId >= 1 ? window.tr("wsPrefix", modelData.workspaceName) : "")
              readonly property bool cardHovered: cardArea.containsMouse || cardMinArea.containsMouse || cardCloseArea.containsMouse

              width: hoverCard.thumbCardW
              height: hoverCard.thumbCardH
              radius: Style.cornerRadius
              color: cardHovered ? Style.hoverFill
                : isActive ? Util.alpha(Commons.Color.accent, 0.12)
                : Util.alpha(Commons.Color.background, 0.45)
              border.width: isActive ? 2 : 1
              border.color: isActive ? Commons.Color.accent
                : cardHovered ? Util.alpha(Commons.Color.popups.text, 0.35)
                : Util.alpha(Commons.Color.popups.border, 0.45)

              MouseArea {
                id: cardArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (window.dock) window.dock.bringForward(previewCard.modelData)
                  window.clearHoverCard()
                }
              }

              // Card top bar: title + workspace badge + hover min/close
              Item {
                id: cardHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 4
                height: Style.space(22)

                Text {
                  anchors.left: parent.left
                  anchors.leftMargin: 4
                  anchors.right: cardRightBox.left
                  anchors.rightMargin: 4
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: previewCard.rawTitle
                  color: previewCard.isMin ? Commons.Color.muted : Commons.Color.popups.text
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                  font.weight: previewCard.isActive ? Font.Medium : Font.Normal
                  elide: Text.ElideRight
                }

                Row {
                  id: cardRightBox
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: 2

                  Rectangle {
                    visible: previewCard.wsBadge !== "" && !previewCard.cardHovered
                    anchors.verticalCenter: parent.verticalCenter
                    width: cardWsText.implicitWidth + 8
                    height: cardWsText.implicitHeight + 2
                    radius: Style.cornerRadius
                    color: previewCard.onCurrentWs
                      ? Util.alpha(Commons.Color.accent, 0.2)
                      : Util.alpha(Commons.Color.popups.text, 0.1)

                    Text {
                      id: cardWsText
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: previewCard.wsBadge
                      color: previewCard.onCurrentWs ? Commons.Color.accent : Commons.Color.muted
                      font.family: Style.font.family
                      font.pixelSize: Math.max(9, Style.font.bodySmall - 1)
                    }
                  }

                  Rectangle {
                    visible: previewCard.cardHovered && !previewCard.isMin
                    width: Style.space(20)
                    height: Style.space(20)
                    radius: Style.cornerRadius
                    color: cardMinArea.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.16) : "transparent"

                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "–"
                      color: Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    MouseArea {
                      id: cardMinArea
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: if (window.dock) window.dock.minimizeWindow(previewCard.modelData)
                    }
                  }

                  Rectangle {
                    visible: previewCard.cardHovered
                    width: Style.space(20)
                    height: Style.space(20)
                    radius: Style.cornerRadius
                    color: cardCloseArea.containsMouse ? Util.alpha(Commons.Color.urgent, 0.25) : "transparent"

                    Text {
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: "×"
                      color: cardCloseArea.containsMouse ? Commons.Color.urgent : Commons.Color.popups.text
                      font.family: Style.font.family
                      font.pixelSize: Style.font.body
                    }

                    MouseArea {
                      id: cardCloseArea
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: if (window.dock) window.dock.closeWindow(previewCard.modelData)
                    }
                  }
                }
              }

              // Live screencopy preview surface
              Rectangle {
                anchors.top: cardHeader.bottom
                anchors.topMargin: 2
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 5
                anchors.rightMargin: 5
                anchors.bottomMargin: 5
                radius: Math.max(2, Style.cornerRadius - 2)
                color: Util.alpha(Commons.Color.background, 0.7)
                clip: true

                // Fallback icon if window has no captured frame yet (e.g. minimized)
                AppIcon {
                  visible: !liveCap.hasContent
                  anchors.centerIn: parent
                  width: Style.space(32)
                  height: Style.space(32)
                  opacity: 0.7
                  source: window.dock && hoverCard.item ? window.dock.iconFor(hoverCard.item) : ""
                }

                WindowCapture {
                  id: liveCap
                  anchors.fill: parent
                  source: previewCard.modelData ? previewCard.modelData.toplevel : null
                  live: hoverCard.visible && hoverCard.showThumbs
                }
              }
            }
          }
        }
      }

      // MODE B: Compact text window list (when live previews are disabled)
      Flickable {
        visible: hoverCard.interactive && !hoverCard.showThumbs
        width: parent.width
        readonly property int maxVisibleRows: 7
        readonly property int rowH: Math.max(Style.spacing.popupRowHeight, Style.space(30))
        height: Math.min(winListCol.implicitHeight, rowH * maxVisibleRows)
        contentWidth: width
        contentHeight: winListCol.implicitHeight
        clip: true
        interactive: contentHeight > height

        Column {
          id: winListCol
          width: parent.width
          spacing: 2

          Repeater {
            model: (hoverCard.interactive && !hoverCard.showThumbs) ? hoverCard.winList : []

            delegate: Rectangle {
              id: winRow
              required property var modelData
              readonly property bool isActive: !!modelData && !!modelData.toplevel && modelData.toplevel.activated
              readonly property bool isMin: !!modelData && modelData.minimized
              readonly property bool onCurrentWs: !!modelData && !isMin && modelData.workspaceId === window.workspaceId
              readonly property string rawTitle: modelData && modelData.toplevel && modelData.toplevel.title ? String(modelData.toplevel.title) : hoverCard.appName
              readonly property string wsBadge: isMin ? window.tr("minimizedTag") : (modelData && modelData.workspaceId >= 1 ? window.tr("wsPrefix", modelData.workspaceName) : "")
              readonly property bool rowHovered: rowArea.containsMouse || minArea.containsMouse || closeArea.containsMouse

              width: winListCol.width
              height: Math.max(Style.spacing.popupRowHeight, Style.space(30))
              radius: Style.cornerRadius
              color: rowHovered ? Style.hoverFill
                : isActive ? Util.alpha(Commons.Color.accent, 0.12)
                : "transparent"

              MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  if (window.dock) window.dock.bringForward(winRow.modelData)
                  window.clearHoverCard()
                }
              }

              Rectangle {
                id: winDot
                anchors.left: parent.left
                anchors.leftMargin: Style.spacing.controlPaddingX
                anchors.verticalCenter: parent.verticalCenter
                width: 6
                height: 6
                radius: 3
                color: winRow.isActive ? Commons.Color.accent
                  : winRow.isMin ? Util.alpha(Commons.Color.popups.text, 0.25)
                  : Util.alpha(Commons.Color.popups.text, 0.55)
              }

              Text {
                anchors.left: winDot.right
                anchors.leftMargin: Style.spacing.xs
                anchors.right: winRightActions.left
                anchors.rightMargin: Style.spacing.xs
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: winRow.rawTitle
                color: winRow.isMin ? Commons.Color.muted : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.weight: winRow.isActive ? Font.Medium : Font.Normal
                elide: Text.ElideRight
              }

              Row {
                id: winRightActions
                anchors.right: parent.right
                anchors.rightMargin: Style.spacing.xs
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Rectangle {
                  visible: winRow.wsBadge !== "" && !winRow.rowHovered
                  anchors.verticalCenter: parent.verticalCenter
                  width: wsLabel.implicitWidth + Style.spacing.xs * 2
                  height: wsLabel.implicitHeight + 2
                  radius: Style.cornerRadius
                  color: winRow.onCurrentWs
                    ? Util.alpha(Commons.Color.accent, 0.18)
                    : Util.alpha(Commons.Color.popups.text, 0.08)

                  Text {
                    id: wsLabel
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: winRow.wsBadge
                    color: winRow.onCurrentWs ? Commons.Color.accent : Commons.Color.muted
                    font.family: Style.font.family
                    font.pixelSize: Math.max(9, Style.font.bodySmall - 1)
                  }
                }

                Rectangle {
                  visible: winRow.rowHovered && !winRow.isMin
                  width: Style.space(22)
                  height: Style.space(22)
                  radius: Style.cornerRadius
                  color: minArea.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.14) : "transparent"

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "–"
                    color: Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  MouseArea {
                    id: minArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (window.dock) window.dock.minimizeWindow(winRow.modelData)
                  }
                }

                Rectangle {
                  visible: winRow.rowHovered
                  width: Style.space(22)
                  height: Style.space(22)
                  radius: Style.cornerRadius
                  color: closeArea.containsMouse ? Util.alpha(Commons.Color.urgent, 0.25) : "transparent"

                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: "×"
                    color: closeArea.containsMouse ? Commons.Color.urgent : Commons.Color.popups.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                  }

                  MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (window.dock) window.dock.closeWindow(winRow.modelData)
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  // Downloads Stack Popover (macOS-style recent files stack)
  BorderSurface {
    id: downloadsPopover
    readonly property var entries: window.dock ? window.dock.downloadEntries : []

    visible: window.contentShown && window.downloadsOpen && window.stacksShown
    width: Style.space(280)
    height: dlCol.implicitHeight + padding * 2
    x: window.popupX(downloadsSlot, downloadsPopover)
    y: window.popupY(downloadsSlot, downloadsPopover)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: dlCol
      x: downloadsPopover.contentLeftInset
      y: downloadsPopover.contentTopInset
      width: downloadsPopover.width - downloadsPopover.contentLeftInset - downloadsPopover.contentRightInset
      spacing: Style.spacing.xs

      // Header
      Item {
        width: parent.width
        height: Style.space(24)

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: window.tr("downloads")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.weight: Font.Medium
        }

        Rectangle {
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          width: openDlText.implicitWidth + Style.spacing.xs * 2
          height: Style.space(22)
          radius: Style.cornerRadius
          color: openDlMouse.containsMouse ? Style.hoverFill : "transparent"

          Text {
            id: openDlText
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: window.tr("openDownloads") + " ↗"
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }

          MouseArea {
            id: openDlMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              window.downloadsOpen = false
              if (window.dock) window.dock.openDownloadsFolder()
            }
          }
        }
      }

      Rectangle {
        width: parent.width
        height: 1
        color: Util.alpha(Commons.Color.popups.border, 0.45)
      }

      // Empty state
      Item {
        visible: downloadsPopover.entries.length === 0
        width: parent.width
        height: Style.space(42)

        Text {
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: window.tr("downloadsEmpty")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }

      // Recent Downloads list
      Flickable {
        visible: downloadsPopover.entries.length > 0
        width: parent.width
        readonly property int rowH: Math.max(Style.spacing.popupRowHeight, Style.space(28))
        height: Math.min(dlListCol.implicitHeight, rowH * 9)
        contentWidth: width
        contentHeight: dlListCol.implicitHeight
        clip: true
        interactive: contentHeight > height

        Column {
          id: dlListCol
          width: parent.width
          spacing: 2

          Repeater {
            model: downloadsPopover.entries

            delegate: Rectangle {
              id: dlRow
              required property var modelData
              width: dlListCol.width
              height: Math.max(Style.spacing.popupRowHeight, Style.space(28))
              radius: Style.cornerRadius
              color: dlRowMouse.containsMouse ? Style.hoverFill : "transparent"

              Text {
                id: dlGlyph
                anchors.left: parent.left
                anchors.leftMargin: Style.spacing.controlPaddingX
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: dlRow.modelData.isDir ? "▸" : "•"
                color: dlRow.modelData.isDir ? Commons.Color.accent : Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              Text {
                anchors.left: dlGlyph.right
                anchors.leftMargin: Style.spacing.xs
                anchors.right: dlSizeLabel.visible ? dlSizeLabel.left : parent.right
                anchors.rightMargin: Style.spacing.xs
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: String(dlRow.modelData.name || "")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
              }

              Text {
                id: dlSizeLabel
                visible: String(dlRow.modelData.size || "") !== ""
                anchors.right: parent.right
                anchors.rightMargin: Style.spacing.controlPaddingX
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: String(dlRow.modelData.size || "")
                color: Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Math.max(9, Style.font.bodySmall - 1)
              }

              MouseArea {
                id: dlRowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  window.downloadsOpen = false
                  if (window.dock) window.dock.openDownload(dlRow.modelData.path)
                }
              }
            }
          }
        }
      }
    }
  }

  // Right-click context menu (apps, Apps button settings, or Downloads/Trash)
  BorderSurface {
    id: menu

    readonly property var item: window.menuItem
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property var winList: item && item.windows ? item.windows : []
    readonly property bool running: winList.length > 0
    readonly property bool hasUnminimized: {
      for (var i = 0; i < winList.length; i++) if (!winList[i].minimized) return true
      return false
    }
    readonly property var desktopActions: item && window.dock ? window.dock.actionsFor(item).slice(0, 4) : []

    function widestRow() {
      var _item = menu.item
      var _settings = window.settingsMenu
      var _special = window.specialMenuKind
      var _confirm = window.confirmEmptyTrash
      var _trashErr = window.dock ? window.dock.trashError : ""
      var _wins = menu.winList.length
      var _acts = menu.desktopActions.length
      var _lang = Commons.I18n.language
      var w = 0
      for (var i = 0; i < menuColumn.children.length; i++) {
        var child = menuColumn.children[i]
        if (!child || !child.visible) continue
        var cw = child.contentWidth !== undefined ? child.contentWidth : child.implicitWidth
        if (cw > w) w = cw
      }
      return w
    }

    visible: window.contentShown && (!!item || window.settingsMenu || window.specialMenuKind !== "")
    width: Math.max(Style.space(180), Math.min(Style.space(320), Math.ceil(widestRow()))) + padding * 2
    height: menuColumn.implicitHeight + padding * 2
    x: window.popupX(window.menuSlot, menu)
    y: window.popupY(window.menuSlot, menu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: menuColumn
      x: menu.contentLeftInset
      y: menu.contentTopInset
      width: menu.width - menu.contentLeftInset - menu.contentRightInset
      clip: true

      // ---- Downloads / Trash Context Menu ----
      PopupMenuRow {
        visible: window.specialMenuKind === "downloads"
        text: window.tr("openDownloads")
        onTriggered: {
          if (window.dock) window.dock.openDownloadsFolder()
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.specialMenuKind === "downloads"
        text: window.tr("refresh")
        onTriggered: {
          if (window.dock) window.dock.refreshStacks()
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.specialMenuKind === "trash"
        text: window.tr("openTrash")
        onTriggered: {
          if (window.dock) window.dock.openTrash()
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.specialMenuKind === "trash" && !!window.dock && window.dock.trashCount > 0
        highlighted: window.confirmEmptyTrash
        text: window.confirmEmptyTrash
          ? window.tr("confirmEmptyTrash", window.dock ? window.dock.trashCount : 0)
          : (window.tr("emptyTrash") + " (" + (window.dock ? window.dock.trashCount : 0) + ")")
        onTriggered: {
          if (!window.confirmEmptyTrash) {
            window.confirmEmptyTrash = true
            confirmEmptyTrashTimer.restart()
            return
          }
          window.confirmEmptyTrash = false
          confirmEmptyTrashTimer.stop()
          if (window.dock) window.dock.emptyTrash()
          window.closeMenu()
        }
      }

      Item {
        visible: window.specialMenuKind === "trash" && !!window.dock && window.dock.trashError !== ""
        readonly property real contentWidth: trashErrLabel.implicitWidth + Style.spacing.controlPaddingX * 2
        width: parent.width
        height: visible ? Style.space(24) : 0

        Text {
          id: trashErrLabel
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.controlPaddingX
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: window.tr("emptyTrashFailed")
          color: Commons.Color.urgent
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }
      }

      // ---- Dock Settings Menu (right-click on Apps button) ----
      PopupMenuRow {
        id: positionRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.position")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "position"
        onHoveredChanged: if (hovered) window.openSubmenu = "position"
        onTriggered: window.openSubmenu = "position"
      }

      PopupMenuRow {
        id: layoutRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.layout")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "layout"
        onHoveredChanged: if (hovered) window.openSubmenu = "layout"
        onTriggered: window.openSubmenu = "layout"
      }

      PopupMenuRow {
        id: visibilityRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.visibility")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "visibility"
        onHoveredChanged: if (hovered) window.openSubmenu = "visibility"
        onTriggered: window.openSubmenu = "visibility"
      }

      PopupMenuRow {
        id: backgroundRow
        visible: window.settingsMenu
        text: Commons.I18n.t("dock.background")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "background"
        onHoveredChanged: if (hovered) window.openSubmenu = "background"
        onTriggered: window.openSubmenu = "background"
      }

      Rectangle {
        visible: window.settingsMenu
        width: parent.width
        height: visible ? 1 : 0
        color: Util.alpha(Commons.Color.popups.border, 0.4)
      }

      PopupMenuRow {
        id: sizeRow
        visible: window.settingsMenu
        text: window.tr("iconSize")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "size"
        onHoveredChanged: if (hovered) window.openSubmenu = "size"
        onTriggered: window.openSubmenu = "size"
      }

      PopupMenuRow {
        id: zoomRow
        visible: window.settingsMenu
        text: window.tr("hoverZoom")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "zoom"
        onHoveredChanged: if (hovered) window.openSubmenu = "zoom"
        onTriggered: window.openSubmenu = "zoom"
      }

      PopupMenuRow {
        id: indicatorRow
        visible: window.settingsMenu
        text: window.tr("runningIndicators")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "indicators"
        onHoveredChanged: if (hovered) window.openSubmenu = "indicators"
        onTriggered: window.openSubmenu = "indicators"
      }

      PopupMenuRow {
        id: optionsRow
        visible: window.settingsMenu
        text: window.tr("behavior")
        submenu: true
        submenuBefore: window.submenuBefore
        highlighted: window.openSubmenu === "options"
        onHoveredChanged: if (hovered) window.openSubmenu = "options"
        onTriggered: window.openSubmenu = "options"
      }

      // ---- App Context Menu ----
      Item {
        visible: !window.settingsMenu && window.specialMenuKind === "" && !!menu.item
        width: parent.width
        height: visible ? Style.space(24) : 0

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.controlPaddingX
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: menu.item && window.dock ? window.dock.displayNameFor(menu.item) : ""
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.weight: Font.Medium
          elide: Text.ElideRight
        }
      }

      Repeater {
        model: !window.settingsMenu && window.specialMenuKind === "" && menu.running ? menu.winList.slice(0, 6) : []

        delegate: Rectangle {
          id: ctxWinRow
          required property var modelData
          readonly property bool isActive: !!(modelData && modelData.toplevel && modelData.toplevel.activated)
          readonly property string winTitle: modelData && modelData.toplevel && modelData.toplevel.title
            ? String(modelData.toplevel.title) : "Window"
          readonly property string displayText: (modelData.minimized ? "[" + window.tr("minimizedTag") + "] " : "") + winTitle
          readonly property real contentWidth: ctxWinLabel.implicitWidth + Style.spacing.controlPaddingX * 3 + Style.font.body

          width: menuColumn.width
          height: Style.spacing.popupRowHeight
          radius: Style.cornerRadius
          color: ctxWinMouse.containsMouse ? Style.hoverFill : "transparent"

          Text {
            id: ctxWinLabel
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: Style.spacing.controlPaddingX
            anchors.right: ctxWinCheck.visible ? ctxWinCheck.left : parent.right
            anchors.rightMargin: Style.spacing.controlPaddingX
            textFormat: Text.PlainText
            text: ctxWinRow.displayText
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            elide: Text.ElideRight
          }

          Text {
            id: ctxWinCheck
            visible: ctxWinRow.isActive
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: Style.spacing.controlPaddingX
            textFormat: Text.PlainText
            text: "✓"
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          MouseArea {
            id: ctxWinMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              window.dock.bringForward(ctxWinRow.modelData)
              window.closeMenu()
            }
          }
        }
      }

      Rectangle {
        visible: !window.settingsMenu && window.specialMenuKind === "" && menu.running
        width: parent.width
        height: visible ? 1 : 0
        color: Util.alpha(Commons.Color.popups.border, 0.4)
      }

      Repeater {
        model: !window.settingsMenu && window.specialMenuKind === "" ? menu.desktopActions : []

        delegate: PopupMenuRow {
          required property var modelData
          text: String(modelData.name || "")
          onTriggered: {
            window.dock.runAction(modelData)
            window.closeMenu()
          }
        }
      }

      Rectangle {
        visible: !window.settingsMenu && window.specialMenuKind === "" && menu.desktopActions.length > 0
        width: parent.width
        height: visible ? 1 : 0
        color: Util.alpha(Commons.Color.popups.border, 0.4)
      }

      PopupMenuRow {
        visible: !window.settingsMenu && window.specialMenuKind === "" && menu.hasEntry && menu.running
        text: Commons.I18n.t("dock.newWindow")
        onTriggered: {
          window.dock.launch(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: !window.settingsMenu && window.specialMenuKind === "" && menu.hasUnminimized
        text: menu.winList.length > 1 ? window.tr("minimizeAll") : window.tr("minimize")
        onTriggered: {
          window.dock.minimizeAll(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: !window.settingsMenu && window.specialMenuKind === "" && menu.hasEntry
        text: menu.item && menu.item.pinned ? Commons.I18n.t("dock.removeFromDock") : Commons.I18n.t("dock.keepInDock")
        onTriggered: {
          window.dock.setPinned(menu.item.key, !menu.item.pinned)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: !window.settingsMenu && window.specialMenuKind === "" && menu.running
        text: menu.winList.length > 1
          ? (Commons.I18n.t("dock.quit") + " (" + menu.winList.length + ")")
          : Commons.I18n.t("dock.quit")
        onTriggered: {
          window.dock.quit(menu.item)
          window.closeMenu()
        }
      }
    }
  }

  // Settings Submenu
  BorderSurface {
    id: submenu

    function widestOf(showing) {
      var _sub = window.openSubmenu
      var _lang = Commons.I18n.language
      var width = 0
      for (var i = 0; i < submenuColumn.children.length; i++) {
        var choice = submenuColumn.children[i]
        if ((choice.visible || !showing) && choice.contentWidth > width) width = choice.contentWidth
      }
      return width
    }

    readonly property Item row: window.openSubmenu === "position" ? positionRow
      : window.openSubmenu === "layout" ? layoutRow
      : window.openSubmenu === "visibility" ? visibilityRow
      : window.openSubmenu === "background" ? backgroundRow
      : window.openSubmenu === "size" ? sizeRow
      : window.openSubmenu === "zoom" ? zoomRow
      : window.openSubmenu === "indicators" ? indicatorRow
      : window.openSubmenu === "options" ? optionsRow
      : null

    visible: menu.visible && window.settingsMenu && !!row
    width: Math.max(Style.space(180), Math.ceil(widestOf(true))) + padding * 2
    height: submenuColumn.implicitHeight + padding * 2
    x: window.submenuX(submenu)
    y: window.submenuY(row, submenu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: submenuColumn
      x: submenu.contentLeftInset
      y: submenu.contentTopInset
      width: submenu.width - submenu.contentLeftInset - submenu.contentRightInset

      Repeater {
        model: [["top", Commons.I18n.t("dock.positionTop")], ["bottom", Commons.I18n.t("dock.positionBottom")], ["left", Commons.I18n.t("dock.positionLeft")], ["right", Commons.I18n.t("dock.positionRight")]]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "position" && modelData[0] !== window.barEdge
          text: modelData[1]
          checked: window.position === modelData[0]
          onTriggered: {
            if (modelData[0] !== window.position) window.moveTo(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["dwindle", Commons.I18n.t("dock.layoutTiling")], ["floating", Commons.I18n.t("dock.layoutFloating")], ["scrolling", Commons.I18n.t("dock.layoutScrolling")]]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "layout"
          text: modelData[1]
          checked: !!window.dock && (window.dock.modes[window.workspaceId] || "dwindle") === modelData[0]
          onTriggered: {
            window.setLayout(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [
          ["floating", window.tr("floatingWorkspaces")],
          ["always", Commons.I18n.t("dock.visibilityAlways")],
          ["first-app", Commons.I18n.t("dock.visibilityFirstApp")],
          ["hidden", Commons.I18n.t("dock.visibilityHidden")]
        ]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "visibility"
          text: modelData[1]
          checked: !!window.dock && window.dock.visibility === modelData[0]
          onTriggered: {
            window.dock.setVisibilityMode(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["auto", Commons.I18n.t("dock.backgroundAuto")], ["glassy", Commons.I18n.t("dock.backgroundGlassy")], ["none", Commons.I18n.t("dock.backgroundClear")]]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "background"
          text: modelData[1]
          checked: !!window.dock && window.dock.background === modelData[0]
          onTriggered: {
            Util.execDetached("omarchy-dock background " + modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [[28, window.tr("compactSize")], [32, window.tr("defaultSize")], [38, window.tr("mediumSize")], [46, window.tr("largeSize")]]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "size"
          text: modelData[1]
          checked: !!window.dock && window.dock.configuredIconSize === modelData[0]
          onTriggered: {
            window.dock.setPluginSetting("iconSize", modelData[0])
            window.closeMenu()
          }
        }
      }

      PopupMenuRow {
        readonly property int sz: window.dock ? window.dock.configuredIconSize : 32
        visible: window.openSubmenu === "size" && sz !== 28 && sz !== 32 && sz !== 38 && sz !== 46
        text: window.tr("customSize", sz)
        checked: true
        onTriggered: window.closeMenu()
      }

      Repeater {
        model: [["off", window.tr("zoomOff")], ["subtle", window.tr("zoomSubtle")], ["macos", window.tr("zoomMacos")]]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "zoom"
          text: modelData[1]
          checked: !!window.dock && window.dock.magnification === modelData[0]
          onTriggered: {
            window.dock.setPluginSetting("magnification", modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["dots", window.tr("indDots")], ["dashes", window.tr("indDashes")], ["single", window.tr("indSingle")]]

        delegate: PopupMenuRow {
          required property var modelData
          visible: window.openSubmenu === "indicators"
          text: modelData[1]
          checked: !!window.dock && window.dock.indicatorStyle === modelData[0]
          onTriggered: {
            window.dock.setPluginSetting("indicatorStyle", modelData[0])
            window.closeMenu()
          }
        }
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optWindowPicker")
        checked: !!window.dock && window.dock.showWindowPopover
        onTriggered: window.dock.setPluginSetting("showWindowPopover", !window.dock.showWindowPopover)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optLivePreviews")
        checked: !!window.dock && window.dock.livePreviews
        onTriggered: window.dock.setPluginSetting("livePreviews", !window.dock.livePreviews)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optDodgeWindows")
        checked: !!window.dock && window.dock.dodgeWindows
        onTriggered: window.dock.setPluginSetting("dodgeWindows", !window.dock.dodgeWindows)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optBounce")
        checked: !!window.dock && window.dock.bounceAnimation
        onTriggered: window.dock.setPluginSetting("bounceAnimation", !window.dock.bounceAnimation)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optDragUnpin")
        checked: !!window.dock && window.dock.dragOffUnpin
        onTriggered: window.dock.setPluginSetting("dragOffUnpin", !window.dock.dragOffUnpin)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optBadges")
        checked: !!window.dock && window.dock.showBadges
        onTriggered: window.dock.setPluginSetting("showBadges", !window.dock.showBadges)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optOpticalScale")
        checked: !!window.dock && window.dock.opticalNormalize
        onTriggered: window.dock.setPluginSetting("opticalNormalize", !window.dock.opticalNormalize)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optIsolateWs")
        checked: !!window.dock && window.dock.isolateWorkspace
        onTriggered: window.dock.setPluginSetting("isolateWorkspace", !window.dock.isolateWorkspace)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optSeparator")
        checked: !!window.dock && window.dock.showSeparator
        onTriggered: window.dock.setPluginSetting("showSeparator", !window.dock.showSeparator)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optStacks")
        checked: !!window.dock && window.dock.showStacks
        onTriggered: window.dock.setPluginSetting("showStacks", !window.dock.showStacks)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optScrollCycle")
        checked: !!window.dock && window.dock.scrollToCycle
        onTriggered: window.dock.setPluginSetting("scrollToCycle", !window.dock.scrollToCycle)
      }

      PopupMenuRow {
        visible: window.openSubmenu === "options"
        text: window.tr("optClickMinimize")
        checked: !!window.dock && window.dock.clickActiveMinimizes
        onTriggered: window.dock.setPluginSetting("clickActiveMinimizes", !window.dock.clickActiveMinimizes)
      }
    }
  }
}
