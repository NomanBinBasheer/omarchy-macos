#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"

OMARCHY_CFG="$XDG_CONFIG_HOME/omarchy"
HYPR_CFG="$XDG_CONFIG_HOME/hypr"
PLUGINS_DST="$OMARCHY_CFG/plugins"
ASSETS_DST="$OMARCHY_CFG/assets/macos-sf"
ICONS_DST="$XDG_DATA_HOME/icons"

SKIP_ICONS=0
USE_AGENTS=1
PLUGINS_ONLY=0
NO_RESTART=0
USE_FINDER=1
USE_CHROME=1
USE_AIRPODS=1
USE_SOUND=1
USE_INLINE_LIGHTS=1
USE_MISSION=1
USE_LOCK=0
USE_PRAYER=0
UPDATE_BUNDLED=0
LIGHT=0
WIFI_PANEL=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Installs the macOS 26 Tahoe Liquid Glass setup for Omarchy 4.6+.
Automatically backs up your existing Omarchy & Hyprland configs first.

Options:
  --skip-icons     Skip installing the MacTahoe icon theme (~/.local/share/icons/MacTahoe)
  --no-agents      Keep stock omarchy.agents instead of the macOS Liquid Glass Agents panel
  --plugins-only   Only update plugins and SF Symbol SVGs (leave shell.json/shell.toml/hyprland.lua untouched)
  --no-mission-control  Leave the three-finger swipes up and down as they are
  --no-finder      Do not build the macOS Finder or make it the file manager
  --no-chrome      Leave Google Chrome's window buttons on the right
  --no-airpods     Skip the AirPods menu and its background service
  --no-sound       Skip the macOS Sound menu bar widget (Control Center keeps sound controls)
  --no-inline-lights Skip inline traffic lights inside T3 Code's window header
  --with-lock      Use the lock screen that can unlock without pressing Enter (off by default)
  --with-prayer-times Install the bundled Prayer Times widget (off by default unless already installed)
  --no-restart     Do not reload Hyprland or restart omarchy-shell after installing
  --light          Lighter Liquid Glass for integrated GPUs: blur size 7 (not 11),
                   no window shadows
  --update-bundled Also overwrite bundled third-party plugins (e.g. abdullah.*) you
                   already have installed (by default your copies are kept)
  --wifi-panel     Use the abdullah.network Wi-Fi panel instead of nomanbinbasheer.macos-wifi,
                   and enable the wifi-watchdog user service (drop alerts + auto-rejoin)
  -h, --help       Show this help message
EOF
}

for arg in "$@"; do
  case "$arg" in
    --skip-icons)   SKIP_ICONS=1 ;;
    --no-agents)    USE_AGENTS=0 ;;
    --plugins-only) PLUGINS_ONLY=1 ;;
    --no-restart)   NO_RESTART=1 ;;
    --no-finder)    USE_FINDER=0 ;;
    --no-chrome)    USE_CHROME=0 ;;
    --no-airpods)   USE_AIRPODS=0 ;;
    --no-sound)     USE_SOUND=0 ;;
    --no-inline-lights) USE_INLINE_LIGHTS=0 ;;
    --no-mission-control) USE_MISSION=0 ;;
    --with-lock)    USE_LOCK=1 ;;
    --with-prayer-times) USE_PRAYER=1 ;;
    --update-bundled) UPDATE_BUNDLED=1 ;;
    --light)        LIGHT=1 ;;
    --wifi-panel)   WIFI_PANEL=1 ;;
    -h|--help)      usage; exit 0 ;;
    *)
      echo "Unknown option: $arg" >&2
      usage >&2
      exit 1
      ;;
  esac
done

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }

# 1. Basic environment checks
if ! command -v omarchy >/dev/null 2>&1; then
  echo "Error: 'omarchy' command not found. This repo targets Omarchy 4.6+." >&2
  exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "Error: 'python3' is required to merge shell.json safely." >&2
  exit 1
fi

STAMP="$(date '+%Y%m%d-%H%M%S')"
BACKUP_DIR="$OMARCHY_CFG/backups/pre-omarchy-macos-$STAMP"

if [[ "$PLUGINS_ONLY" -eq 0 ]]; then
  log "Backing up existing configs to $BACKUP_DIR"
  mkdir -p "$BACKUP_DIR"
  [[ -f "$OMARCHY_CFG/shell.json" ]] && cp -a "$OMARCHY_CFG/shell.json" "$BACKUP_DIR/shell.json"
  [[ -f "$OMARCHY_CFG/shell.toml" ]] && cp -a "$OMARCHY_CFG/shell.toml" "$BACKUP_DIR/shell.toml"
  [[ -f "$HYPR_CFG/hyprland.lua" ]] && cp -a "$HYPR_CFG/hyprland.lua" "$BACKUP_DIR/hyprland.lua"
  [[ -f "$HYPR_CFG/looknfeel.lua" ]] && cp -a "$HYPR_CFG/looknfeel.lua" "$BACKUP_DIR/looknfeel.lua"
  [[ -f "$HYPR_CFG/bindings.lua" ]] && cp -a "$HYPR_CFG/bindings.lua" "$BACKUP_DIR/bindings.lua"
  ok "Backup saved"
fi

# 2. Install helper scripts (macOS window snapping / tiling)
if [[ -d "$REPO_DIR/bin" ]]; then
  log "Installing helper scripts -> $OMARCHY_CFG/bin"
  mkdir -p "$OMARCHY_CFG/bin"
  for script in "$REPO_DIR/bin"/*; do
    [[ -f "$script" ]] || continue
    cp -a "$script" "$OMARCHY_CFG/bin/$(basename "$script")"
    chmod +x "$OMARCHY_CFG/bin/$(basename "$script")"
  done
  ok "Installed helper scripts"
fi

# 2. Install SF Symbols SVG library
log "Installing Apple SF Symbols vector SVGs -> $ASSETS_DST"
mkdir -p "$ASSETS_DST"
if command -v rsync >/dev/null 2>&1; then
  rsync -a --delete "$REPO_DIR/assets/macos-sf/" "$ASSETS_DST/"
else
  rm -rf "$ASSETS_DST"
  mkdir -p "$ASSETS_DST"
  cp -a "$REPO_DIR/assets/macos-sf/." "$ASSETS_DST/"
fi
ok "Installed $(ls -1 "$ASSETS_DST" | wc -l) SF Symbol SVGs"

# 3. Install plugins
log "Installing Omarchy macOS plugins -> $PLUGINS_DST"
mkdir -p "$PLUGINS_DST"
INSTALLED_PLUGINS=()
for plugin_dir in "$REPO_DIR/plugins"/*; do
  [[ -d "$plugin_dir" ]] || continue
  name="$(basename "$plugin_dir")"
  if [[ "$USE_AGENTS" -eq 0 && "$name" == "nomanbinbasheer.agents" ]]; then
    warn "Skipping $name (--no-agents)"
    continue
  fi
  # Replacing the lock screen is a choice, so its plugin only comes when asked
  # for. Where it is already in use it is kept up to date.
  if [[ "$USE_LOCK" -eq 0 && "$name" == "nomanbinbasheer.lock" && ! -d "$PLUGINS_DST/$name" ]]; then continue; fi
  if [[ "$USE_PRAYER" -eq 0 && "$name" == "abdullah.prayer-times" && ! -d "$PLUGINS_DST/$name" ]]; then continue; fi
  if [[ "$USE_AIRPODS" -eq 0 && "$name" == "nomanbinbasheer.macos-airpods" ]]; then continue; fi
  if [[ "$USE_SOUND" -eq 0 && "$name" == "nomanbinbasheer.macos-sound" ]]; then continue; fi
  if [[ "$USE_INLINE_LIGHTS" -eq 0 && "$name" == "nomanbinbasheer.macos-inline-lights" ]]; then continue; fi
  if [[ "$USE_MISSION" -eq 0 && "$name" == "nomanbinbasheer.macos-mission-control" ]]; then continue; fi
  # Bundled plugins from other authors (abdullah.*) may already be installed in
  # a newer or customised form; rsync --delete would replace them and delete
  # their extra files. Keep the user's copy unless asked otherwise.
  if [[ "$name" != nomanbinbasheer.* && -d "$PLUGINS_DST/$name" && "$UPDATE_BUNDLED" -eq 0 ]]; then
    warn "Keeping your existing $name (use --update-bundled to replace it)"
    continue
  fi
  if command -v rsync >/dev/null 2>&1; then
    rsync -a --delete --exclude='__pycache__' --exclude='*.pyc' "$plugin_dir/" "$PLUGINS_DST/$name/"
  else
    rm -rf "$PLUGINS_DST/$name"
    cp -a "$plugin_dir" "$PLUGINS_DST/$name"
  fi
  INSTALLED_PLUGINS+=("$name")
done
ok "Installed ${#INSTALLED_PLUGINS[@]} plugins"

# 4. Validate plugins
log "Validating installed plugins"
for name in "${INSTALLED_PLUGINS[@]}"; do
  omarchy plugin validate "$PLUGINS_DST/$name" >/dev/null
done
ok "All ${#INSTALLED_PLUGINS[@]} plugins passed validation"

if [[ "$PLUGINS_ONLY" -eq 1 ]]; then
  if [[ "$NO_RESTART" -eq 0 ]]; then
    log "Restarting omarchy-shell"
    omarchy restart shell
  fi
  ok "Done (--plugins-only)"
  exit 0
fi

# 5. Install MacTahoe icon theme (full-color macOS squircle icons for Dock & Apps Launcher)
if [[ "$SKIP_ICONS" -eq 0 ]]; then
  if [[ -d "$ICONS_DST/MacTahoe" ]]; then
    ok "MacTahoe icon theme already installed at $ICONS_DST/MacTahoe"
  else
    log "Installing MacTahoe icon theme into $ICONS_DST"
    mkdir -p "$ICONS_DST"
    TMP_ICONS="$(mktemp -d)"
    trap 'rm -rf "$TMP_ICONS"' EXIT
    if git clone --depth 1 https://github.com/vinceliuice/MacTahoe-icon-theme.git "$TMP_ICONS/MacTahoe-icon-theme"; then
      (cd "$TMP_ICONS/MacTahoe-icon-theme" && ./install.sh -d "$ICONS_DST")
      ok "MacTahoe icon theme installed"
    else
      warn "Could not clone MacTahoe-icon-theme (check internet). You can re-run ./install.sh later."
    fi
  fi
else
  warn "Skipping MacTahoe icon theme (--skip-icons)"
fi

# 6. Merge shell.json (preserves existing tray items, custom widgets, and idle settings)
log "Updating $OMARCHY_CFG/shell.json"
python3 - "$OMARCHY_CFG/shell.json" "$USE_AGENTS" "$USE_AIRPODS" "$USE_SOUND" "$USE_INLINE_LIGHTS" "$USE_MISSION" "$USE_LOCK" "$WIFI_PANEL" <<'PYEOF'
import json
import os
import sys

shell_json_path = sys.argv[1]
use_agents, use_airpods, use_sound, use_inline_lights, use_mission, use_lock, want_wifi_panel = (a == "1" for a in sys.argv[2:9])

default_candidates = [
    shell_json_path,
    os.path.join(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy"), "config/omarchy/shell.json"),
]

data = None
for cand in default_candidates:
    if os.path.isfile(cand):
        with open(cand, "r", encoding="utf-8") as f:
            data = json.load(f)
        break

if data is None:
    data = {"version": 1}

bar = data.setdefault("bar", {})
bar["position"] = "top"
bar["background"] = "glassy"

layout = bar.setdefault("layout", {})
layout["left"] = [
    {"id": "nomanbinbasheer.macos-apple-menu"},
    {"id": "nomanbinbasheer.macos-active-app"},
    {"id": "nomanbinbasheer.macos-workspaces"},
]
# The centre is empty in the macOS layout, so Omarchy's status indicators (stay
# awake, recording, Do Not Disturb...) sit with the menu bar extras on the right.
layout["centerBegin"] = []
layout["center"] = []
layout["centerEnd"] = []

# Replace stock right-side status widgets with macOS equivalents while preserving any extra user widgets
replaced_right_ids = {
    "omarchy.indicators",
    "omarchy.tray",
    "omarchy.system-update",
    "omarchy.network",
    "omarchy.bluetooth",
    "omarchy.audio",
    "omarchy.monitor",
    "omarchy.battery",
    "omarchy.clock",
    "omarchy.control-center",
    "omarchy.agents",
    "nomanbinbasheer.agents",
    "nomanbinbasheer.macos-wifi",
    "abdullah.network",
    "nomanbinbasheer.macos-battery",
    "nomanbinbasheer.macos-airpods",
    "nomanbinbasheer.macos-sound",
    "nomanbinbasheer.macos-spotlight",
    "nomanbinbasheer.macos-control-center",
    "nomanbinbasheer.macos-clock",
}

existing_right = layout.get("right", [])
# The Wi-Fi widget: the abdullah.network panel when asked for, or when it is
# already on the bar (so a plain re-run keeps it); macos-wifi otherwise.
has_wifi_panel = any(isinstance(item, dict) and item.get("id") == "abdullah.network" for item in existing_right)
wifi_id = "abdullah.network" if (want_wifi_panel or has_wifi_panel) else "nomanbinbasheer.macos-wifi"
extra_right = [item for item in existing_right if isinstance(item, dict) and item.get("id") not in replaced_right_ids]

agents_id = "nomanbinbasheer.agents" if use_agents else "omarchy.agents"

layout["right"] = [
    {"id": "omarchy.indicators"},
    {"id": "omarchy.tray"},
    {"id": "omarchy.system-update"},
    *extra_right,
    {"id": agents_id},
    {"id": "nomanbinbasheer.macos-battery"},
    *([{"id": "nomanbinbasheer.macos-airpods"}] if use_airpods else []),
    *([{"id": "nomanbinbasheer.macos-sound"}] if use_sound else []),
    {"id": wifi_id},
    {"id": "nomanbinbasheer.macos-spotlight"},
    {"id": "nomanbinbasheer.macos-control-center"},
    {"id": "nomanbinbasheer.macos-clock"},
]

# Remove duplicated status icons from the collapsible tray drawer and upgrade matching widgets
# to their macOS 26 Tahoe Liquid Glass equivalents while preserving inline settings (e.g. cities)
dup_tray_ids = {"omarchy.network", "omarchy.bluetooth", "omarchy.audio", "omarchy.monitor"}
tray_upgrades = {
    "omarchy.weather": "nomanbinbasheer.macos-weather",
    "omarchy.elsewhen": "nomanbinbasheer.macos-world-clock",
    "superwhisper.panel": "nomanbinbasheer.macos-superwhisper",
}
existing_tray = layout.get("tray", [])
new_tray = []
for item in existing_tray:
    if not isinstance(item, dict):
        new_tray.append(item)
        continue
    item_id = item.get("id")
    if item_id in dup_tray_ids:
        continue
    if item_id in tray_upgrades:
        upgraded = dict(item)
        upgraded["id"] = tray_upgrades[item_id]
        new_tray.append(upgraded)
    else:
        new_tray.append(item)
layout["tray"] = new_tray

# Enable macOS Dock & disable stock omarchy.dock
dock = data.setdefault("dock", {})
dock["background"] = "glassy"
dock.setdefault("visibility", "hidden")

plugins = data.setdefault("plugins", [])
# A third-party plugin is only enabled when shell.json lists it. The menu must be
# listed too: omarchy.menu is disabled below, so without this Super+Space (and
# every menu binding, the Apple menu's Settings/Appearance/App Store items and
# Control Center shortcuts) opens nothing.
services = ["nomanbinbasheer.dock", "nomanbinbasheer.notifications", "nomanbinbasheer.menu", "nomanbinbasheer.macos-osd"]
if use_inline_lights:
    services.append("nomanbinbasheer.macos-inline-lights")
if use_mission:
    services.append("nomanbinbasheer.macos-mission-control")
if use_lock:
    services.append("nomanbinbasheer.lock")
for svc_id in services:
    if not any(isinstance(p, dict) and p.get("id") == svc_id for p in plugins):
        plugins.append({"id": svc_id})

disabled = data.setdefault("disabledPlugins", [])
for stock_id in ("omarchy.dock", "omarchy.menu", "omarchy.notifications", "omarchy.osd", *(("omarchy.lock",) if use_lock else ())):
    if stock_id not in disabled:
        disabled.append(stock_id)
for custom_id in ("nomanbinbasheer.dock", "nomanbinbasheer.menu", "nomanbinbasheer.notifications", "nomanbinbasheer.macos-osd"):
    if custom_id in disabled:
        disabled.remove(custom_id)

restores = data.setdefault("cloneSourceRestores", [])
for custom_id in ("nomanbinbasheer.dock", "nomanbinbasheer.menu", "nomanbinbasheer.notifications", "nomanbinbasheer.macos-osd", *(("nomanbinbasheer.lock",) if use_lock else ())):
    if custom_id not in restores:
        restores.append(custom_id)

os.makedirs(os.path.dirname(shell_json_path), exist_ok=True)
with open(shell_json_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2, sort_keys=True)
    f.write("\n")
PYEOF
ok "Updated shell.json (kept your existing tray and custom widgets)"

# 6b. Wi-Fi panel watchdog: notifies on drops and rejoins the best saved network
if [[ "$WIFI_PANEL" -eq 1 ]] && command -v systemctl >/dev/null 2>&1; then
  log "Enabling wifi-watchdog user service"
  mkdir -p "$XDG_CONFIG_HOME/systemd/user"
  cp -a "$REPO_DIR/systemd/wifi-watchdog.service" "$XDG_CONFIG_HOME/systemd/user/wifi-watchdog.service"
  systemctl --user daemon-reload
  if systemctl --user enable --now wifi-watchdog.service >/dev/null 2>&1; then
    ok "wifi-watchdog running (disable: systemctl --user disable --now wifi-watchdog)"
  else
    warn "Could not enable wifi-watchdog.service; the panel works without it"
  fi
fi

# 7. Update shell.toml (set macOS 28px bar height, preserving other settings)
log "Updating $OMARCHY_CFG/shell.toml"
python3 - "$OMARCHY_CFG/shell.toml" <<'PYEOF'
import os
import re
import sys

toml_path = sys.argv[1]
content = ""
if os.path.isfile(toml_path):
    with open(toml_path, "r", encoding="utf-8") as f:
        content = f.read()

if re.search(r"^\[bar\]\s*$", content, flags=re.MULTILINE):
    def replace_bar_section(match):
        section = match.group(0)
        if re.search(r"^\s*size-horizontal\s*=", section, flags=re.MULTILINE):
            return re.sub(r"^(\s*size-horizontal\s*=).*$", r"\1 28", section, flags=re.MULTILINE)
        return section.rstrip() + "\nsize-horizontal = 28\n"

    content = re.sub(r"^\[bar\][^\[]*", replace_bar_section, content, count=1, flags=re.MULTILINE)
else:
    if content and not content.endswith("\n"):
        content += "\n"
    if content:
        content += "\n"
    content += "[bar]\nsize-horizontal = 28\n"

os.makedirs(os.path.dirname(toml_path), exist_ok=True)
with open(toml_path, "w", encoding="utf-8") as f:
    f.write(content)
PYEOF
ok "Updated shell.toml (bar height = 28px)"

# 8. Update Hyprland Liquid Glass blur, traffic-light titlebars, looknfeel, and snapping bindings (idempotent)
log "Updating Hyprland configs in $HYPR_CFG/"
BLUR_SNIPPET="$REPO_DIR/hypr/macos-blur.lua"
if [[ "$LIGHT" -eq 1 ]]; then
  BLUR_SNIPPET="$(mktemp)"
  sed -e 's/size = 11,/size = 7,/' "$REPO_DIR/hypr/macos-blur.lua" \
    | python3 -c 'import re,sys; sys.stdout.write(re.sub(r"(shadow = \{\s*enabled = )true", r"\1false", sys.stdin.read()))' > "$BLUR_SNIPPET"
fi
python3 - "$HYPR_CFG/hyprland.lua" "$BLUR_SNIPPET" "$HYPR_CFG/looknfeel.lua" "$REPO_DIR/hypr/macos-looknfeel.lua" "$HYPR_CFG/bindings.lua" "$REPO_DIR/hypr/macos-bindings.lua" <<'PYEOF'
import os
import re
import sys

pairs = [
    (sys.argv[1], sys.argv[2]),
    (sys.argv[3], sys.argv[4]),
    (sys.argv[5], sys.argv[6]),
]

marker_re = re.compile(r"-- BEGIN omarchy-macos.*?-- END omarchy-macos", flags=re.DOTALL)
legacy_re = re.compile(
    r"-- macOS 26 Tahoe Liquid Glass frosted blur \(applied after Omarchy toggles\)\..*?namespace = \"\^omarchy-macos-popup\$\".*?\}\)\s*",
    flags=re.DOTALL,
)

for target_path, snippet_path in pairs:
    if not os.path.isfile(snippet_path):
        continue
    with open(snippet_path, "r", encoding="utf-8") as f:
        snippet = f.read().strip()

    content = ""
    if os.path.isfile(target_path):
        with open(target_path, "r", encoding="utf-8") as f:
            content = f.read()

    if marker_re.search(content):
        content = marker_re.sub(lambda _: snippet, content, count=1)
    elif target_path.endswith("hyprland.lua") and legacy_re.search(content):
        content = legacy_re.sub(lambda _: snippet + "\n", content, count=1)
    elif target_path.endswith("bindings.lua") and "macos-window-snap" in content:
        # Already has user's snapping bindings without markers — avoid duplicating
        continue
    elif target_path.endswith("looknfeel.lua") and "_macos_real_hyprbars_add_button" in content:
        # Already has traffic-light hook without markers — avoid duplicating
        continue
    else:
        if content and not content.endswith("\n"):
            content += "\n"
        if content:
            content += "\n"
        content += snippet + "\n"

    os.makedirs(os.path.dirname(target_path), exist_ok=True)
    with open(target_path, "w", encoding="utf-8") as f:
        f.write(content)
PYEOF
[[ "$LIGHT" -eq 1 ]] && rm -f "$BLUR_SNIPPET"
ok "Updated hyprland.lua, looknfeel.lua, and bindings.lua"

# 9. Finder, Chrome's buttons and AirPods. None of these stops the rest if it fails.
install_finder() {
  local src="$REPO_DIR/apps/tahoe-finder" build="${XDG_CACHE_HOME:-$HOME/.cache}/omarchy-macos/tahoe-finder" log_file
  log "Building the macOS Finder"
  mkdir -p "$build"
  log_file="$build/install.log"
  if ! { cmake -S "$src" -B "$build" -DCMAKE_BUILD_TYPE=Release && cmake --build "$build" --target tahoe-finder -j"$(nproc)"; } >"$log_file" 2>&1; then
    warn "Finder did not build; your file manager stays as it is. Details: $log_file"
    warn "It needs: sudo pacman -S --needed base-devel cmake qt6-base qt6-declarative qt6-svg qt6-multimedia poppler-qt6"
    return 0
  fi
  install -Dm755 "$build/tahoe-finder" "$HOME/.local/bin/tahoe-finder"
  mkdir -p "$XDG_DATA_HOME/applications" "$XDG_DATA_HOME/dbus-1/services"
  # folio is Omarchy's file manager: under its name ours opens wherever that did,
  # in Open and Save dialogs too.
  cp "$src"/share/*.desktop "$XDG_DATA_HOME/applications/"
  cp "$src"/share/dbus-1/*.service "$XDG_DATA_HOME/dbus-1/services/"
  busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig >/dev/null 2>&1 || true
  ok "Finder installed (Super + Shift + F)"
}

install_chrome_buttons() {
  [[ -x /usr/bin/google-chrome-stable ]] || return 0
  if ! command -v dconf >/dev/null 2>&1; then warn "dconf is missing; Chrome keeps its buttons on the right"; return 0; fi
  log "Moving Google Chrome's window buttons to the left"
  local dir="$OMARCHY_CFG/chrome-dconf" desktop=/usr/share/applications/google-chrome.desktop
  mkdir -p "$dir/db/chrome.d" "$HOME/.local/bin" "$XDG_DATA_HOME/applications"
  cp "$REPO_DIR/extras/chrome-buttons/00-macos-button-layout" "$dir/db/chrome.d/"
  dconf compile "$dir/db/chrome" "$dir/db/chrome.d"
  printf 'file-db:%s\nuser-db:user\n' "$dir/db/chrome" >"$dir/profile"
  if [[ ! -e "$HOME/.local/bin/google-chrome-stable" ]] || grep -q chrome-dconf "$HOME/.local/bin/google-chrome-stable"; then
    install -m755 "$REPO_DIR/extras/chrome-buttons/google-chrome-stable" "$HOME/.local/bin/google-chrome-stable"
    [[ -e "$HOME/.local/bin/google-chrome" ]] || ln -s google-chrome-stable "$HOME/.local/bin/google-chrome"
  fi
  if [[ -f $desktop && ! -e "$XDG_DATA_HOME/applications/google-chrome.desktop" ]]; then
    sed "s#^Exec=/usr/bin/google-chrome-stable#Exec=$HOME/.local/bin/google-chrome-stable#" "$desktop" >"$XDG_DATA_HOME/applications/google-chrome.desktop"
  fi
  ok "Chrome's buttons move the next time it starts"
}

install_airpods() {
  log "Installing the AirPods service"
  if ! /usr/bin/env python3 -c 'import dbus, gi, cryptography' >/dev/null 2>&1; then
    warn "AirPods need: sudo pacman -S --needed python-dbus python-gobject python-cryptography, then ./install.sh again"
    return 0
  fi
  mkdir -p "$HOME/.local/bin" "$XDG_CONFIG_HOME/systemd/user"
  ln -sfn "$OMARCHY_CFG/bin/macos-airpods" "$HOME/.local/bin/macos-airpods"
  cp "$REPO_DIR/systemd/macos-airpods.service" "$XDG_CONFIG_HOME/systemd/user/"
  systemctl --user daemon-reload
  systemctl --user enable macos-airpods.service >/dev/null 2>&1 || true
  [[ "$NO_RESTART" -eq 1 ]] || systemctl --user restart macos-airpods.service || true
  ok "AirPods service installed"
  if ! systemctl cat bluetooth.service 2>/dev/null | grep -q -- "--experimental"; then
    warn "To connect when the case is opened, BlueZ needs one more setting; see \"AirPods\" in README.md"
  fi
}

[[ "$USE_FINDER" -eq 1 ]] && install_finder
[[ "$USE_CHROME" -eq 1 ]] && install_chrome_buttons
[[ "$USE_AIRPODS" -eq 1 ]] && install_airpods

# 10. Reload Hyprland and Omarchy shell
if [[ "$NO_RESTART" -eq 0 ]]; then
  if command -v hyprctl >/dev/null 2>&1; then
    log "Reloading Hyprland config"
    hyprctl reload >/dev/null 2>&1 || warn "hyprctl reload skipped (not in an active Hyprland session)"
    errs="$(hyprctl configerrors 2>/dev/null || true)"
    if [[ -n "$errs" ]]; then
      warn "Hyprland reported config errors:\n$errs"
    else
      ok "Hyprland config clean (0 errors)"
    fi
  fi

  if [[ "$USE_MISSION" -eq 1 ]]; then
    log "Setting the trackpad swipes for Mission Control and App Exposé"
    "$PLUGINS_DST/nomanbinbasheer.macos-mission-control/setup.sh" on || warn "The swipes were not set; Super + F3 still opens Mission Control"
  fi

  log "Restarting omarchy-shell"
  omarchy restart shell
  ok "omarchy-shell restarted"
elif [[ "$USE_MISSION" -eq 1 ]]; then
  warn "Run $PLUGINS_DST/nomanbinbasheer.macos-mission-control/setup.sh on in your session to set the trackpad swipes"
fi

if [[ -e "${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/toggles/hypr/no-animations.lua" ]]; then
  warn "Omarchy animations are off, so the spring/fade motion won't play. Turn them on with: omarchy toggle animations on"
fi

echo
printf '\033[1;32mAll done!\033[0m Your Omarchy macOS 26 Tahoe Liquid Glass desktop is live.\n'
echo "Backup saved at: $BACKUP_DIR"
echo "To revert anytime, run: $REPO_DIR/uninstall.sh"
