#!/usr/bin/env bash
# Valida os mapas (tests/content_maps.tscn) e gera os PNGs de layout em tools/content_out/maps/.
# Uso: bash tools/content_maps.sh [id_do_mapa]
GODOT="${GODOT:-/c/Users/du-xb/Documents/Godot/Godot_v4.7.2-stable_win64_console.exe}"
cd "$(dirname "$0")/.." || exit 1
mkdir -p tools/content_out/maps
JSON="tools/content_out/maps.json"
ONLY=""
[ -n "$1" ] && ONLY="--only=$1"
timeout 300 "$GODOT" --headless --path . --quit-after 900 res://tests/content_maps.tscn -- --out="$(pwd)/$JSON" $ONLY 2>&1 | grep -E "^(MAPA|ContentMaps|[a-z_]+: rota)|SCRIPT ERROR.*(content|maps)|Parse Error"
python tools/content_render_maps.py "$JSON" tools/content_out/maps
