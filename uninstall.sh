#!/usr/bin/env bash
set -euo pipefail

XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
OMARCHY_CFG="$XDG_CONFIG_HOME/omarchy"
HYPR_CFG="$XDG_CONFIG_HOME/hypr"
PLUGINS_DST="$OMARCHY_CFG/plugins"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }

ORIG_BACKUP="$(ls -1d "$OMARCHY_CFG"/backups/pre-omarchy-macos-* 2>/dev/null | head -n 1 || true)"

if [[ -n "$ORIG_BACKUP" && -d "$ORIG_BACKUP" ]]; then
  log "Restoring original pre-macOS configs from $ORIG_BACKUP"
  [[ -f "$ORIG_BACKUP/shell.json" ]]   && cp -a "$ORIG_BACKUP/shell.json" "$OMARCHY_CFG/shell.json"
  [[ -f "$ORIG_BACKUP/shell.toml" ]]   && cp -a "$ORIG_BACKUP/shell.toml" "$OMARCHY_CFG/shell.toml"
  [[ -f "$ORIG_BACKUP/hyprland.lua" ]] && cp -a "$ORIG_BACKUP/hyprland.lua" "$HYPR_CFG/hyprland.lua"
  ok "Restored shell.json, shell.toml, and hyprland.lua"
else
  warn "No backup directory found in $OMARCHY_CFG/backups/pre-omarchy-macos-*"
  if [[ -f "$HYPR_CFG/hyprland.lua" ]]; then
    log "Removing omarchy-macos blur block from $HYPR_CFG/hyprland.lua"
    python3 - "$HYPR_CFG/hyprland.lua" <<'PYEOF'
import re, sys
p = sys.argv[1]
with open(p, "r", encoding="utf-8") as f:
    c = f.read()
c = re.sub(r"\n?-- BEGIN omarchy-macos.*?-- END omarchy-macos\n?", "\n", c, flags=re.DOTALL)
with open(p, "w", encoding="utf-8") as f:
    f.write(c)
PYEOF
    ok "Cleaned hyprland.lua"
  fi
  if command -v omarchy >/dev/null 2>&1; then
    omarchy plugin disable nomanbinbasheer.dock >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.dock >/dev/null 2>&1 || true
    omarchy plugin disable nomanbinbasheer.menu >/dev/null 2>&1 || true
    omarchy plugin enable omarchy.menu >/dev/null 2>&1 || true
  fi
fi

log "Removing installed macOS plugins and SF Symbol assets"
for p in \
  nomanbinbasheer.agents \
  nomanbinbasheer.dock \
  nomanbinbasheer.macos-active-app \
  nomanbinbasheer.macos-apple-menu \
  nomanbinbasheer.macos-battery \
  nomanbinbasheer.macos-clock \
  nomanbinbasheer.macos-control-center \
  nomanbinbasheer.macos-spotlight \
  nomanbinbasheer.macos-superwhisper \
  nomanbinbasheer.macos-weather \
  nomanbinbasheer.macos-wifi \
  nomanbinbasheer.macos-workspaces \
  nomanbinbasheer.macos-world-clock \
  nomanbinbasheer.menu
do
  rm -rf "$PLUGINS_DST/$p"
done
rm -rf "$OMARCHY_CFG/assets/macos-sf"
ok "Removed plugins and assets (MacTahoe icon theme left untouched in ~/.local/share/icons/)"

if command -v hyprctl >/dev/null 2>&1; then
  hyprctl reload >/dev/null 2>&1 || true
fi
if command -v omarchy >/dev/null 2>&1; then
  log "Restarting omarchy-shell"
  omarchy restart shell
fi

ok "Reverted to stock Omarchy"
