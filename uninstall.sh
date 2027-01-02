#!/usr/bin/env bash
set -euo pipefail

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
OMARCHY_CFG="$XDG_CONFIG_HOME/omarchy"
HYPR_CFG="$XDG_CONFIG_HOME/hypr"
PLUGINS_DST="$OMARCHY_CFG/plugins"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }

# Give the three-finger swipes back before their plugin goes.
MC_SETUP="$PLUGINS_DST/nomanbinbasheer.macos-mission-control/setup.sh"
[[ -x "$MC_SETUP" ]] && { "$MC_SETUP" off || true; }

ORIG_BACKUP="$(ls -1d "$OMARCHY_CFG"/backups/pre-omarchy-macos-* 2>/dev/null | head -n 1 || true)"

if [[ -n "$ORIG_BACKUP" && -d "$ORIG_BACKUP" ]]; then
  log "Restoring original pre-macOS configs from $ORIG_BACKUP"
  [[ -f "$ORIG_BACKUP/shell.json" ]]    && cp -a "$ORIG_BACKUP/shell.json" "$OMARCHY_CFG/shell.json"
  [[ -f "$ORIG_BACKUP/shell.toml" ]]    && cp -a "$ORIG_BACKUP/shell.toml" "$OMARCHY_CFG/shell.toml"
  [[ -f "$ORIG_BACKUP/hyprland.lua" ]]  && cp -a "$ORIG_BACKUP/hyprland.lua" "$HYPR_CFG/hyprland.lua"
  [[ -f "$ORIG_BACKUP/looknfeel.lua" ]] && cp -a "$ORIG_BACKUP/looknfeel.lua" "$HYPR_CFG/looknfeel.lua"
  [[ -f "$ORIG_BACKUP/bindings.lua" ]]  && cp -a "$ORIG_BACKUP/bindings.lua" "$HYPR_CFG/bindings.lua"
  ok "Restored shell.json, shell.toml, and Hyprland configs"
else
  warn "No backup directory found in $OMARCHY_CFG/backups/pre-omarchy-macos-*"
  for hf in "$HYPR_CFG/hyprland.lua" "$HYPR_CFG/looknfeel.lua" "$HYPR_CFG/bindings.lua"; do
    if [[ -f "$hf" ]]; then
      python3 - "$hf" <<'PYEOF'
import re, sys
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    c = f.read()
c = re.sub(r"\n?-- BEGIN omarchy-macos.*?-- END omarchy-macos\n?", "\n", c, flags=re.DOTALL)
with open(p, "w", encoding="utf-8") as f:
    f.write(c)
PYEOF
    fi
  done
  ok "Cleaned Hyprland configs"
  if command -v omarchy >/dev/null 2>&1; then
    omarchy plugin disable nomanbinbasheer.dock >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.dock >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.menu >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.menu >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.notifications >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.notifications >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.macos-osd >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.osd >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.lock >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.lock >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.macos-mission-control >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.macos-inline-lights >/dev/null 2>&1 || true
  fi
fi

log "Removing installed macOS plugins and SF Symbol assets"
for p in \
  nomanbinbasheer.agents \
  nomanbinbasheer.dock \
  nomanbinbasheer.lock \
  nomanbinbasheer.macos-active-app \
  nomanbinbasheer.macos-airpods \
  nomanbinbasheer.macos-apple-menu \
  nomanbinbasheer.macos-battery \
  nomanbinbasheer.macos-clock \
  nomanbinbasheer.macos-control-center \
  nomanbinbasheer.macos-inline-lights \
  nomanbinbasheer.macos-mission-control \
  nomanbinbasheer.macos-osd \
  nomanbinbasheer.macos-sound \
  nomanbinbasheer.macos-spotlight \
  nomanbinbasheer.macos-superwhisper \
  nomanbinbasheer.macos-weather \
  nomanbinbasheer.macos-wifi \
  nomanbinbasheer.macos-workspaces \
  nomanbinbasheer.macos-world-clock \
  nomanbinbasheer.menu \
  nomanbinbasheer.notifications \
  abdullah.network
do
  rm -rf "$PLUGINS_DST/$p"
done
rm -rf "$OMARCHY_CFG/assets/macos-sf"
rm -f "$OMARCHY_CFG/bin/macos-window-snap" "$OMARCHY_CFG/bin/macos-inline-lights-state" "$OMARCHY_CFG/bin/macos-audio-switch"
if command -v systemctl >/dev/null 2>&1 && [[ -f "$XDG_CONFIG_HOME/systemd/user/wifi-watchdog.service" ]]; then
  systemctl --user disable --now wifi-watchdog.service >/dev/null 2>&1 || true
  rm -f "$XDG_CONFIG_HOME/systemd/user/wifi-watchdog.service"
  systemctl --user daemon-reload >/dev/null 2>&1 || true
fi
rm -f "$OMARCHY_CFG/bin/wifi-connect" "$OMARCHY_CFG/bin/wifi-recover" "$OMARCHY_CFG/bin/wifi-watchdog"

XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
log "Removing Finder, Chrome's left-side buttons and the AirPods service"
systemctl --user disable --now macos-airpods.service >/dev/null 2>&1 || true
rm -f "$XDG_CONFIG_HOME/systemd/user/macos-airpods.service" "$OMARCHY_CFG/bin/macos-airpods" "$OMARCHY_CFG/bin/macos-airpodsd" "$HOME/.local/bin/macos-airpods"
systemctl --user daemon-reload >/dev/null 2>&1 || true
# Only files that are ours: each of these names can also be someone else's.
for f in tahoe-finder tahoe-finder-chooser folio folio-chooser; do
  f="$XDG_DATA_HOME/applications/$f.desktop"
  if grep -q "^Exec=tahoe-finder" "$f" 2>/dev/null; then rm -f "$f"; fi
done
for f in org.freedesktop.FileManager1 org.freedesktop.impl.portal.desktop.folio; do
  f="$XDG_DATA_HOME/dbus-1/services/$f.service"
  if grep -q tahoe-finder "$f" 2>/dev/null; then rm -f "$f"; fi
done
rm -f "$HOME/.local/bin/tahoe-finder"
if grep -q chrome-dconf "$HOME/.local/bin/google-chrome-stable" 2>/dev/null; then
  rm -f "$HOME/.local/bin/google-chrome-stable"
  if [[ -L "$HOME/.local/bin/google-chrome" ]]; then rm -f "$HOME/.local/bin/google-chrome"; fi
fi
if grep -q "$HOME/.local/bin/google-chrome-stable" "$XDG_DATA_HOME/applications/google-chrome.desktop" 2>/dev/null; then rm -f "$XDG_DATA_HOME/applications/google-chrome.desktop"; fi
rm -rf "$OMARCHY_CFG/chrome-dconf"
ok "Removed plugins, helper scripts, and assets (MacTahoe icon theme left untouched in ~/.local/share/icons/)"

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi
if command -v omarchy >/dev/null 2>&1; then
  log "Restarting omarchy-shell"
  omarchy restart shell
fi

ok "Reverted to stock Omarchy"
