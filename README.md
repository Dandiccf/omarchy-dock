<div align="center">

# Enhanced Dock for Omarchy

**A macOS & Fedora GNOME-inspired drop-in upgrade for Omarchy 4.6+'s native `omarchy.dock` shell plugin.**

[![Omarchy 4.6+](https://img.shields.io/badge/Omarchy-4.6%2B-7aa2f7?style=for-the-badge&logo=linux&logoColor=white)](https://omarchy.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-bb9af7?style=for-the-badge)](LICENSE)
[![Quickshell / QML](https://img.shields.io/badge/Quickshell-QML-7dcfff?style=for-the-badge)](https://quickshell.outfoxxed.me/)
[![Omarchy Plugin Marketplace](https://img.shields.io/badge/Omarchy-Marketplace-9ece6a?style=for-the-badge)](https://omarchyplugins.com/)

<br/>

![Enhanced Dock Preview](preview.png)

</div>

---

## Why Enhanced Dock?

Omarchy 4.6 introduced a clean, minimal built-in dock (`omarchy.dock`). **Enhanced Dock** (`dandiccf.dock`) declares `"clonedFrom": "omarchy.dock"` so enabling it **replaces the stock dock in place** — keeping 100% compatibility with native `omarchy dock` CLI commands (`position`, `background`, `pin`, `unpin`, `pinned`), `shell.json`, the native App Grid, and Omarchy's live icon/theme pipeline — while leaving `/usr/share/omarchy` completely untouched across Omarchy updates.

### Stock `omarchy.dock` vs. Enhanced Dock

| Capability | Stock `omarchy.dock` | Enhanced Dock (`dandiccf.dock`) |
| --- | :---: | :---: |
| Native `omarchy dock` CLI & `shell.json` pins | ✅ | ✅ |
| Floating-only visibility (always visible on floating, auto-hide on tiling/scrolling) | — | ✅ |
| Intellihide (dodges overlapping floating windows) | — | ✅ |
| Hover tooltips & live Wayland (`ScreencopyView`) window preview picker | — | ✅ |
| Fedora GNOME multi-window counter dots (`1–4`) + focused app highlight | — | ✅ |
| Separate macOS section for unpinned running apps | — | ✅ |
| Live GPU-fluid drag-to-resize dividers (`24 px`–`72 px`) | — | ✅ |
| Theme-adaptive **Downloads** stack & **Waste-Bin** (Papercraft & Arcade SVGs) | — | ✅ |
| Optical cap-height icon normalization (aligns SVGs & full-bleed PNGs) | — | ✅ |
| Unread mail (**Lumi** `SystemTray`) & notification / urgent badges | — | ✅ |
| Launch & attention bounce, drag-off-dock to unpin, scroll-to-cycle windows | — | ✅ |
| Automatic localization via `Commons.I18n` (17 languages) | — | ✅ |

---

## Key Features

### Visibility & Workspace Awareness
- **Floating-Only Mode:** Stays visible on floating workspaces and tucks cleanly out of the way on tiling/scrolling workspaces until your pointer reaches the screen edge.
- **Intellihide ("Dodge Windows"):** Automatically tucks when a floating window overlaps the dock shelf so you never lose screen space.
- **No-Warp Focus Protection:** Temporarily suppresses Hyprland cursor warps when clicking or launching from the dock, and keeps the dock revealed under your pointer when switching to a tiled workspace.

### Live Previews, Indicators & Badges
- **Live Wayland Window Previews:** Hover any running app for live `ScreencopyView` thumbnails (or a compact text-list fallback) with workspace tags and one-click **Focus**, **Minimize (`–`)**, **Close (`×`)**, or **New Window (`+`)**.
- **Fedora GNOME Running Indicators:** Crisp uniform multi-window counter dots (`1–4`), dimmed dots for minimized windows, and a subtle rounded highlight tile behind the focused app — plus switchable **Dashes** and **Single dot (macOS)** styles.
- **Live Unread & Alert Badges:** Shows live unread mail counts from **Lumi** (`io.github.Dandiccf.Lumi` via `SystemTray`), Omarchy desktop notification counters, and Hyprland `urgent` flags.

### macOS Ergonomics & Theme Polish
- **Pinned Hub `|` Unpinned Running Apps `|` Downloads & Waste-Bin:** Drag an unpinned app across the divider into the Hub to pin it, or drag a pinned app off the dock until **Release to unpin** appears.
- **Fluid Drag-to-Resize Dividers:** Drag either divider line to resize smoothly between `24 px` and `72 px` with zero stutter; double-click to reset to the `32 px` default; right-click to open Dock Settings.
- **Theme-Adaptive Downloads & Trash Icons:** Ships custom Omarchy **Papercraft** and **Arcade** SVG templates rendered automatically into your active palette on every `omarchy theme set` or `omarchy icons set`.
- **Bi-Directional Optical Icon Normalization:** Measures icon alpha bounds once (cached under `~/.local/state/omarchy/dandiccf.dock/`) so oversized `100%` full-bleed third-party PNGs and compact Omarchy SVGs sit along one uniform `84%` cap-height baseline.

---

## Controls Cheat Sheet

| Interaction | Action |
| --- | --- |
| **Hover** app icon | Show app tooltip or live window preview / picker popover |
| **Left-click** app icon | Launch app, focus window, or cycle windows (optional click-active-to-minimize) |
| **Middle-click** app icon | Open a new window |
| **Scroll wheel** over running icon | Cycle forward / backward through that app's open windows |
| **Right-click** app icon | Window list, `.desktop` quick actions, New Window, Minimize, Pin/Unpin, Quit |
| **Drag** icon horizontally | Reorder within Hub (or drag unpinned app into Hub to pin) |
| **Drag** pinned icon away from dock | Unpin from dock (**Release to unpin**) |
| **Drag** either `\|` divider line | Live-resize dock (`24 px`–`72 px`); **double-click** resets to `32 px` |
| **Right-click** Apps Grid or divider | Open full **Dock Settings** menu |
| **Left-click** Downloads / Trash | Open recent Downloads stack popover / open `trash:///` |

---

## Installation

### Via Omarchy CLI (Recommended)

```bash
omarchy plugin add https://github.com/Dandiccf/omarchy-dock.git --enable
omarchy restart shell
```

### Via Omarchy Plugin Marketplace

Search for **Enhanced Dock** at [omarchyplugins.com](https://omarchyplugins.com/) or inside your Omarchy Plugin Manager widget.

### Update

```bash
omarchy plugin update dandiccf.dock
omarchy restart shell
```

---

## Settings & Storage

Right-click the **3×3 Apps Grid** button **or either `|` divider line** to configure:

- **Position**, **Layout**, **Visibility** (*Floating workspaces*, *Always*, *Until first app*, *Hidden*), and **Background**
- **Icon Size** presets (`28 px`, `32 px`, `38 px`, `46 px`, or custom via drag-resize)
- **Hover Zoom** (*Off*, *Subtle*, *macOS Wave*)
- **Running Indicators** (*Dots (GNOME)*, *Dashes*, *Single dot (macOS)*)
- **Behavior toggles:** Window picker on hover, Live window previews, Dodge windows, Bounce on launch & urgent, Drag off dock to unpin, Notification & mail badges, Optical icon size normalization, Isolate current workspace, Separate running apps, Downloads & Trash, Scroll to cycle windows, Click active to minimize.

All machine-local settings, rendered theme SVGs, and optical-scale caches are stored under `~/.local/state/omarchy/dandiccf.dock/` — leaving your plugin checkout completely clean for `omarchy plugin update` and leaving `~/.config/omarchy/shell.json` untouched with standard Omarchy keys only.

### Built-in Translations (17 Languages)

Enhanced Dock automatically follows Omarchy's active shell language (`Commons.I18n.language`) with full UI translations for **English**, **Deutsch**, **Español**, **Français**, **Português**, **Italiano**, **Nederlands**, **Polski**, **Svenska**, **Dansk**, **Norsk**, **Русский**, **Українська**, **Türkçe**, **日本語**, **한국어**, and **中文 (简体 / 繁體)** — falling back cleanly to English for any other locale.

---

## Dependencies

All core dependencies are included with a standard **Omarchy 4.6+** installation:

- **Omarchy 4.6+** (`omarchy-shell` / Quickshell, Hyprland, `omarchy-dock` CLI)
- **`python3`** — used for Downloads folder listing, local icon indexing, and optical icon bounding-box normalization
- **`librsvg` (`rsvg-convert`, optional)** — used to measure SVG alpha bounds for optical icon normalization (falls back gracefully if absent)
- **`glib2` (`gio`) & `xdg-utils` (`xdg-open`, `xdg-user-dir`)** — used for opening/emptying Trash and opening Downloads items

---

## Removal & Reverting to Stock Dock

To temporarily switch back to Omarchy's built-in dock:

```bash
omarchy plugin disable dandiccf.dock
omarchy plugin enable omarchy.dock
omarchy restart shell
```

To completely remove the plugin and its local state:

```bash
omarchy plugin remove dandiccf.dock
omarchy plugin enable omarchy.dock
rm -rf ~/.local/state/omarchy/dandiccf.dock
omarchy restart shell
```

---

## License

Released under the [MIT License](LICENSE). Built on top of Omarchy 4.6's native `omarchy.dock` plugin architecture.
