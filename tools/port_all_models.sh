#!/usr/bin/env bash
# Rebuilds game/assets/models/*.glb (all 400 WeAreHack monster models) from the
# WeAreHack installer files with tools/port_models.gd.
#
#   tools/port_all_models.sh [wearehack-dir] [godot-binary]
#
# wearehack-dir (default /tmp/wah) is the extracted WeAreHack installer:
#   hack-monster/3d (44 GLBs)      -> game/assets/models/HK_<name>.glb
#   nethack-monster/3d (330 GLBs)  -> game/assets/models/NH_<name>.glb
#   rogue-godot/modelle/monster3d  -> game/assets/models/RG_<name>.glb
# After the port run:  godot --headless --path game --import
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WAH="${1:-/tmp/wah}"
GODOT="${2:-/tmp/tools/Godot_v4.7.2-stable_linux.x86_64}"
LIST="$(mktemp)"
trap 'rm -f "$LIST"' EXIT
for spec in "hack-monster/3d:HK_" "nethack-monster/3d:NH_" "rogue-godot/modelle/monster3d:RG_"; do
	dir="${spec%%:*}"
	pre="${spec##*:}"
	for f in "$WAH/$dir"/*.glb; do
		b="$(basename "$f" .glb)"
		echo "$f::${ROOT}/game/assets/models/${pre}${b}.glb" >>"$LIST"
	done
done
echo "porting $(wc -l <"$LIST") models"
"$GODOT" --headless --path "$ROOT/game" --script "$ROOT/tools/port_models.gd" -- "@$LIST"
