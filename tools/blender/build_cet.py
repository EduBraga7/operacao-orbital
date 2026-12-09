"""
Modelos da facção CET (Comando Expedicionário Terrestre) — hard-surface estilizado.

Rodar (gera GLBs em assets/models/cet/):
    "/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python tools/blender/build_cet.py -- --only cet_titan

Convenções em common.py: frente = -Y, origem no chão, "Turret" = pivô da torre, TeamPaint/TeamGlow = cor do time.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F401,F403
from common import _mesh_obj, _place  # noqa: E402
import bmesh  # noqa: E402
import bpy  # noqa: E402

F = "cet"


# ---------------------------------------------------------------- helpers locais
import common as _c


def box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), material=None, bev=0.05, seg=1, parent=None, taper=1.0):
    """box do common com 1 segmento de chanfro e sem chanfro em peças miúdas (orçamento de tris)."""
    if min(size) < 0.15:
        bev = 0.0
    return _c.box(name, size, loc, rot, material, bev, seg, parent, taper)


def cyl(name, radius, depth, loc=(0, 0, 0), rot=(0, 0, 0), material=None, verts=12, bev=0.03, seg=1, parent=None,
        radius_top=None):
    if radius < 0.2:
        bev = 0.0
    return _c.cyl(name, radius, depth, loc, rot, material, verts, bev, seg, parent, radius_top)


def extrude_x(name, pts_yz, width, loc=(0, 0, 0), material=None, bev=0.04, seg=1, parent=None, rot=(0, 0, 0)):
    """Perfil lateral (lista de (y, z), anti-horário visto de +X) extrudado em X, centrado em x=0."""
    bm = bmesh.new()
    hw = width * 0.5
    left = [bm.verts.new((-hw, y, z)) for (y, z) in pts_yz]
    right = [bm.verts.new((hw, y, z)) for (y, z) in pts_yz]
    n = len(pts_yz)
    bm.faces.new(list(reversed(left)))
    bm.faces.new(right)
    for i in range(n):
        bm.faces.new((left[i], left[(i + 1) % n], right[(i + 1) % n], right[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _mesh_obj(name, bm, material)
    bevel(obj, bev, seg)
    return _place(obj, loc, rot, parent)


def wheel(name, r, w, loc, material, parent, verts=10, bev=0.0):
    """Roda com eixo em X."""
    return cyl(name, r, w, loc, rot=(0, 90, 0), material=material, verts=verts, bev=bev, seg=1, parent=parent)


def pair(fn, x, *a, **kw):
    """Chama fn para +x e -x (lado direito/esquerdo). fn recebe sx (1/-1) e nome-sufixo."""
    return [fn(sx, "L" if sx < 0 else "R", *a, **kw) for sx in (x, -x)]


# ---------------------------------------------------------------- cet_titan (tanque pesado, ~6.4 m)

def cet_titan():
    hull = pal(F, "hull")
    dark = pal(F, "hull_dark")
    metal = pal(F, "metal")
    acc = pal(F, "accent")
    rub = pal(F, "rubber")
    glass = pal(F, "glass", emissive=True, strength=1.5)
    paint = team_paint()
    tglow = team_glow()

    root = empty("cet_titan")

    # ---- lagartas (2 lados) -------------------------------------------------
    def track(sx, side):
        x = 1.62 * sx
        tr = empty("Track" + side, (x, 0, 0), parent=root)
        # banda de borracha com pontas arredondadas (perfil lateral)
        prof = [(-2.75, 0.18), (-3.12, 0.55), (-3.05, 0.95), (-2.7, 1.12),
                (2.75, 1.12), (3.1, 0.92), (3.12, 0.55), (2.75, 0.18)]
        prof = [(y, z) for (y, z) in reversed(prof)]
        extrude_x("TrackBand" + side, prof, 0.86, (0, 0, 0), material=rub, bev=0.05, parent=tr)
        # rodas de apoio e roda motriz/tensora
        for i in range(6):
            y = -2.3 + i * 0.92
            wheel("Road%s%d" % (side, i), 0.36, 0.9, (0, y, 0.52), metal, tr, verts=8)
        for y, nm in ((-2.82, "Idler"), (2.82, "Sprocket")):
            wheel(nm + side, 0.42, 0.92, (0, y, 0.68), dark, tr, verts=10)
        # garras na banda superior
        for i in range(9):
            box("Cleat%s%d" % (side, i), (0.9, 0.16, 0.05), (0, -2.4 + i * 0.6, 1.14), material=dark, bev=0.0, parent=tr)
        # saia blindada (cor do time em cima, escuro embaixo)
        so = 0.47 * sx
        box("Skirt" + side, (0.1, 5.4, 0.42), (so, 0.0, 0.95), material=paint, bev=0.03, parent=tr)
        box("SkirtLow" + side, (0.08, 5.1, 0.18), (so * 0.99, 0.05, 0.67), material=dark, bev=0.02, parent=tr)
        for i in range(4):
            cyl("Bolt%s%d" % (side, i), 0.05, 0.05, (so + 0.055 * sx, -1.9 + i * 1.27, 1.0), rot=(0, 90, 0),
                material=metal, verts=6, bev=0.0, parent=tr)
        return tr

    pair(track, 1.0)

    # ---- casco ---------------------------------------------------------------
    # perfil lateral do casco superior: glacis inclinado na frente (-Y), deck traseiro elevado
    hull_prof = [(-3.05, 0.75), (-3.2, 1.05), (-2.2, 1.62), (1.9, 1.72), (2.95, 1.62), (3.05, 1.0), (2.8, 0.75)]
    hull_prof = list(reversed(hull_prof))
    extrude_x("HullUpper", hull_prof, 2.5, (0, 0, 0), material=hull, bev=0.08, parent=root)
    box("HullLower", (2.3, 5.6, 0.55), (0, 0, 0.62), material=dark, bev=0.06, parent=root)
    # placa frontal com faixa de alerta e farol
    box("Glacis", (2.2, 0.06, 0.55), (0, -2.72, 1.33), rot=(-60, 0, 0), material=hull, bev=0.02, parent=root)
    box("HazardBar", (2.56, 0.12, 0.12), (0, -3.18, 1.02), material=acc, bev=0.02, parent=root)
    for sx in (1, -1):
        box("Light" + ("R" if sx > 0 else "L"), (0.32, 0.1, 0.14), (0.9 * sx, -3.12, 1.2), material=glass, bev=0.02,
            parent=root)
        box("LightHood" + ("R" if sx > 0 else "L"), (0.4, 0.2, 0.06), (0.9 * sx, -3.1, 1.3), material=dark, bev=0.01,
            parent=root)
    # escotilha do motorista e periscópios
    cyl("DriverHatch", 0.3, 0.1, (0.62, -1.75, 1.66), rot=(-17, 0, 0), material=dark, verts=12, parent=root)
    for i in range(3):
        box("Periscope%d" % i, (0.14, 0.08, 0.08), (0.42 + i * 0.2, -2.05, 1.58), rot=(-30, 0, 0), material=glass,
            bev=0.0, parent=root)
    # friso do time ao longo do casco
    for sx in (1, -1):
        box("HullGlow" + ("R" if sx > 0 else "L"), (0.04, 3.6, 0.06), (1.255 * sx, 0.1, 1.45), material=tglow, bev=0.0,
            parent=root)
    # deck do motor: grades e escapes
    box("EngineDeck", (1.9, 1.5, 0.14), (0, 2.25, 1.74), material=dark, bev=0.04, parent=root)
    for i in range(6):
        box("Grille%d" % i, (1.7, 0.08, 0.06), (0, 1.65 + i * 0.24, 1.83), material=metal, bev=0.0, parent=root)
    for sx in (1, -1):
        s = "R" if sx > 0 else "L"
        cyl("Exhaust" + s, 0.13, 0.5, (0.85 * sx, 2.98, 1.35), rot=(90, 0, 0), material=metal, verts=8, parent=root)
        box("Toolbox" + s, (0.36, 1.4, 0.3), (1.0 * sx, 0.6, 1.86), material=hull, bev=0.05, parent=root)
    # ganchos de reboque e caixas laterais
    for sx in (1, -1):
        box("Hook" + ("R" if sx > 0 else "L"), (0.14, 0.2, 0.2), (0.7 * sx, -3.25, 0.82), material=metal, bev=0.03,
            parent=root)

    # ---- torre (pivô "Turret") ---------------------------------------------
    tur = empty("Turret", (0, 0.25, 1.74), parent=root)
    tur.scale = (1.12, 1.12, 1.12)
    cyl("TurretRing", 1.15, 0.22, (0, 0, 0.11), material=dark, verts=16, bev=0.0, parent=tur)
    # corpo facetado (vista de cima, frente = -Y)
    body_pts = [(-0.55, -1.6), (0.55, -1.6), (1.25, -0.9), (1.3, 0.9), (1.0, 1.35), (-1.0, 1.35), (-1.3, 0.9),
                (-1.25, -0.9)]
    body = prism("TurretBody", body_pts, 0.78, (0, 0, 0.18), material=paint, bev=0.09, seg=1, parent=tur)
    # topo levemente menor (dá inclinação às paredes)
    for v in body.data.vertices:
        if v.co.z > 0.5:
            v.co.x *= 0.86
            v.co.y = v.co.y * 0.9 - 0.04
    box("TurretTop", (1.6, 1.6, 0.08), (0, 0.15, 0.98), material=hull, bev=0.03, parent=tur)
    # blindagem de bochecha (cunhas na frente)
    for sx in (1, -1):
        s = "R" if sx > 0 else "L"
        box("Cheek" + s, (0.55, 0.9, 0.5), (0.72 * sx, -1.15, 0.55), rot=(0, 0, 32 * sx), material=hull, bev=0.06,
            parent=tur, taper=0.85)
        box("Smoke" + s, (0.36, 0.22, 0.22), (1.18 * sx, -0.35, 0.82), material=dark, bev=0.03, parent=tur)
        for k in range(3):
            cyl("SmokeTube%s%d" % (s, k), 0.06, 0.18, (1.18 * sx + (k - 1) * 0.1, -0.5, 0.86), rot=(70, 0, 0),
                material=metal, verts=6, bev=0.0, parent=tur)
    # mantelete, canhão e freio de boca
    box("Mantlet", (0.95, 0.4, 0.55), (0, -1.72, 0.58), material=dark, bev=0.08, parent=tur, taper=0.9)
    cyl("BarrelSleeve", 0.24, 0.9, (0, -2.25, 0.58), rot=(90, 0, 0), material=dark, verts=14, parent=tur)
    cyl("Barrel", 0.15, 2.0, (0, -3.3, 0.58), rot=(90, 0, 0), material=metal, verts=14, parent=tur)
    cyl("Evacuator", 0.21, 0.45, (0, -3.15, 0.58), rot=(90, 0, 0), material=hull, verts=14, parent=tur)
    box("MuzzleBrake", (0.44, 0.5, 0.32), (0, -4.45, 0.58), material=dark, bev=0.05, parent=tur)
    box("MuzzleTip", (0.46, 0.08, 0.34), (0, -4.73, 0.58), material=acc, bev=0.02, parent=tur)
    cyl("Coax", 0.05, 0.6, (0.4, -2.0, 0.5), rot=(90, 0, 0), material=metal, verts=6, bev=0.0, parent=tur)
    # cúpula do comandante com metralhadora e mira
    cyl("Cupola", 0.34, 0.26, (0.55, 0.4, 1.12), material=hull, verts=14, parent=tur, radius_top=0.3)
    cyl("CupolaHatch", 0.26, 0.06, (0.55, 0.4, 1.28), material=dark, verts=14, bev=0.0, parent=tur)
    box("MGMount", (0.1, 0.3, 0.16), (0.55, 0.05, 1.33), material=dark, bev=0.02, parent=tur)
    cyl("MG", 0.04, 0.7, (0.55, -0.25, 1.38), rot=(90, 0, 0), material=metal, verts=6, bev=0.0, parent=tur)
    box("SightBox", (0.38, 0.4, 0.3), (-0.55, -0.55, 1.12), material=dark, bev=0.05, parent=tur)
    box("SightGlass", (0.28, 0.04, 0.18), (-0.55, -0.76, 1.13), material=glass, bev=0.0, parent=tur)
    # frisos do time e faixa âmbar
    box("TurretGlow", (1.5, 0.05, 0.06), (0, -1.36, 0.78), material=tglow, bev=0.0, parent=tur)
    for sx in (1, -1):
        box("TurretGlowSide" + ("R" if sx > 0 else "L"), (0.04, 1.3, 0.06), (1.2 * sx * 0.98, 0.15, 0.72),
            material=tglow, bev=0.0, parent=tur)
    box("TurretStripe", (1.4, 0.1, 0.05), (0, 1.0, 1.0), material=acc, bev=0.0, parent=tur)
    # cesto traseiro e antenas
    box("Bustle", (2.0, 0.55, 0.5), (0, 1.55, 0.5), material=hull, bev=0.05, parent=tur)
    for i in range(4):
        box("BasketRail%d" % i, (0.05, 0.05, 0.3), (-0.9 + i * 0.6, 1.86, 0.85), material=dark, bev=0.0, parent=tur)
    box("BasketTop", (1.95, 0.05, 0.05), (0, 1.86, 1.0), material=dark, bev=0.0, parent=tur)
    cyl("Antenna", 0.025, 1.9, (-0.9, 1.3, 1.95), material=metal, verts=5, bev=0.0, parent=tur)
    cyl("AntennaBase", 0.08, 0.12, (-0.9, 1.3, 1.05), material=dark, verts=8, bev=0.0, parent=tur)
    cyl("AntennaTip", 0.05, 0.08, (-0.9, 1.3, 2.9), material=tglow, verts=6, bev=0.0, parent=tur)
    return root


ASSETS = {
    "cet_titan": cet_titan,
}

if __name__ == "__main__" and bpy.app.background:
    only = only_filter()
    for aid, fn in ASSETS.items():
        build(aid, F, fn, only)
