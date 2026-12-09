#!/usr/bin/env bash
# Roda a matriz de partidas IA×IA (tools/matrix_cases.txt) em paralelo e gera um resumo.
#   bash tools/matrix.sh                 -> todas as partidas (P=5 em paralelo)
#   bash tools/matrix.sh k_cet_cx s_2v2  -> só as partidas nomeadas
# Variáveis: P (paralelas, padrão 5), MAXT (tempo de jogo máx., padrão 1800 s), WALL (tempo real máx. por partida, 1500 s),
#            OUT (pasta de saída, padrão docs/integration/matrix).
# Saída: <OUT>/<nome>.log (log completo, máx. 4 MB) e <OUT>/SUMMARY.md (via tools/matrix_summary.py).
GODOT="${GODOT:-/c/Users/du-xb/Documents/Godot/Godot_v4.7.2-stable_win64_console.exe}"
cd "$(dirname "$0")/.." || exit 1
OUT="${OUT:-docs/integration/matrix}"
P="${P:-5}"
MAXT="${MAXT:-1800}"
WALL="${WALL:-1500}"
mkdir -p "$OUT"
export GODOT OUT MAXT WALL

run_one() {
  local line="$1"
  local name="${line%%|*}"
  local args="${line#*|}"
  local t0=$(date +%s)
  # --max-time do caso tem prioridade (vem depois do padrão).
  # shellcheck disable=SC2086
  timeout "$WALL" "$GODOT" --headless --path . --fixed-fps 30 res://tests/AutoMatch.tscn -- --max-time="$MAXT" --report=60 $args \
    2>&1 | head -c 4000000 > "$OUT/$name.log"
  local rc=${PIPESTATUS[0]}
  local t1=$(date +%s)
  echo "MATRIX name=$name rc=$rc wall=$((t1 - t0))" >> "$OUT/$name.log"
  echo "fim: $name rc=$rc ${t1}-${t0}=$((t1 - t0)) s"
}
export -f run_one

if [ $# -gt 0 ]; then
  pat="^($(IFS='|'; echo "$*"))\|"
  grep -E "$pat" tools/matrix_cases.txt > "$OUT/.cases"
else
  grep -vE '^\s*(#|$)' tools/matrix_cases.txt > "$OUT/.cases"
fi
echo "Rodando $(wc -l < "$OUT/.cases") partidas, $P em paralelo..."
tr '\n' '\0' < "$OUT/.cases" | xargs -0 -P "$P" -I{} bash -c 'run_one "$1"' _ {}
python tools/matrix_summary.py "$OUT"
