#!/usr/bin/env bash
# Atalho do agente ai: partida IA x IA com depuração. Ex.: bash tests/ai_run.sh --players=cet,cx --diff=normal,dificil --max-time=900
GODOT="${GODOT:-/c/Users/du-xb/Documents/Godot/Godot_v4.7.2-stable_win64_console.exe}"
cd "$(dirname "$0")/.." || exit 1
timeout "${TIMEOUT:-900}" "$GODOT" --headless --path . --fixed-fps "${FPS:-30}" res://tests/ai_match.tscn -- "$@" 2>&1 | \
  grep -E "AIM|SCRIPT ERROR|ERROR|at: |Parse Error|Invalid|Nonexistent|null instance" | head -${LINES_MAX:-120}
