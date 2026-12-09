#!/usr/bin/env python3
"""Gera docs/GDD.md (v2) a partir do texto-modelo abaixo + tabelas despejadas dos dados reais.
Uso: godot --headless --path . --quit-after 300 res://tests/content_dump.tscn -- --out=tools/content_out/dump.md
     python tools/content_gdd.py        (lê tools/content_out/dump.md e escreve docs/GDD.md)"""
import pathlib, re

root = pathlib.Path(__file__).resolve().parent.parent
dump = (root / "tools/content_out/dump.md").read_text(encoding="utf-8")
parts = re.split(r"^### ", dump, flags=re.M)[1:]
tables = {}
for p in parts:
    title, body = p.split("\n", 1)
    body = body.replace("; \n", "\n").strip()
    body = re.sub(r"\n\nN1 (.*)\n\n", lambda m: "\n\nNíveis da base: N1 " + m.group(1).replace("; N2", "; N2").rstrip("; ") + "\n\n", body, count=1)
    tables[title.strip()] = body

TEMPLATE = (root / "tools/content_gdd_template.md").read_text(encoding="utf-8")
out = TEMPLATE
for key, name in (("CET", "Comando Expedicionário Terrestre"), ("CX", "Coletivo Xenotécnico"), ("VS", "Vanguarda Sintética")):
    out = out.replace("{{TABELAS_%s}}" % key, tables[name])
(root / "docs/GDD.md").write_text(out, encoding="utf-8")
print("docs/GDD.md escrito (%d bytes)" % len(out.encode("utf-8")))
