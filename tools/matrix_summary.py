"""Resume os logs de tools/matrix.sh em <pasta>/SUMMARY.md (e imprime o mesmo texto).

Uso: python tools/matrix_summary.py docs/integration/matrix
Para cada partida: código de saída, tempo real, resultado (vitória/tempo esgotado), equipe vencedora, tempo de jogo,
pico de física e de entidades, contagem de erros e os erros distintos (mensagem + local) mais frequentes.
No fim, os erros distintos de TODAS as partidas, agrupados, com as partidas onde aparecem.
"""
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ERR_RE = re.compile(r"^(SCRIPT ERROR|ERROR|WARNING|USER ERROR|USER SCRIPT ERROR):\s*(.*)$")
AT_RE = re.compile(r"^\s+at:\s*(.*)$")
IGNORE = ("resources still in use at exit", "ObjectDB instances leaked", "leaked at exit")


def parse_log(path: Path) -> dict:
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
    info = {"name": path.stem, "rc": None, "wall": None, "result": None, "errors": Counter(), "warnings": Counter(),
            "status_last": ""}
    pending = None
    for ln in lines:
        m = ERR_RE.match(ln)
        if m:
            if pending:
                _add(info, pending, "")
            pending = (m.group(1), m.group(2).strip())
            continue
        a = AT_RE.match(ln)
        if a and pending:
            _add(info, pending, a.group(1).strip())
            pending = None
            continue
        if pending:
            _add(info, pending, "")
            pending = None
        if ln.startswith("RESULT "):
            try:
                info["result"] = json.loads(ln[7:])
            except json.JSONDecodeError:
                info["result"] = {"result": "json_invalido"}
        elif ln.startswith("STATUS "):
            info["status_last"] = ln[7:]
        elif ln.startswith("MATRIX "):
            for kv in ln[7:].split():
                k, _, v = kv.partition("=")
                if k == "rc":
                    info["rc"] = int(v)
                elif k == "wall":
                    info["wall"] = int(v)
    if pending:
        _add(info, pending, "")
    return info


def _add(info: dict, pending: tuple, where: str) -> None:
    kind, msg = pending
    if any(s in msg for s in IGNORE):
        return
    key = f"{msg} @ {where}" if where else msg
    if kind == "WARNING":
        info["warnings"][key] += 1
    else:
        info["errors"][key] += 1


def perf_of(res: dict) -> tuple:
    peak, ents = 0.0, 0
    for p in (res or {}).get("players", []) or []:
        if isinstance(p, dict) and isinstance(p.get("perf"), dict):
            peak = max(peak, float(p["perf"].get("physics_ms_peak", 0) or 0))
            ents = max(ents, int(p["perf"].get("entities_peak", 0) or 0))
    return peak, ents


def main() -> None:
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "docs/integration/matrix")
    logs = sorted(folder.glob("*.log"))
    rows, all_errs = [], defaultdict(lambda: [0, []])
    for lg in logs:
        inf = parse_log(lg)
        res = inf["result"] or {}
        peak, ents = perf_of(res)
        n_err = sum(inf["errors"].values())
        rows.append((inf, res, peak, ents, n_err))
        for k, c in inf["errors"].items():
            all_errs[k][0] += c
            all_errs[k][1].append(inf["name"])
    out = ["# Matriz IA×IA — resumo", "",
           "| partida | rc | real (s) | resultado | vencedora | jogo (s) | física pico (ms) | entidades | erros |",
           "|---|---|---|---|---|---|---|---|---|"]
    for inf, res, peak, ents, n_err in rows:
        out.append("| %s | %s | %s | %s | %s | %s | %.1f | %d | %d |" % (
            inf["name"], inf["rc"], inf["wall"], res.get("result", "SEM RESULT"), res.get("winning_team", "-"),
            int(float(res.get("time", 0) or 0)), peak, ents, n_err))
    out += ["", "## Erros distintos (todas as partidas)", ""]
    if not all_errs:
        out.append("Nenhum erro de script/engine.")
    for k, (c, names) in sorted(all_errs.items(), key=lambda kv: -kv[1][0]):
        uniq = sorted(set(names))
        out.append("- **%dx** em %d partidas (%s): `%s`" % (c, len(uniq), ", ".join(uniq[:6]) + ("…" if len(uniq) > 6 else ""), k[:400]))
    out += ["", "## Sem RESULT (travou, caiu ou tempo real esgotado)", ""]
    bad = [inf["name"] + " (último STATUS: " + inf["status_last"][:160] + ")" for inf, res, *_ in rows if not res]
    out += ["- " + b for b in bad] if bad else ["Nenhuma."]
    text = "\n".join(out) + "\n"
    (folder / "SUMMARY.md").write_text(text, encoding="utf-8")
    sys.stdout.reconfigure(encoding="utf-8")
    print(text)


if __name__ == "__main__":
    main()
