# omarchy-macos

A **macOS 26 Tahoe (Liquid Glass)** desktop transformation for **Omarchy 4.6+** (Quickshell + Hyprland), built entirely with isolated user plugins under `~/.config/omarchy/` — never touching `/usr/share/omarchy/`.

> Actively developed — pull and re-run `./install.sh` anytime to get the latest updates.

## What's Included

### Top Menu Bar (`28px` Liquid Glass)
- **Apple System Menu + About This Mac** (`nomanbinbasheer.macos-apple-menu`) — Liquid Glass dropdown with a native-style *About* modal (`AboutWindow.qml`), *System Settings*, *Appearance & Themes*, *Force Quit Active App*, *Sleep*, *Restart*, *Shut Down*, and *Lock Screen*. Right-click opens Omarchy's root menu.
- **macOS Liquid Glass Command Menu** (`nomanbinbasheer.menu`) — Replaces stock `omarchy.menu` with a floating macOS 26 Tahoe Liquid Glass command palette & SF Symbols icon set.
- **Active App + File / Window Menus** (`nomanbinbasheer.macos-active-app`) — Bold active application title with working **File** and **Window** menus and macOS hover-switching.
- **macOS Spaces** (`nomanbinbasheer.macos-workspaces`) — Frosted glass pill for the active workspace and minimal dots for empty spaces (scroll to switch, click active pill to cycle layout).
- **AI Agents Liquid Glass Panel** (`nomanbinbasheer.agents`) — Apple Intelligence SF Symbols `sparkles` menu bar icon and floating Liquid Glass usage/limits panel.
- **macOS Wi-Fi** (`nomanbinbasheer.macos-wifi`) — Exact 3-bar SF Symbols Wi-Fi icon with a frosted Liquid Glass live network scanner, signal indicators, 1-click reconnect, and inline password prompt.
- **macOS Network panel** (`abdullah.network`, opt-in with `./install.sh --wifi-panel`) — Full Wi-Fi panel in place of the compact picker:
  - **Search:** cached list on open, a real scan on every open (and on hovering the icon), a ↻ button that spins until NetworkManager finishes, and a rescan when the radio comes back.
  - **Joining:** ~0.4 s joins to saved networks and ~1–2 s to new ones (it targets the channel already in the scan cache instead of scanning everything). If an access point refuses the laptop, it fails within a second rather than after 25.
  - **Errors and control:** honest messages (wrong password / out of range / refused / no response), Cancel (✕ or Esc), and click-to-switch while connecting.
  - **Network details:** per-network `Saved · 72% · 2.4 GHz`, right-click to change a saved password, and *Other Network…* for hidden SSIDs.
  - **When things go wrong:** clear Wi-Fi-off / no-networks / adapter-missing states with one-click fixes, and a `wifi-watchdog` user service that notifies on drops and rejoins the best saved network.
  - Helpers live in `bin/wifi-connect`, `bin/wifi-recover` and `bin/wifi-watchdog`.
- **macOS Battery Capsule** (`nomanbinbasheer.macos-battery`) — Horizontal battery capsule with live fill, charging indicator, optional `%` (right-click to toggle), and Liquid Glass power mode switcher.
- **Spotlight Search** (`nomanbinbasheer.macos-spotlight`) — Vector magnifying glass toggling the Omarchy launcher.
- **macOS 26 Tahoe Control Center** (`nomanbinbasheer.macos-control-center`) — Independent floating Liquid Glass capsules & circles with Fresnel specular rims, exact Apple SF Symbols (`switch.2`, `wifi`, `bluetooth`, `sun.min/max`, `speaker.wave.3`, `airplayaudio`, `backward/play/forward.fill`), and in-place drill-down pickers for **Wi-Fi**, **Bluetooth**, **Sound (Output/Input)**, and **Display**, plus **Night Shift**, **Focus / DND**, **Capture**, and **Now Playing (MPRIS)**.
- **macOS Far-Right Clock** (`nomanbinbasheer.macos-clock`) — `Mon Dec 7  10:51 PM` with a Liquid Glass calendar popup (right-click toggles 12h/24h).

### Floating Liquid Glass Tray & Utility Panels
- **macOS Weather** (`nomanbinbasheer.macos-weather`) — Replaces stock `omarchy.weather` with an atmospheric Liquid Glass hero card, multi-color Apple Weather SVGs, clickable city search, floating stat pills (**Feels Like**, **Wind**, **Humidity**), and a **3-Day Forecast** with proportional temperature range bars.
- **macOS World Clock** (`nomanbinbasheer.macos-world-clock`) — Replaces stock `omarchy.elsewhen` with floating day/night Liquid Glass city cards, multi-color weather icons, interactive 3D spinning globe, draggable daylight time-scrubber, and glass city search (preserves your configured cities).
- **macOS Superwhisper** (`nomanbinbasheer.macos-superwhisper`) — Automatically upgrades `superwhisper.panel` (if installed) with an Apple Green toggle, System Settings colored SF Symbol badges (**Language**, **Tone**, **Microphone**, **View History**, **Settings**), and a frosted click-to-copy dictation card.
- **macOS System Usage — CPU & Memory** (`abdullah.system-usage`) — Floating Liquid Glass Activity Monitor with a live `CPU | RAM` segmented switcher, 2×2 colored SF Symbol metric tiles, ranked top process pills, and a 4-column per-core meter grid.
- **macOS Prayer Times** (`abdullah.prayer-times`) — Floating Liquid Glass timetable with sky-colored SF Symbol badges for each prayer (**Fajr**, **Sunrise**, **Dhuhr**, **Asr**, **Maghrib**, **Isha**), upcoming prayer highlight pill, and a circular glass refresh button.

### Dock & Applications Launcher (`nomanbinbasheer.dock`)
- **Floating Liquid Glass Dock** — Raised-cosine hover magnification with neighbor spread, macOS launch bounce, floating glass tooltips, running dots, and frosted context menus.
- **macOS 26 Tahoe Applications Launcher** — Frosted glass window, real Spotlight `TextInput` search bar with I-beam cursor & blinking selection caret, category filter pills, Grid/List toggle, and full-color **MacTahoe** squircle app icons.

### Windows, Traffic-Light Titlebars & macOS Snapping
- **macOS 26 Tahoe Window Chrome & Motion** (`hypr/macos-blur.lua`, `hypr/macos-looknfeel.lua`) — `14px` superellipse rounding, soft elevation shadows, multi-pass Liquid Glass frosted blur, spring motion curves, and authentic left-aligned **Red / Yellow / Green traffic-light titlebars** (`hyprbars`) with double-click zoom.
- **macOS Inline Traffic Lights** (`nomanbinbasheer.macos-inline-lights`, `bin/macos-inline-lights-state`) — Quickshell service plugin rendering inline Red / Yellow / Green traffic-light window controls directly inside T3 Code's top-left header.
- **macOS 26 Tahoe Liquid Glass Notifications** (`nomanbinbasheer.notifications`) — Translucent frosted Liquid Glass notification banners with diagonal Fresnel catchlight rim, Apple app icons, grouped stacks, inline actions, Do Not Disturb, and history (paired with Hyprland `omarchy-notifications` layer blur).
- **macOS Sequoia/Tahoe Window Snapping** (`bin/macos-window-snap`, `hypr/macos-bindings.lua`) — Full Window menu integration plus `Ctrl + Alt + Left/Right` (50/60/40% snap cycle), `Ctrl + Alt + Up/Return` (Fill/Zoom), `Ctrl + Alt + Down/C` (Center), and `Ctrl + Alt + P` (Tile two windows side-by-side).

### Visual Polish & Assets
- **Apple SF Symbols SVG Library** (`assets/macos-sf/`) — Crisp vector SF Symbols and multi-color Apple Weather SVGs shared across every top bar icon, Control Center, Wi-Fi picker, Agents, Weather, World Clock, Superwhisper, System Usage, and Prayer Times.

---

## Requirements

- **Omarchy `4.6.0` or newer**
- `git`, `python3`, `rsync` (optional, falls back to `cp`)

---

## Quick Install (For Teammates)

```bash
git clone https://github.com/NomanBinBasheer/omarchy-macos.git
cd omarchy-macos
./install.sh
```

What `./install.sh` does safely:
1. Saves timestamped backups of your `~/.config/omarchy/shell.json`, `shell.toml`, and `~/.config/hypr/hyprland.lua` in `~/.config/omarchy/backups/`.
2. Copies all plugins to `~/.config/omarchy/plugins/` and SF Symbols SVGs to `~/.config/omarchy/assets/macos-sf/`.
3. Validates every plugin with `omarchy plugin validate`.
4. Installs the [MacTahoe icon theme](https://github.com/vinceliuice/MacTahoe-icon-theme) into `~/.local/share/icons/MacTahoe` (pass `--skip-icons` to skip).
5. Merges the macOS layout into your `shell.json` while **preserving your existing custom widgets and tray items** (pass `--no-agents` to keep stock `omarchy.agents`).
6. Sets the bar height to `28px` in `shell.toml` and adds a clearly marked `-- BEGIN omarchy-macos` blur block to `hyprland.lua`.
7. Reloads Hyprland and restarts `omarchy-shell`.

### Getting Updates Later

```bash
cd omarchy-macos
git pull
./install.sh
```

To use the full `abdullah.network` Wi-Fi panel instead of the compact `macos-wifi` picker (a plain re-run keeps whichever is already on your bar):

```bash
./install.sh --wifi-panel
```

Or to update only plugins and icons without touching `shell.json`/`hyprland.lua`:

```bash
git pull && ./install.sh --plugins-only
```

### Uninstall / Revert to Stock Omarchy

```bash
./uninstall.sh
```

---

## Maintainer Workflow (Pushing New Changes)

After editing plugins or assets live in `~/.config/omarchy/`:

```bash
cd ~/Projects/omarchy-macos
./sync.sh
git diff
git add -A && git commit -m "Describe your change" && git push
```

`./sync.sh` pulls your latest plugins & SVGs into the repo, verifies there are no hardcoded `/home/<user>/` paths, and runs `omarchy plugin validate` on every plugin.
