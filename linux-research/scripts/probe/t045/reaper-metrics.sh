#!/usr/bin/env bash
# metric.sh over the shots.sh runs in evidence/t045/reaper, one text region set per UI.
# Usage: reaper-metrics.sh <evidence/t045/reaper>
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
R="$1"
regions() {
  case "$1" in
    effect*)   echo "title 0.02 0.42 0.98 0.58|header 0.22 0.02 0.9 0.31|labels 0.1 0.6 0.9 0.68|values 0.1 0.88 0.9 0.96";;
    controls*) echo "captions 0 0 1 0.035|panel 0.6 0.8 1 1";;
    gneiss*)   echo "top 0.08 0 0.98 0.28|hint 0.3 0.32 0.7 0.38";;
    sand*)     echo "menu 0.6 0.3 0.8 0.75|values 0.3 0.78 0.55 1";;
  esac
}
for dir in "$R"/*/; do
  run="$(basename "$dir")"
  IFS='|' read -r -a specs <<< "$(regions "$run")"
  [ ${#specs[@]} -gt 0 ] || continue
  for shot in open scaled; do
    [ -f "$dir/$shot.png" ] || continue
    "$HERE/metric.sh" "$dir/$shot.png" "${specs[@]}" | sed "s|^|$run/$shot |"
  done
done
