#!/usr/bin/env python3
"""Renderiza o layout esquemático dos mapas (PNG) a partir do JSON gerado por tests/content_maps.tscn.
Uso:
  godot --headless --path . --quit-after 600 res://tests/content_maps.tscn -- --out=maps.json
  python tools/content_render_maps.py maps.json [pasta_saida]
Legenda: círculo grande = folga da base (28 m); tracejado = expansão (22 m); quadrado verde = nó de suprimentos;
triângulo amarelo = nó de energia; estrela branca = ponto de controle; ponto laranja = caixa; seta vermelha = onda."""
import json
import math
import pathlib
import sys

from PIL import Image, ImageDraw, ImageFont

BIOME_BG = {"desert": (150, 120, 85), "ice": (150, 175, 195), "volcanic": (70, 55, 55), "jungle": (45, 95, 80), "lunar": (130, 130, 135)}
PLAYER_COL = [(50, 180, 255), (255, 92, 40), (82, 235, 107), (255, 214, 56)]
SCALE = 4.0


def rot_rect(cx, cz, sx, sz, rot):
    pts = []
    for lx, lz in ((-sx / 2, -sz / 2), (sx / 2, -sz / 2), (sx / 2, sz / 2), (-sx / 2, sz / 2)):
        wx = lx * math.cos(rot) + lz * math.sin(rot)
        wz = -lx * math.sin(rot) + lz * math.cos(rot)
        pts.append((cx + wx, cz + wz))
    return pts


def render(mid, m, outdir):
    sx, sz = m["size"]
    W, H = int(sx * SCALE), int(sz * SCALE)
    bg = BIOME_BG.get(m.get("biome", "desert"), (120, 120, 120))
    img = Image.new("RGB", (W, H), bg)
    d = ImageDraw.Draw(img, "RGBA")
    try:
        font = ImageFont.truetype("arial.ttf", 16)
    except Exception:
        font = ImageFont.load_default()

    def P(p):
        return ((p[0] + sx / 2) * SCALE, (p[1] + sz / 2) * SCALE)

    for gx in range(-int(sx / 2), int(sx / 2) + 1, 20):
        a = P((gx, -sz / 2)); b = P((gx, sz / 2))
        d.line([a, b], fill=(255, 255, 255, 40 if gx else 110), width=1)
    for gz in range(-int(sz / 2), int(sz / 2) + 1, 20):
        a = P((-sx / 2, gz)); b = P((sx / 2, gz))
        d.line([a, b], fill=(255, 255, 255, 40 if gz else 110), width=1)
    d.rectangle([P((-sx / 2 + 4, -sz / 2 + 4)), P((sx / 2 - 4, sz / 2 - 4))], outline=(255, 255, 255, 120))
    for i, s in enumerate(m["start_sites"]):
        c = PLAYER_COL[i % 4]
        x, y = P(s["pos"]); r = 28 * SCALE
        d.ellipse([x - r, y - r, x + r, y + r], fill=c + (45,), outline=c + (200,), width=2)
        d.text((x - 8, y - 8), "J%d" % (i + 1), fill=(255, 255, 255, 255), font=font)
    for s in m.get("expansion_sites", []):
        x, y = P(s["pos"]); r = 22 * SCALE
        d.ellipse([x - r, y - r, x + r, y + r], outline=(255, 255, 255, 170), width=1, fill=(255, 255, 255, 25))
        d.text((x - 6, y - 8), "E", fill=(255, 255, 255, 255), font=font)
    for o in m.get("obstacles", []):
        t = o["type"]
        col = {"rock_large": (90, 70, 55), "cliff": (55, 45, 40), "crystal": (90, 220, 240), "wreck": (110, 110, 115), "spire": (150, 90, 190)}.get(t, (60, 60, 60))
        if "size" in o:
            pts = [P(p) for p in rot_rect(o["pos"][0], o["pos"][1], o["size"][0], o["size"][1], o.get("rot", 0.0))]
            d.polygon(pts, fill=col + (255,), outline=(0, 0, 0, 255))
        else:
            x, y = P(o["pos"]); r = o.get("radius", 3.0) * SCALE
            d.ellipse([x - r, y - r, x + r, y + r], fill=col + (255,), outline=(0, 0, 0, 255))
    for n in m.get("resource_nodes", []):
        x, y = P(n["pos"])
        if n["type"] == "supply":
            d.rectangle([x - 8, y - 8, x + 8, y + 8], fill=(60, 220, 90, 255), outline=(0, 0, 0, 255))
        else:
            d.polygon([(x, y - 10), (x + 9, y + 7), (x - 9, y + 7)], fill=(255, 220, 40, 255), outline=(0, 0, 0, 255))
    for c in m.get("control_points", []):
        x, y = P(c["pos"])
        pts = []
        for k in range(10):
            rr = 12 if k % 2 == 0 else 5
            a = -math.pi / 2 + k * math.pi / 5
            pts.append((x + rr * math.cos(a), y + rr * math.sin(a)))
        d.polygon(pts, fill=(255, 255, 255, 255), outline=(0, 0, 0, 255))
        d.text((x + 12, y - 6), c.get("name", ""), fill=(255, 255, 255, 255), font=font)
    for p in m.get("crate_spawns", []):
        x, y = P(p)
        d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(255, 150, 30, 255), outline=(0, 0, 0, 255))
    for p in m.get("wave_spawns", []):
        x, y = P(p)
        d.polygon([(x, y - 8), (x + 8, y), (x, y + 8), (x - 8, y)], fill=(230, 40, 40, 255), outline=(0, 0, 0, 255))
    d.text((8, 6), "%s  %dx%d  %s  %dj" % (m.get("name", mid), sx, sz, m.get("biome"), m.get("max_players", 2)), fill=(255, 255, 255, 255), font=font)
    out = pathlib.Path(outdir) / ("%s.png" % mid)
    img.save(out)
    return out


def main():
    data = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
    outdir = sys.argv[2] if len(sys.argv) > 2 else "tools/content_out/maps"
    pathlib.Path(outdir).mkdir(parents=True, exist_ok=True)
    for mid, m in data.items():
        print(render(mid, m, outdir))


if __name__ == "__main__":
    main()
