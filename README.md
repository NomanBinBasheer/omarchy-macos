# omarchy-macos

A complete **macOS 26 Tahoe (Liquid Glass)** desktop suite for **Omarchy 4.6+** (Quickshell + Hyprland), built entirely with isolated user plugins under `~/.config/omarchy/` — never modifying `/usr/share/omarchy/`, and fully reversible with `./uninstall.sh`.

![omarchy-macos Hero Desktop — Clear Liquid Glass Menu Bar, Tahoe Finder, frosted traffic-light titlebars, and Floating Dock](docs/screenshots/hero-desktop.webp)

> **Want a zero-code, 1-click theme first?** Pair this suite with the companion **[Tahoe](https://github.com/NomanBinBasheer/omarchy-tahoe-theme)** Omarchy 4.7 Supertheme (pure-data dark & light palettes, alpine/glass wallpapers, left traffic-light titlebars, custom cursors, and a GLSL Liquid Glass screensaver).

---

## Gallery

| | |
| :---: | :---: |
| ![Liquid Glass Activity Monitor — CPU](docs/screenshots/activity-monitor-cpu.webp)<br>**Liquid Glass Activity Monitor (CPU)** — Live clock, temp, load, power profile, top consumers & 16-core meter grid | ![Liquid Glass Activity Monitor — Memory](docs/screenshots/activity-monitor-ram.webp)<br>**Liquid Glass Activity Monitor (Memory)** — Used, available, file cache, swap, stalls & top memory consumers |
| ![Interactive Tahoe Control Center](docs/screenshots/control-center.webp)<br>**Tahoe Liquid Glass Control Center** — Wi-Fi, Bluetooth, Night Shift, Focus, Display, Sound & Now Playing | ![macOS 27 AirPods Pro Menu](docs/screenshots/airpods-pro.webp)<br>**AirPods Pro Integration** — Live bud/case battery, Listening Modes (ANC / Transparency / Adaptive / Off) & Conversation Awareness |
| ![Control Center Sound Drill-Down](docs/screenshots/control-center-sound.webp)<br>**Sound Output & Input Switcher** — In-place Control Center drill-down & smart menu bar audio picker | ![macOS 27 GLSL Liquid Glass OSD & About modal](docs/screenshots/osd-and-about.webp)<br>**macOS 27 GLSL Volume HUD & About Omarchy** — Refractive shader capsule & native specs modal |
| ![Mission Control with Spaces bar and live window spread](docs/screenshots/mission-control.webp)<br>**Mission Control & Spaces** — Finger-tracking 3-finger swipes, live Spaces strip & drag-to-move | ![macOS 26 Tahoe Applications Launcher](docs/screenshots/apps-launcher.webp)<br>**Applications Launcher** — Spotlight search, category pills & MacTahoe squircle grid |
| ![Atmospheric Liquid Glass Weather](docs/screenshots/weather.webp)<br>**Atmospheric Liquid Glass Weather** — Live conditions, stat pills & 3-day temperature range forecast | ![World Clock 3D Spinning Globe](docs/screenshots/world-clock-globe.webp)<br>**World Clock 3D Globe** — Interactive spinning globe & multi-timezone daylight scrubber |
| ![Liquid Glass Notification Banners](docs/screenshots/notifications.webp)<br>**Liquid Glass Notifications** — Translucent stacked banners with Fresnel catchlight rims | ![macOS 26 Tahoe Lock Screen](docs/screenshots/lock-screen.webp)<br>**Tahoe Lock Screen (`--with-lock`)** — Clean glass typography, avatar & Touch ID / password unlock |

---

## Highlights

- **Authentic 28px Liquid Glass Menu Bar** — System menu + *About* modal, bold active app with working **File / Window** menus, Spaces pills, live **Sound**, **Wi-Fi**, **Battery**, **AirPods**, **Spotlight**, **AI Agents**, and **Clock + Calendar**.
- **Interactive Tahoe Control Center** — Floating Liquid Glass capsules & circular buttons with Fresnel specular rims and in-place drill-downs for **Wi-Fi**, **Bluetooth**, **Sound (Output & Input)**, **Display**, **Night Shift**, **Focus / DND**, **Capture**, and **Now Playing (MPRIS)**.
- **Floating Dock & Applications Launcher** — Raised-cosine hover magnification, launch bounce, running indicators, frosted context menus, and a Spotlight-style Applications grid with **MacTahoe** squircle icons.
- **Mission Control & App Exposé** — Real-time three-finger trackpad gestures that track your fingers smoothly (plus `Super + F3`, type-to-filter, drag windows across desktops/monitors, and a live Spaces bar).
- **Tahoe Finder (`apps/tahoe-finder`)** — Native Qt6/C++ Tahoe-style file manager wired up as your default folder handler and Open/Save file chooser (`Super + Shift + F`).
- **Liquid Glass Notifications & macOS 27 OSD** — Grouped translucent banners with inline actions + a custom GLSL-shader volume/brightness/media overlay that hangs cleanly under its menu bar icon.
- **AirPods Integration** — Live left/right bud & case battery, listening modes (ANC / Transparency / Off), Conversation Awareness, and a Control Center battery section.
- **Window Chrome & Sequoia/Tahoe Snapping** — `14px` superellipse corners, multi-pass frosted blur, left-aligned Red / Yellow / Green traffic-light titlebars, Chrome left-side buttons, and `Ctrl + Alt + Arrows` window snapping.

---

## Quick Install

### Requirements

- **Omarchy `4.6.0` or newer**
- `git`, `python3`, `rsync` (optional; falls back to `cp`)
- `cmake` and a C++ compiler for **Tahoe Finder** and finger-tracking **Mission Control** swipes (both gracefully skip or fall back if absent)

### Install

```bash
git clone https://github.com/NomanBinBasheer/omarchy-macos.git
cd omarchy-macos
./install.sh
```

What `./install.sh` does safely:
1. Saves timestamped backups of `~/.config/omarchy/shell.json`, `shell.toml`, and `~/.config/hypr/{hyprland,looknfeel,bindings}.lua` in `~/.config/omarchy/backups/`.
2. Installs plugins to `~/.config/omarchy/plugins/`, helper scripts to `~/.config/omarchy/bin/`, and vector icons to `~/.config/omarchy/assets/macos-sf/`.
3. Validates every installed plugin with `omarchy plugin validate`.
4. Installs the [MacTahoe icon theme](https://github.com/vinceliuice/MacTahoe-icon-theme) into `~/.local/share/icons/MacTahoe` (`--skip-icons` to skip).
5. Merges the macOS layout into `shell.json` while **preserving your existing custom widgets and tray items**.
6. Sets the bar height to `28px` in `shell.toml` and appends marked `-- BEGIN omarchy-macos` blocks to Hyprland configs.
7. Builds Tahoe Finder, configures Google Chrome's left-aligned window buttons, starts the AirPods user service, enables Mission Control swipes, and restarts `omarchy-shell`.

### Install Options

| Flag | Effect |
| --- | --- |
| `--light` | Lighter Liquid Glass for integrated GPUs (blur size `7` instead of `11`, shadows off) |
| `--wifi-panel` | Use the full `abdullah.network` Wi-Fi panel + `wifi-watchdog` auto-rejoin service |
| `--with-lock` | Enable the optional macOS-style lock screen with fingerprint feedback and optional auto-unlock |
| `--with-prayer-times` | Install the bundled offline-capable Prayer Times bar widget (`abdullah.prayer-times`) |
| `--no-finder` | Skip building Tahoe Finder and keep Omarchy's default file manager |
| `--no-mission-control` | Keep default three-finger trackpad gestures |
| `--no-airpods` | Skip the AirPods menu bar item and background daemon |
| `--no-sound` | Skip the standalone Sound menu bar item (Control Center still includes Sound controls) |
| `--no-agents` | Keep stock `omarchy.agents` instead of the Liquid Glass Agents panel |
| `--no-chrome` | Leave Google Chrome's window buttons on the right |
| `--no-inline-lights` | Skip inline traffic-light window controls for T3 Code |
| `--skip-icons` | Skip installing the MacTahoe icon theme |
| `--plugins-only` | Update plugins and icons only (leave `shell.json`, `shell.toml`, and Hyprland configs untouched) |
| `--update-bundled` | Overwrite existing copies of bundled third-party plugins (`abdullah.*`) |
| `--no-restart` | Do not reload Hyprland or restart `omarchy-shell` after installing |

### Updating

```bash
cd omarchy-macos
git pull
./install.sh
```

A plain re-run keeps your existing choices (such as `--wifi-panel`, `--with-lock`, or `--with-prayer-times`).

### Uninstalling (Revert to Stock Omarchy)

```bash
./uninstall.sh
```

Restores your pre-install backup of `shell.json`, `shell.toml`, and Hyprland configs, removes installed plugins, helpers, desktop entries, and services, and restarts `omarchy-shell`.

---

## What's Included

### Top Menu Bar (`28px` Liquid Glass)

- **System Menu + About Modal** (`nomanbinbasheer.macos-apple-menu`) — Liquid Glass menu with native-style *About* dialog, *System Settings*, *Appearance & Themes*, *Force Quit Active App*, *Sleep*, *Restart*, *Shut Down*, and *Lock Screen*. Right-click opens Omarchy's root menu.
- **Command Menu** (`nomanbinbasheer.menu`) — Floating Liquid Glass replacement for stock `omarchy.menu`.
- **Active App + File / Window Menus** (`nomanbinbasheer.macos-active-app`) — Bold focused app name with working **File** and **Window** menus and hover-switching.
- **Spaces** (`nomanbinbasheer.macos-workspaces`) — Frosted glass pill for the active workspace and minimal dots for empty spaces (scroll to switch; click active pill to cycle layout).
- **AI Agents Panel** (`nomanbinbasheer.agents`) — Menu bar icon and floating Liquid Glass usage/limits panel.
- **Battery Capsule** (`nomanbinbasheer.macos-battery`) — Horizontal macOS battery capsule with authentic dark/light monochrome ink, Low Power Mode yellow, low-battery red, optional `%` (right-click), and power mode switcher.
- **AirPods** (`nomanbinbasheer.macos-airpods`, `bin/macos-airpodsd`) — Individual bud & case battery, listening modes, and Conversation Awareness.
- **Sound** (`nomanbinbasheer.macos-sound`, `bin/macos-audio-switch`) — Menu bar speaker icon with Liquid Glass volume slider, smart output/input switcher (filters unplugged ALSA/HDMI ports, splits Intel SOF speaker/headphone profiles cleanly).
- **Wi-Fi** (`nomanbinbasheer.macos-wifi`) — Compact 3-bar Wi-Fi indicator with live scanner, signal indicators, 1-click reconnect, and inline password prompt.
- **Full Wi-Fi Panel** (`abdullah.network`, opt-in via `--wifi-panel`) — Instant cached list + live scan on open/hover, ~0.4 s saved joins, honest error states, right-click password updates, hidden SSIDs, and `wifi-watchdog` drop recovery.
- **Spotlight** (`nomanbinbasheer.macos-spotlight`) — Vector magnifying glass toggling the Omarchy launcher.
- **Control Center** (`nomanbinbasheer.macos-control-center`) — Floating Liquid Glass tiles & circular controls with in-place drill-downs for Wi-Fi, Bluetooth, Sound, and Display, plus Night Shift, Focus / DND, Capture, AirPods battery, and MPRIS Now Playing.
- **Clock & Calendar** (`nomanbinbasheer.macos-clock`) — Far-right `Mon Dec 7  10:51 PM` with a Liquid Glass calendar popup (right-click toggles 12h/24h).

### Dock, Launcher & Utility Panels

- **Dock & Applications Launcher** (`nomanbinbasheer.dock`) — Magnifying floating glass dock + frosted Spotlight-style Applications launcher with Grid/List toggle and category pills.
- **Weather** (`nomanbinbasheer.macos-weather`) — Atmospheric Liquid Glass hero card, city search, stat pills, and 3-day temperature range forecast.
- **World Clock** (`nomanbinbasheer.macos-world-clock`) — Day/night Liquid Glass city cards, interactive 3D spinning globe, and draggable daylight time-scrubber.
- **Activity Monitor — CPU & Memory** (`abdullah.system-usage`) — Liquid Glass `CPU | RAM` switcher, top process pills, and 4-column per-core meter grid.
- **Superwhisper** (`nomanbinbasheer.macos-superwhisper`) — Automatically upgrades `superwhisper.panel` (if installed) with Tahoe-styled dictation controls and click-to-copy history.
- **Prayer Times** (`abdullah.prayer-times`, opt-in via `--with-prayer-times`) — Offline-cached Liquid Glass timetable with in-panel city search and coordinate lookup.

### Windows, Overlays & Gestures

- **Window Chrome & Motion** (`hypr/macos-blur.lua`, `hypr/macos-looknfeel.lua`) — `14px` superellipse rounding, soft elevation shadows, multi-pass Liquid Glass frosted blur, spring curves, and left-aligned traffic-light titlebars (`hyprbars`) with double-click zoom.
- **Window Snapping** (`bin/macos-window-snap`, `hypr/macos-bindings.lua`) — `Ctrl + Alt + Left/Right` (50/60/40% cycle), `Ctrl + Alt + Up/Return` (Fill/Zoom), `Ctrl + Alt + Down/C` (Center), `Ctrl + Alt + P` (Tile two windows side-by-side).
- **Notifications** (`nomanbinbasheer.notifications`) — Translucent frosted banners with Fresnel catchlight rims, grouped stacks, inline actions, Do Not Disturb, and history.
- **Volume & Brightness Overlay** (`nomanbinbasheer.macos-osd`) — Custom GLSL-shader Liquid Glass capsule hanging under its menu bar icon with a 16-segment bar for volume, brightness, keyboard backlight, mic, and media.
- **Inline Traffic Lights** (`nomanbinbasheer.macos-inline-lights`) — Inline Red / Yellow / Green controls in T3 Code's top-left header.
- **Mission Control & App Exposé** (`nomanbinbasheer.macos-mission-control`) — Finger-tracking three-finger swipes + keyboard navigation:

| Gesture / Key | Action |
| --- | --- |
| Three fingers up, or `Super + F3` | Open Mission Control |
| Three fingers down, or `Super + Ctrl + F3` | App Exposé (active app's windows, including minimized) |
| Three fingers sideways (while open) | Switch desktops |
| Type while open | Filter windows by title; arrows + `Return` focus |
| Drag a window onto a desktop / monitor | Move window there |
| `+` / `✕` in the Spaces bar | Add or close a desktop |
| Three fingers down, `Esc`, or click wallpaper | Dismiss |

To disable the trackpad swipes without uninstalling:
`~/.config/omarchy/plugins/nomanbinbasheer.macos-mission-control/setup.sh off`

### Optional Hardware & System Features

#### AirPods Auto-Connect on Case Open
BlueZ requires `--experimental` for instant lid-open events. Because that is a system-wide daemon flag, `./install.sh` leaves it up to you:

```bash
sudo install -Dm644 extras/airpods/bluetooth-experimental.conf /etc/systemd/system/bluetooth.service.d/macos-airpods.conf
sudo systemctl daemon-reload && sudo systemctl restart bluetooth
```

#### Lock Screen (`--with-lock`)
Replaces stock `omarchy.lock` with a Tahoe-styled lock screen featuring fingerprint feedback, user avatar, Wi-Fi/power status, and optional auto-unlock without pressing `Return` when a configured character count is reached:

```bash
echo '{"autoSubmitLength": 12}' > ~/.config/omarchy/lock-auto-submit.json && chmod 600 ~/.config/omarchy/lock-auto-submit.json
```

Off by default because that file discloses your password length. Falls back to requiring `Return` after two consecutive wrong attempts.

---

## Maintainer Workflow

After editing plugins or assets live under `~/.config/omarchy/`:

```bash
./sync.sh
git diff
git add -A && git commit -m "Describe your change" && git push
```

`./sync.sh` pulls live plugin, helper, and SVG edits back into the repository, verifies there are no hardcoded `/home/<user>/` paths, and runs `omarchy plugin validate` across every plugin.

---

## Credits & Legal

- Mission Control's Hyprland gesture engine builds on [omarchy-liftoff](https://github.com/itskaitou/omarchy-liftoff) by itskaitou (MIT).
- App icons use [MacTahoe-icon-theme](https://github.com/vinceliuice/MacTahoe-icon-theme) by vinceliuice (GPL-3.0, installed separately).
- Bundled network, system-usage, and prayer-times plugins by [Abdullah Farooqi](https://github.com/abd-farooqi).
- Licensed under the [MIT License](LICENSE). Independent open-source project; not affiliated with Apple Inc.
