# Enhanced Dock for Omarchy (`dandiccf.dock`)

A full-featured macOS & Fedora GNOME-inspired drop-in replacement for Omarchy 4.6's built-in `omarchy.dock` shell plugin.

Because it declares `"clonedFrom": "omarchy.dock"`, enabling it automatically replaces the stock dock while keeping all `omarchy dock` CLI commands (`position`, `background`, `pin`, `unpin`, `pinned`) working seamlessly and leaving `/usr/share/omarchy` untouched across Omarchy updates.

## Install

```bash
omarchy plugin add https://github.com/Dandiccf/omarchy-dock.git --enable
omarchy restart shell
```

## Update

```bash
omarchy plugin update dandiccf.dock
omarchy restart shell
```

## Features

- **Floating-Only Mode & Intellihide:** Visible on floating workspaces (automatically dodging overlapping floating windows) and auto-hidden on tiling/scrolling workspaces until your pointer reaches the screen edge.
- **Live Window Previews & Picker:** Hover any running app for live Wayland `ScreencopyView` window thumbnails (or a compact text list) with workspace tags and one-click focus, minimize (`–`), close (`×`), or launch (`+`).
- **Fedora GNOME Running Indicators:** Crisp uniform multi-window counter dots (1–4) with a subtle backdrop highlight on the focused app, plus switchable *Dashes* or *Single dot (macOS)* styles.
- **macOS Sections & Live Drag-Resize:** Pinned Hub apps separated from unpinned running apps and from the Downloads/Trash area by draggable dividers (`24 px`–`72 px` live GPU-scaled resize; double-click to reset to `32 px`), with bi-directional optical icon normalization (~84% macOS squircle grid) across both Omarchy theme SVGs and full-bleed third-party icons.
- **Theme-Adaptive Downloads Stack & Waste-Bin:** Custom Omarchy **Papercraft** and **Arcade** SVG templates rendered live into your active theme's palette on every `omarchy theme set` / `omarchy icons set`.
- **Unread Mail & Notification Badges:** Live unread mail badge for **Lumi** (`SystemTray`), Omarchy desktop notification counters, and Hyprland `urgent` indicators.
- **macOS Polish:** Launch & attention bounce animation, drag-off-dock to unpin, scroll wheel over running icons to cycle windows, `.desktop` quick actions in right-click menus, optional workspace isolation, no unwanted Hyprland cursor warps, and automatic English/German UI localization.

## Settings

Right-click the **3×3 Apps Grid** button **or either divider line** on the dock to configure **Position**, **Layout**, **Visibility**, **Background**, **Icon Size**, **Hover Zoom**, **Running Indicators**, and **Behavior** toggles. Machine-local preferences and rendered theme SVGs live under `~/.local/state/omarchy/dandiccf.dock/` so the plugin checkout stays permanently clean for `omarchy plugin update`.

## Revert to Stock Dock

```bash
omarchy plugin disable dandiccf.dock
```
