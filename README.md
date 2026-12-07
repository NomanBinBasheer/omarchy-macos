# omarchy-macos

A **macOS 26 Tahoe (Liquid Glass)** desktop transformation for **Omarchy 4.6+** (Quickshell + Hyprland), built entirely with isolated user plugins under `~/.config/omarchy/` — never touching `/usr/share/omarchy/`.

> Actively developed — pull and re-run `./install.sh` anytime to get the latest updates.

## What's Included

### Top Menu Bar (`28px` Liquid Glass)
- **Apple System Menu** (`nomanbinbasheer.macos-apple-menu`) — Liquid Glass dropdown with *About*, *System Settings*, *Appearance & Themes*, *Force Quit Active App*, *Sleep*, *Restart*, *Shut Down*, and *Lock Screen*. Right-click opens Omarchy's root menu.
- **Active App + File / Window Menus** (`nomanbinbasheer.macos-active-app`) — Bold active application title with working **File** and **Window** menus and macOS hover-switching.
- **macOS Spaces** (`nomanbinbasheer.macos-workspaces`) — Frosted glass pill for the active workspace and minimal dots for empty spaces (scroll to switch, click active pill to cycle layout).
- **AI Agents Liquid Glass Panel** (`nomanbinbasheer.agents`) — Apple Intelligence SF Symbols `sparkles` menu bar icon and floating Liquid Glass usage/limits panel.
- **macOS Wi-Fi** (`nomanbinbasheer.macos-wifi`) — Exact 3-bar SF Symbols Wi-Fi icon with a frosted Liquid Glass live network scanner, signal indicators, 1-click reconnect, and inline password prompt.
- **macOS Battery Capsule** (`nomanbinbasheer.macos-battery`) — Horizontal battery capsule with live fill, charging indicator, optional `%` (right-click to toggle), and Liquid Glass power mode switcher.
- **Spotlight Search** (`nomanbinbasheer.macos-spotlight`) — Vector magnifying glass toggling the Omarchy launcher.
- **macOS 26 Tahoe Control Center** (`nomanbinbasheer.macos-control-center`) — Independent floating Liquid Glass capsules & circles with Fresnel specular rims, exact Apple SF Symbols (`switch.2`, `wifi`, `bluetooth`, `sun.min/max`, `speaker.wave.3`, `airplayaudio`, `backward/play/forward.fill`), and in-place drill-down pickers for **Wi-Fi**, **Bluetooth**, **Sound (Output/Input)**, and **Display**, plus **Night Shift**, **Focus / DND**, **Capture**, and **Now Playing (MPRIS)**.
- **macOS Far-Right Clock** (`nomanbinbasheer.macos-clock`) — `Mon Dec 7  10:51 PM` with a Liquid Glass calendar popup (right-click toggles 12h/24h).

### Dock & Applications Launcher (`nomanbinbasheer.dock`)
- **Floating Liquid Glass Dock** — Raised-cosine hover magnification with neighbor spread, macOS launch bounce, floating glass tooltips, running dots, and frosted context menus.
- **macOS 26 Tahoe Applications Launcher** — Frosted glass window, real Spotlight `TextInput` search bar with I-beam cursor & blinking selection caret, category filter pills, Grid/List toggle, and full-color **MacTahoe** squircle app icons.

### Visual Polish & Assets
- **Apple SF Symbols SVG Library** (`assets/macos-sf/`) — 101 crisp vector SVGs shared across the top bar, Control Center, Wi-Fi picker, and Agents panel.
- **Hyprland Liquid Glass Blur** (`hypr/macos-blur.lua`) — Multi-pass frosted blur and layer rules for `omarchy-bar`, `omarchy-dock-apps`, and `omarchy-macos-popup`.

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
