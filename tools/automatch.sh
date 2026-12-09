#!/usr/bin/env bash
# Partida IA vs IA headless. Ex.: bash tools/automatch.sh --players=cet,cx --diff=normal --map=cratera_kepler --max-time=1500
# Variáveis: FPS (padrão 30). Imprime linhas STATUS/RESULT e erros de script.
GODOT="${GODOT:-/c/Users/du-xb/Documents/Godot/Godot_v4.7.2-stable_win64_console.exe}"
cd "$(dirname "$0")/.." || exit 1
timeout "${TIMEOUT:-1200}" "$GODOT" --headless --path . --fixed-fps "${FPS:-30}" res://tests/AutoMatch.tscn -- "$@" 2>&1 | \
  grep -E "AutoMatch|STATUS|RESULT|SCRIPT ERROR|ERROR|at: |Parse Error|Invalid|Nonexistent|null instance" | head -${LINES_MAX:-200}
exit ${PIPESTATUS[0]}
