#!/usr/bin/env bash
set -euo pipefail

# Syncs live edits from your local ~/.config/omarchy and ~/.config/hypr
# back into this repository so you can review, commit, and push updates easily.

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
OMARCHY_CFG="$XDG_CONFIG_HOME/omarchy"
HYPR_CFG="$XDG_CONFIG_HOME/hypr"

log()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !\033[0m %s\n' "$*"; }

PLUGINS=(
  abdullah.prayer-times
  abdullah.system-usage
  nomanbinbasheer.agents
  nomanbinbasheer.dock
  nomanbinbasheer.lock
  nomanbinbasheer.macos-active-app
  nomanbinbasheer.macos-airpods
  nomanbinbasheer.macos-apple-menu
  nomanbinbasheer.macos-battery
  nomanbinbasheer.macos-clock
  nomanbinbasheer.macos-control-center
  nomanbinbasheer.macos-inline-lights
  nomanbinbasheer.macos-mission-control
  nomanbinbasheer.macos-osd
  nomanbinbasheer.macos-sound
  nomanbinbasheer.macos-spotlight
  nomanbinbasheer.macos-superwhisper
  nomanbinbasheer.macos-weather
  nomanbinbasheer.macos-wifi
  nomanbinbasheer.macos-workspaces
  nomanbinbasheer.macos-world-clock
  nomanbinbasheer.menu
  nomanbinbasheer.notifications
)

log "Syncing plugins from $OMARCHY_CFG/plugins/"
for p in "${PLUGINS[@]}"; do
  if [[ -d "$OMARCHY_CFG/plugins/$p" ]]; then
    rsync -a --delete \
      --exclude='__pycache__' \
      --exclude='*.pyc' \
      --exclude='*.bak' \
      --exclude='*.bak.*' \
      "$OMARCHY_CFG/plugins/$p/" "$REPO_DIR/plugins/$p/"
  else
    warn "Missing local plugin: $OMARCHY_CFG/plugins/$p"
  fi
done
ok "Plugins synced"

log "Syncing helper scripts from $OMARCHY_CFG/bin/"
mkdir -p "$REPO_DIR/bin"
for script in macos-window-snap macos-inline-lights-state macos-audio-switch macos-airpods macos-airpodsd; do
  if [[ -f "$OMARCHY_CFG/bin/$script" ]]; then
    cp -a "$OMARCHY_CFG/bin/$script" "$REPO_DIR/bin/$script"
    chmod +x "$REPO_DIR/bin/$script"
    ok "Synced bin/$script"
  fi
done

if [[ -f "$XDG_CONFIG_HOME/systemd/user/macos-airpods.service" ]]; then
  cp "$XDG_CONFIG_HOME/systemd/user/macos-airpods.service" "$REPO_DIR/systemd/"
  ok "Synced systemd/macos-airpods.service"
fi

# The Finder has a repository of its own while it is being worked on.
FINDER_SRC="${TAHOE_FINDER_SRC:-$HOME/Projects/tahoe-finder}"
if [[ -d "$FINDER_SRC/src" ]]; then
  log "Syncing Finder from $FINDER_SRC/"
  for part in src tests bin; do rsync -a --delete "$FINDER_SRC/$part/" "$REPO_DIR/apps/tahoe-finder/$part/"; done
  cp "$FINDER_SRC/CMakeLists.txt" "$FINDER_SRC/README.md" "$REPO_DIR/apps/tahoe-finder/"
  ok "Finder synced"
fi

log "Syncing SF Symbols SVGs from $OMARCHY_CFG/assets/macos-sf/"
if [[ -d "$OMARCHY_CFG/assets/macos-sf" ]]; then
  rsync -a --delete "$OMARCHY_CFG/assets/macos-sf/" "$REPO_DIR/assets/macos-sf/"
  ok "Assets synced ($(ls -1 "$REPO_DIR/assets/macos-sf" | wc -l) files)"
fi

if [[ -f "$HYPR_CFG/hyprland.lua" ]]; then
  log "Checking Hyprland blur block in $HYPR_CFG/hyprland.lua"
  python3 - "$HYPR_CFG/hyprland.lua" "$REPO_DIR/hypr/macos-blur.lua" <<'PYEOF'
import re, sys
hypr_path, out_path = sys.argv[1], sys.argv[2]
with open(hypr_path, "r", encoding="utf-8") as f:
    c = f.read()
m = re.search(r"-- BEGIN omarchy-macos.*?-- END omarchy-macos", c, flags=re.DOTALL)
if m:
    with open(out_path, "w", encoding="utf-8") as f:
        f.write(m.group(0).strip() + "\n")
    print("  ✓ Synced marked Hyprland blur block")
else:
    print("  ! No marked omarchy-macos block in hyprland.lua; keeping existing hypr/macos-blur.lua")
PYEOF
fi

log "Running portability audit (checking for hardcoded /home/ paths)"
if grep -rnE "/home/[a-zA-Z0-9._-]+/" "$REPO_DIR/plugins" "$REPO_DIR/assets" "$REPO_DIR/hypr" "$REPO_DIR/bin" "$REPO_DIR/apps" "$REPO_DIR/extras" "$REPO_DIR/systemd" 2>/dev/null; then
  warn "Found hardcoded /home/ paths above! Replace them with Quickshell.env(\"HOME\") before pushing."
  exit 1
else
  ok "No hardcoded /home/ paths found"
fi

if command -v omarchy >/dev/null 2>&1; then
  log "Validating all plugins"
  for p in "${PLUGINS[@]}"; do
    omarchy plugin validate "$REPO_DIR/plugins/$p" >/dev/null
  done
  ok "All plugins valid"
fi

echo
log "Git status"
git -C "$REPO_DIR" status -sb
