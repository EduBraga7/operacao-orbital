#!/usr/bin/env python3
"""Aplica as sugestões de dano de tests/content_balance.tscn -- --solve nos arquivos de facção.
Uso: python tools/content_apply_solve.py solve.txt   (formato: id  dano X (atual Y) ...)
Arredonda: >=40 -> múltiplo de 5; >=10 -> inteiro; senão 0,5."""
import re, sys, pathlib

root = pathlib.Path(__file__).resolve().parent.parent
files = {f: (root / "scripts/data/factions" / f"faction_{f}.gd") for f in ("cet", "cx", "vs")}
text = {k: v.read_text(encoding="utf-8") for k, v in files.items()}


def rnd(x):
    if x >= 40:
        return float(round(x / 5.0) * 5)
    if x >= 10:
        return float(round(x))
    return round(x * 2) / 2.0


for line in pathlib.Path(sys.argv[1]).read_text(encoding="utf-8").splitlines():
    m = re.match(r"(\w+)\s+dano\s+([\d.]+)", line)
    if not m:
        continue
    uid, dmg = m.group(1), rnd(float(m.group(2)))
    fid = uid.split("_")[0]
    s = text[fid]
    i = s.find('"id": "%s", "name"' % uid)
    assert i >= 0, uid
    j = s.find('"weapon": {"damage":', i)
    mm = re.compile(r'("weapon": \{"damage": )([\d.]+)').match(s, j)
    s = s[: mm.start(2)] + ("%.1f" % dmg) + s[mm.end(2):]
    text[fid] = s
for k, v in files.items():
    v.write_text(text[k], encoding="utf-8")
print("ok")
