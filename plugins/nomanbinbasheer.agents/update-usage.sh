#!/bin/bash
# Wrapper around omarchy-agent-usage-update that uses our enhanced agy_collector.py
# for Antigravity (multi-account, auto-refresh, full Gemini + Claude/GPT limits, T3 Code stats).

set -uo pipefail

PLUGIN_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

flags=()
only=()
agy_excluded=0
stock_args=()

while (( $# > 0 )); do
  case "$1" in
  --force | --limits-only)
    flags+=("$1")
    stock_args+=("$1")
    ;;
  --except)
    if [[ ${2:-} == "agy" ]]; then
      agy_excluded=1
    fi
    stock_args+=("$1" "${2:-}")
    shift
    ;;
  *)
    only+=("$1")
    if [[ $1 != "agy" ]]; then
      stock_args+=("$1")
    fi
    ;;
  esac
  shift
done

run_agy=1
if (( agy_excluded )); then
  run_agy=0
elif (( ${#only[@]} > 0 )); then
  run_agy=0
  for agent in "${only[@]}"; do
    if [[ $agent == "agy" ]]; then
      run_agy=1
      break
    fi
  done
fi

run_stock=1
if (( ${#only[@]} > 0 )); then
  # Only run stock updater if at least one non-agy agent was requested.
  run_stock=0
  for agent in "${only[@]}"; do
    if [[ $agent != "agy" ]]; then
      run_stock=1
      break
    fi
  done
fi

status=0
pids=()

if (( run_stock )); then
  if (( !agy_excluded )); then
    omarchy-agent-usage-update --except agy "${stock_args[@]}" &
  else
    omarchy-agent-usage-update "${stock_args[@]}" &
  fi
  pids+=($!)
fi

if (( run_agy )); then
  (
    python3 "$PLUGIN_DIR/agy_collector.py" --write "${flags[@]}" || exit 1
    switched=$(python3 "$PLUGIN_DIR/agy_accounts.py" autoswitch 2>/dev/null || true)
    if [[ -n $switched ]]; then
      python3 "$PLUGIN_DIR/agy_collector.py" --write --limits-only || exit 1
    fi
  ) &
  pids+=($!)
fi

for pid in "${pids[@]}"; do
  wait "$pid" || status=1
done

exit $status
