#!/usr/bin/env bash
# Verificação rápida do projeto Godot (use após editar scripts):
#   bash tools/check.sh --no-import  -> compila todos os scripts + valida dados (rotina; rápido)
#   bash tools/check.sh              -> + reimporta antes (OBRIGATÓRIO após criar class_name novo ou assets novos)
# Saída: linhas de erro + resumo. Código != 0 em falha.
GODOT="${GODOT:-/c/Users/du-xb/Documents/Godot/Godot_v4.7.2-stable_win64_console.exe}"
cd "$(dirname "$0")/.." || exit 1
# Trava global do IMPORT: vários agentes rodam este script em paralelo; o import (que reescreve .godot/) é exclusivo.
# Compilação/validação apenas esperam enquanto alguém importa.
LOCK="${TMPDIR:-/tmp}/oo_godot_import.lock"
stale_clear() {
  if [ -d "$LOCK" ] && [ $(( $(date +%s) - $(stat -c %Y "$LOCK" 2>/dev/null || date +%s) )) -gt 400 ]; then rm -rf "$LOCK"; fi
}
rc=0
waited=0
if [ "$1" != "--no-import" ]; then
  until mkdir "$LOCK" 2>/dev/null; do
    sleep 2; waited=$((waited+2)); stale_clear
    if [ $waited -gt 1200 ]; then echo "AVISO: trava de import ocupada há muito tempo; seguindo sem trava"; break; fi
  done
  trap 'rm -rf "$LOCK"' EXIT
  [ $waited -gt 0 ] && echo "(aguardou $waited s pela trava de import)"
  echo "== import (cache de classes/assets) =="
  timeout 400 "$GODOT" --headless --path . --import 2>&1 | grep -E "ERROR|Error|error:" | grep -v "^$" | head -40
  rm -rf "$LOCK"; trap - EXIT
else
  while [ -d "$LOCK" ] && [ $waited -lt 900 ]; do sleep 2; waited=$((waited+2)); stale_clear; done
  [ $waited -gt 0 ] && echo "(aguardou $waited s um import de outro agente)"
fi
echo "== compilação de scripts =="
out=$(timeout 400 "$GODOT" --headless --path . --quit-after 600 res://tests/CompileAll.tscn 2>&1)
echo "$out" | grep -E "SCRIPT ERROR|Parse Error|FALHA|ERROR|CompileAll:" | head -80
echo "$out" | grep -q "0 falhas" || rc=1
echo "== dados =="
out2=$(timeout 400 "$GODOT" --headless --path . --quit-after 600 res://tests/DataCheck.tscn 2>&1)
echo "$out2" | grep -E "DADOS:|DataCheck:|Facção|Mapa|SCRIPT ERROR|ERROR" | head -60
echo "$out2" | grep -q "DataCheck: 0 erros" || rc=1
exit $rc
