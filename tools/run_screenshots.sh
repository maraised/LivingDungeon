#!/usr/bin/env bash
# Runs the scripted screenshot tour (see _start_shot_tour in game/scripts/nh_main.gd)
# and writes numbered shots (01..19)_*.png into screenshots/ (old numbered shots are removed first).
#
# Needs a real display and a working Vulkan driver (Mobile renderer); do NOT pass
# --headless. On a headless Linux box you can wrap it with xvfb-run and Mesa's
# software Vulkan driver (lavapipe).
#
# Usage:
#   tools/run_screenshots.sh                          # exported Linux build, else `godot` from PATH
#   tools/run_screenshots.sh path/to/exported-build   # any exported desktop build
#   GODOT=/path/to/godot tools/run_screenshots.sh     # force the editor binary (runs with --path game)
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="$PWD/screenshots"
mkdir -p "$OUT"
rm -f "$OUT"/[0-9][0-9]_*.png

if [[ -n "${1:-}" ]]; then
  "$1" --resolution 1280x720 -- --shot "$OUT"
elif [[ -x builds/linux/LivingDungeon.x86_64 ]]; then
  builds/linux/LivingDungeon.x86_64 --resolution 1280x720 -- --shot "$OUT"
else
  "${GODOT:-godot}" --path "$PWD/game" --resolution 1280x720 -- --shot "$OUT"
fi
ls -1 "$OUT"/[0-9][0-9]_*.png
