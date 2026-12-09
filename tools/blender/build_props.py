"""
Gera os PROPS do Operação Orbital (rochas, penhasco, cristais, destroços, plantas, espira, detritos, caixa,
pontos de captura e plataforma de expansão) em assets/models/props/*.glb e a folha de contato docs/art/props_sheet.png.

Uso:
  blender --background --factory-startup --python tools/blender/build_props.py                 # tudo (GLBs + folha)
  blender --background --factory-startup --python tools/blender/build_props.py -- --only rock_large_a,cliff_a
  blender --background --factory-startup --python tools/blender/build_props.py -- --no-sheet   # só GLBs
  blender --background --factory-startup --python tools/blender/build_props.py -- --sheet-only # só a folha

Convenções (ver docs/ARCHITECTURE.md §8 e common.py): metros, Z para cima, frente = -Y, origem no chão.
Materiais por NOME (Models.gd tinge por bioma): "Rock" (corpo), "RockTop" (topo: neve/musgo/areia),
"RockVein" (veios: brasa/gelo/musgo), "Crystal", "Plant", "PlantGlow", "Metal", "MetalDark", "Hazard";
"TeamGlow"/"TeamPaint" recebem a cor do dono (pontos de captura, caixa, expansão).
Nós "Spin_*" / "Bob_*" são animados pelo jogo (Models/ModelAnimator).
Tamanhos: rock_small ~3-4 m, rock_large ~7-8 m, cliff_a 30x5x8 m (comprimento no eixo X), spire_a ~12 m,
crystal ~3-5 m, wreck ~5-6 m, capture_* 7-9 m de plataforma, expansion_pad 14 m de diâmetro.
"""
import sys
import os
import math
import random

sys.path.insert(0, os.path.dirname(__file__))
import bpy
import bmesh
from mathutils import Vector, Euler
import common as C
from common import (empty, box, cyl, sphere, torus, prism, mat, team_glow, team_paint, finalize, count_tris,
                    export_glb, reset_scene, args, PROJECT_ROOT, MODELS_DIR)

OUT_DIR = "props"
SHEET_PATH = os.path.join(PROJECT_ROOT, "docs", "art", "props_sheet.png")


# ---------------------------------------------------------------- materiais por nome

def m_rock():
    return mat("Rock", (0.45, 0.36, 0.30), 0.0, 0.92)


def m_top():
    return mat("RockTop", (0.62, 0.54, 0.45), 0.0, 0.95)


def m_vein():
    return mat("RockVein", (0.30, 0.22, 0.20), 0.0, 0.8)


def m_crystal():
    return mat("Crystal", (0.35, 0.80, 1.0), 0.1, 0.12, emission=(0.35, 0.8, 1.0), strength=1.4)


def m_plant():
    return mat("Plant", (0.25, 0.55, 0.35), 0.0, 0.7)


def m_pglow():
    return mat("PlantGlow", (0.6, 1.0, 0.7), 0.0, 0.4, emission=(0.6, 1.0, 0.7), strength=2.2)


def m_metal():
    return mat("Metal", (0.42, 0.43, 0.45), 0.7, 0.45)


def m_dark():
    return mat("MetalDark", (0.16, 0.16, 0.18), 0.6, 0.55)


def m_hazard():
    return mat("Hazard", (0.8, 0.5, 0.12), 0.3, 0.6)


def m_scorch():
    return mat("Scorch", (0.05, 0.05, 0.05), 0.0, 1.0)


# ---------------------------------------------------------------- primitivas próprias

def rock(name, rx, ry, rz, seed, rough=0.25, subdiv=2, parent=None, loc=(0, 0, 0), rot=(0, 0, 0),
         top=0.55, vein=0.10, flat=0.42, stretch=1.0):
    """Rocha facetada: icosfera deformada com base plana. Faces voltadas para cima = RockTop; alguns veios = RockVein."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    ph = [rnd.uniform(0, 6.28) for _ in range(4)]
    for v in bm.verts:
        x, y, z = v.co
        n = rough * rnd.uniform(-1, 1) + 0.16 * math.sin(2.3 * x + ph[0]) * math.cos(1.7 * y + ph[1]) + 0.12 * math.sin(3.1 * z + ph[2])
        # ombros mais angulosos: empurra o equador para fora
        n += 0.08 * (1.0 - abs(z)) * math.sin(5.0 * (x + y) + ph[3])
        s = 1.0 + n
        v.co = Vector((x * s * rx * stretch, y * s * ry, z * s * rz))
        if v.co.z < -flat * rz:
            v.co.z = -flat * rz
    for v in bm.verts:
        v.co.z += flat * rz
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        if n.z > top:
            f.material_index = 1
        elif n.z < 0.3 and n.z > -0.5 and rnd.random() < vein:
            f.material_index = 2
        else:
            f.material_index = 0
    obj = C._mesh_obj(name, bm, None)
    for m in (m_rock(), m_top(), m_vein()):
        obj.data.materials.append(m)
    return C._place(obj, loc, rot, parent)


def crystal(name, r, h, loc=(0, 0, 0), rot=(0, 0, 0), sides=6, seed=0, parent=None, material=None, lean=0.15):
    """Cristal facetado de base poligonal irregular e ponta inclinada."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    r0, r1 = [], []
    for i in range(sides):
        a = 2 * math.pi * i / sides
        k0 = 1.0 + rnd.uniform(-0.12, 0.12)
        k1 = 0.92 + rnd.uniform(-0.1, 0.1)
        r0.append(bm.verts.new((r * k0 * math.cos(a), r * k0 * math.sin(a), 0.0)))
        r1.append(bm.verts.new((r * k1 * math.cos(a + 0.12), r * k1 * math.sin(a + 0.12), h * 0.72)))
    apex = bm.verts.new((rnd.uniform(-lean, lean) * r, rnd.uniform(-lean, lean) * r, h))
    bm.faces.new(list(reversed(r0)))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
        bm.faces.new((r1[i], r1[j], apex))
    obj = C._mesh_obj(name, bm, material or m_crystal())
    return C._place(obj, loc, rot, parent)


def rod(name, p0, p1, r0, r1, material, parent=None, verts=8, bev=0.0):
    """Cone/cilindro entre dois pontos (para hastes, tubos, pernas, tentáculos)."""
    a = Vector(p0)
    b = Vector(p1)
    d = b - a
    L = d.length
    o = cyl(name, r0, L, (0, 0, 0), (0, 0, 0), material, verts=verts, bev=bev, seg=1, parent=parent, radius_top=r1)
    o.location = (a + b) * 0.5
    o.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return o


def spire(name, r0, h, rings, sides, seed, parent=None, loc=(0, 0, 0), rot=(0, 0, 0), lean=(0.0, 0.0)):
    """Espira de rocha alta: pilha de anéis irregulares que afina até a ponta."""
    rnd = random.Random(seed)
    bm = bmesh.new()
    rings_v = []
    for k in range(rings + 1):
        t = k / rings
        rad = r0 * (1.0 - t) ** 0.85 + 0.05
        z = h * t
        cx = lean[0] * t * t * h + 0.15 * rad * math.sin(k * 1.7)
        cy = lean[1] * t * t * h + 0.15 * rad * math.cos(k * 2.1)
        ring = []
        twist = k * 0.25
        for i in range(sides):
            a = 2 * math.pi * i / sides + twist
            kk = 1.0 + rnd.uniform(-0.22, 0.22)
            ring.append(bm.verts.new((cx + rad * kk * math.cos(a), cy + rad * kk * math.sin(a), z)))
        rings_v.append(ring)
    apex = bm.verts.new((lean[0] * h, lean[1] * h, h * 1.04))
    bm.faces.new(list(reversed(rings_v[0])))
    for k in range(rings):
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((rings_v[k][i], rings_v[k][j], rings_v[k + 1][j], rings_v[k + 1][i]))
    for i in range(sides):
        j = (i + 1) % sides
        bm.faces.new((rings_v[rings][i], rings_v[rings][j], apex))
    bm.normal_update()
    for f in bm.faces:
        n = f.normal
        f.material_index = 1 if n.z > 0.6 else (2 if (rnd.random() < 0.07 and n.z < 0.4) else 0)
    obj = C._mesh_obj(name, bm, None)
    for m in (m_rock(), m_top(), m_vein()):
        obj.data.materials.append(m)
    return C._place(obj, loc, rot, parent)


# ---------------------------------------------------------------- props de terreno

def build_rock_small(variant):
    root = empty("rock_small_%s" % variant)
    if variant == "a":
        rock("Main", 1.7, 1.45, 1.25, 11, 0.22, 2, root, (0, 0, 0), (0, 0, 20))
        rock("Side1", 0.85, 0.75, 0.7, 12, 0.25, 1, root, (1.9, 0.9, 0), (0, 0, 70))
        rock("Side2", 0.6, 0.55, 0.5, 13, 0.25, 1, root, (-1.7, -0.9, 0), (0, 0, 10))
        rock("Pebble", 0.35, 0.3, 0.28, 14, 0.2, 1, root, (0.9, -1.9, 0), (0, 0, 40))
    else:
        rock("Main", 1.3, 1.5, 1.7, 21, 0.2, 2, root, (0, 0, 0), (0, 0, -30), vein=0.14)
        rock("Side1", 0.95, 0.85, 0.8, 22, 0.25, 1, root, (-1.8, 0.7, 0), (0, 0, 50))
        rock("Side2", 0.5, 0.55, 0.45, 23, 0.25, 1, root, (1.5, -1.2, 0), (0, 0, 80))
    return root


def build_rock_large(variant):
    root = empty("rock_large_%s" % variant)
    if variant == "a":
        rock("Main", 3.6, 3.1, 2.9, 31, 0.2, 2, root, (0, 0, 0), (0, 0, 15), vein=0.12)
        rock("Slab", 1.8, 1.5, 1.9, 32, 0.26, 2, root, (3.5, 1.6, 0), (0, 0, 25))
        rock("Back", 1.6, 1.5, 1.4, 33, 0.25, 1, root, (-3.2, -1.8, 0), (0, 0, -20))
        rock("Chip1", 0.8, 0.7, 0.6, 34, 0.25, 1, root, (-1.0, 3.4, 0), (0, 0, 20))
        rock("Chip2", 0.5, 0.5, 0.45, 35, 0.2, 1, root, (2.4, -3.0, 0), (0, 0, 60))
    else:
        rock("Main", 2.9, 3.9, 3.7, 41, 0.2, 2, root, (0, 0, 0), (0, 0, -25), vein=0.14)
        rock("Slab", 2.0, 1.6, 1.7, 42, 0.26, 2, root, (-3.2, 1.2, 0), (0, 0, 35))
        rock("Back", 1.4, 1.7, 1.5, 43, 0.25, 1, root, (2.9, -2.1, 0), (0, 0, 10))
        rock("Chip1", 0.9, 0.8, 0.7, 44, 0.25, 1, root, (1.8, 3.2, 0), (0, 0, 20))
        rock("Chip2", 0.5, 0.5, 0.45, 45, 0.2, 1, root, (-2.0, -3.3, 0), (0, 0, 60))
    return root


def build_cliff():
    """Muralha de rocha modular ~30x5x8 m (comprimento em X). Peças sobrepostas com topo irregular."""
    root = empty("cliff_a")
    rnd = random.Random(77)
    n = 8
    for i in range(n):
        t = i / (n - 1)
        x = -13.2 + 26.4 * t
        h = 3.6 + 1.6 * math.sin(t * 5.0 + 0.7) + (1.4 if i % 3 == 1 else 0.0)
        rock("Wall%d" % i, 3.6, 2.6, h, 100 + i, 0.2, 2, root, (x, rnd.uniform(-0.4, 0.4), 0), (0, 0, rnd.uniform(0, 60)),
             vein=0.08, flat=0.2)
    for i in range(6):
        x = -11.0 + i * 4.4 + rnd.uniform(-0.6, 0.6)
        side = 1 if i % 2 == 0 else -1
        rock("Buttress%d" % i, 2.0, 1.7, 2.6 + (i % 3) * 0.8, 120 + i, 0.24, 1, root, (x, side * 2.1, 0), (0, 0, rnd.uniform(0, 90)))
    for i in range(5):
        x = -12.0 + i * 6.0 + rnd.uniform(-1, 1)
        rock("Talus%d" % i, 0.9, 0.8, 0.6, 140 + i, 0.25, 1, root, (x, rnd.choice([-1, 1]) * 3.2, 0), (0, 0, rnd.uniform(0, 90)))
    # torre de topo irregular
    spire("Needle", 1.1, 8.0, 5, 6, 150, root, (6.5, 0.3, 0), (0, 0, 0), lean=(0.02, 0.0))
    return root


def build_crystal(variant):
    root = empty("crystal_%s" % variant)
    rock("Base", 1.8, 1.6, 0.8, 200 if variant == "a" else 201, 0.2, 1, root, (0, 0, 0), (0, 0, 10), vein=0.0)
    if variant == "a":
        crystal("Big", 0.85, 5.0, (0, 0, 0.3), (4, 0, -6), 6, 1, root)
        crystal("C2", 0.55, 3.4, (1.2, 0.5, 0.2), (-8, 0, -24), 6, 2, root)
        crystal("C3", 0.5, 2.9, (-1.1, 0.4, 0.2), (8, 0, 22), 5, 3, root)
        crystal("C4", 0.35, 1.9, (0.4, -1.2, 0.2), (-32, 0, 6), 5, 4, root)
        crystal("C5", 0.3, 1.4, (-0.6, -0.9, 0.2), (-26, 0, 40), 5, 5, root)
    else:
        crystal("Big", 0.7, 3.8, (-0.5, 0, 0.3), (0, 0, 18), 6, 6, root)
        crystal("C2", 0.6, 3.0, (0.9, 0.4, 0.2), (10, 0, -28), 6, 7, root)
        crystal("C3", 0.4, 2.0, (0.2, -1.0, 0.2), (-34, 0, -8), 5, 8, root)
        crystal("C4", 0.3, 1.6, (1.4, -0.7, 0.2), (-10, 0, -42), 5, 9, root)
        crystal("C5", 0.45, 2.4, (-1.5, 0.8, 0.2), (14, 0, 38), 5, 10, root)
    return root


def build_spire():
    root = empty("spire_a")
    rock("Foot", 3.0, 2.8, 1.6, 300, 0.2, 2, root, (0, 0, 0), (0, 0, 0), vein=0.1)
    spire("Main", 2.1, 12.0, 7, 7, 301, root, (0, 0, 0.6), (0, 0, 0), lean=(0.03, 0.01))
    spire("Side1", 1.1, 6.5, 5, 6, 302, root, (2.3, 1.0, 0.2), (0, 0, 0), lean=(0.08, 0.02))
    spire("Side2", 0.8, 4.8, 4, 6, 303, root, (-1.8, 1.6, 0.2), (0, 0, 0), lean=(-0.07, 0.03))
    rock("Chip", 0.7, 0.6, 0.5, 304, 0.25, 1, root, (-2.6, -1.6, 0), (0, 0, 40))
    return root


# ---------------------------------------------------------------- destroços

def build_wreck_a():
    """Casco de veículo terrestre destruído (genérico, sem identidade de facção)."""
    root = empty("wreck_a")
    hull = empty("Hull", (0, 0, 0.5), root)
    hull.rotation_euler = Euler((math.radians(6), math.radians(-8), math.radians(14)))
    box("Chassis", (3.2, 5.4, 1.0), (0, 0, 0.8), material=m_dark(), bev=0.18, parent=hull, taper=0.85)
    box("Plate", (2.4, 2.6, 0.5), (0.3, 0.2, 1.5), (8, 0, 18), material=m_metal(), bev=0.1, parent=hull)
    box("TornSide", (0.2, 3.0, 0.9), (1.7, 0.4, 0.9), (0, 0, 14), material=m_metal(), bev=0.04, parent=hull)
    box("Track", (0.9, 4.8, 0.9), (-1.9, 0, 0.5), (0, 0, -6), material=m_scorch(), bev=0.2, parent=hull)
    for i in range(5):
        cyl("Wheel%d" % i, 0.36, 0.5, (-1.9, -2.0 + i * 1.0, 0.5), (0, 90, 0), m_metal(), verts=10, bev=0.03, parent=hull)
    rod("Barrel", (0.5, -1.0, 1.9), (2.5, -3.6, 0.5), 0.17, 0.15, m_metal(), parent=hull)
    box("Hazard", (1.1, 0.8, 0.1), (-0.5, 1.6, 1.6), (5, 0, 8), material=m_hazard(), bev=0.02, parent=hull)
    box("Soot", (2.6, 2.2, 0.06), (0.0, 0.8, 1.32), (4, 0, 10), material=m_scorch(), bev=0.0, parent=hull)
    rock("Rubble", 0.9, 0.7, 0.5, 310, 0.25, 1, root, (2.4, -2.4, 0), (0, 0, 20), vein=0.0)
    box("Scrap", (1.0, 0.7, 0.12), (-2.8, -2.6, 0.2), (3, 0, 50), material=m_metal(), bev=0.02, parent=root)
    return root


def build_wreck_b():
    """Fuselagem de aeronave caída, uma asa quebrada e motor solto."""
    root = empty("wreck_b")
    fus = empty("Fuselage", (0, 0, 1.0), root)
    fus.rotation_euler = Euler((math.radians(-6), math.radians(8), math.radians(24)))
    sphere("Body", 1.0, (0, 0, 0), m_dark(), subdiv=2, parent=fus, scale=(1.0, 3.4, 0.9))
    sphere("Cockpit", 0.6, (0, -2.3, 0.35), m_metal(), subdiv=1, parent=fus, scale=(0.8, 1.2, 0.6))
    prism("Wing", [(0.6, 0.6), (4.2, -0.8), (4.0, -1.6), (0.6, -1.4)], 0.2, loc=(0, 0.4, -0.1), rot=(0, 0, 0),
          material=m_metal(), bev=0.04, parent=fus)
    prism("Stump", [(-0.6, 0.6), (-1.7, 0.4), (-1.7, -0.4), (-0.6, -0.6)], 0.2, loc=(0, 0.4, -0.1), material=m_metal(), bev=0.04, parent=fus)
    box("Fin", (0.12, 1.6, 1.8), (0, 3.2, 1.0), (0, 0, 0), material=m_metal(), bev=0.03, parent=fus)
    cyl("EngineHole", 0.55, 1.0, (1.5, 2.4, 0.2), (90, 0, 0), m_scorch(), verts=12, bev=0.03, parent=fus)
    cyl("Engine", 0.55, 1.5, (4.5, -2.8, 0.4), (80, 0, 35), m_dark(), verts=12, bev=0.04, parent=root)
    cyl("EngineCore", 0.4, 0.2, (4.0, -2.0, 0.4), (80, 0, 35), m_metal(), verts=10, bev=0.02, parent=root)
    box("Panel", (1.4, 1.0, 0.1), (-3.0, -1.2, 0.2), (4, 0, 50), material=m_metal(), bev=0.02, parent=root)
    box("Hazard", (0.9, 0.6, 0.1), (0.2, -0.5, 1.8), (-6, 8, 24), material=m_hazard(), bev=0.02, parent=root)
    rock("Dirt", 1.1, 0.9, 0.5, 311, 0.25, 1, root, (-1.8, 2.8, 0), (0, 0, 10), vein=0.0)
    return root


def build_debris():
    root = empty("debris_a")
    rnd = random.Random(21)
    for i in range(9):
        a = i * 2.399
        rr = 0.9 + i * 0.42
        m = m_metal() if i % 2 == 0 else m_dark()
        box("Plate%d" % i, (rnd.uniform(1.0, 2.2), rnd.uniform(0.8, 1.6), 0.12),
            (math.cos(a) * rr, math.sin(a) * rr, 0.1 + 0.1 * (i % 3)),
            (rnd.uniform(-12, 12), rnd.uniform(-12, 12), rnd.uniform(0, 180)), material=m, bev=0.02, parent=root)
    cyl("Barrel", 0.38, 1.2, (0.8, 0.4, 0.35), (80, 0, 30), m_dark(), verts=10, bev=0.03, parent=root)
    cyl("Pipe", 0.12, 2.6, (-1.0, 1.3, 0.2), (88, 0, -30), m_metal(), verts=8, bev=0.01, parent=root)
    box("Hazard", (0.9, 0.6, 0.08), (-0.3, -0.9, 0.3), (0, 0, 20), material=m_hazard(), bev=0.01, parent=root)
    rock("Rubble", 0.6, 0.5, 0.35, 320, 0.25, 1, root, (1.6, -1.3, 0), (0, 0, 10), vein=0.0)
    return root


# ---------------------------------------------------------------- plantas alienígenas

def build_plant(variant):
    root = empty("plant_%s" % variant)
    if variant == "a":
        # tufo de hastes curvas com bulbos luminosos
        rock("Mound", 1.0, 0.9, 0.35, 330, 0.15, 1, root, (0, 0, 0), (0, 0, 0), vein=0.0)
        for i in range(6):
            a = 2 * math.pi * i / 6 + 0.3
            h = 2.2 + (i % 3) * 0.8
            bx, by = math.cos(a) * 0.4, math.sin(a) * 0.4
            mx, my = math.cos(a) * 0.9, math.sin(a) * 0.9
            tx, ty = math.cos(a) * 1.5, math.sin(a) * 1.5
            rod("StalkA%d" % i, (bx, by, 0.1), (mx, my, h * 0.55), 0.12, 0.08, m_plant(), root, 6)
            rod("StalkB%d" % i, (mx, my, h * 0.55), (tx, ty, h), 0.08, 0.05, m_plant(), root, 6)
            sphere("Bulb%d" % i, 0.26 + 0.05 * (i % 2), (tx, ty, h + 0.15), m_pglow(), subdiv=1, parent=root)
        for i in range(4):
            a = 2 * math.pi * i / 4 + 0.8
            prism("Leaf%d" % i, [(0.0, 0.0), (0.3, 1.0), (0.0, 1.9), (-0.3, 1.0)], 0.05,
                  loc=(math.cos(a) * 0.3, math.sin(a) * 0.3, 0.2), rot=(-35, 0, math.degrees(a) - 90), material=m_plant(), bev=0.01, parent=root)
    else:
        # cogumelo-anêmona com tentáculos
        rock("Mound", 1.2, 1.1, 0.35, 331, 0.15, 1, root, (0, 0, 0), (0, 0, 0), vein=0.0)
        rod("Stem", (0, 0, 0.1), (0.15, 0.1, 2.6), 0.36, 0.22, m_plant(), root, 8)
        sphere("Cap", 1.5, (0.15, 0.1, 2.7), m_plant(), subdiv=2, parent=root, scale=(1.0, 1.0, 0.5))
        torus("GlowRing", 1.15, 0.07, (0.15, 0.1, 2.75), (0, 0, 0), m_pglow(), seg=24, ring=5, parent=root)
        for i in range(8):
            a = 2 * math.pi * i / 8
            sx, sy = math.cos(a) * 0.9, math.sin(a) * 0.9
            ex, ey = math.cos(a) * 1.7, math.sin(a) * 1.7
            rod("Tent%d" % i, (sx, sy, 0.8), (ex, ey, 0.25), 0.07, 0.03, m_plant(), root, 5)
            sphere("Tip%d" % i, 0.13, (ex, ey, 0.2), m_pglow(), subdiv=1, parent=root)
        for i in range(3):
            a = 2 * math.pi * i / 3 + 0.5
            sphere("Spore%d" % i, 0.18, (math.cos(a) * 1.9, math.sin(a) * 1.9, 0.4), m_pglow(), subdiv=1, parent=root)
    return root


# ---------------------------------------------------------------- caixa / captura / expansão

def build_crate():
    root = empty("supply_crate")
    box("Body", (1.5, 1.5, 1.1), (0, 0, 0.65), material=m_metal(), bev=0.08, parent=root)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box("Post", (0.2, 0.2, 1.2), (sx * 0.72, sy * 0.72, 0.65), material=m_dark(), bev=0.04, parent=root)
    box("Lid", (1.64, 1.64, 0.16), (0, 0, 1.22), material=m_dark(), bev=0.05, parent=root)
    box("Base", (1.64, 1.64, 0.16), (0, 0, 0.08), material=m_dark(), bev=0.05, parent=root)
    for sx in (-1, 1):
        box("GlowX", (0.06, 1.0, 0.12), (sx * 0.77, 0, 0.7), material=team_glow(), bev=0.0, parent=root)
        box("GlowY", (1.0, 0.06, 0.12), (0, sx * 0.77, 0.7), material=team_glow(), bev=0.0, parent=root)
    box("Hazard", (0.7, 0.7, 0.05), (0, 0, 1.32), material=m_hazard(), bev=0.01, parent=root)
    box("LidGlow", (0.35, 0.08, 0.06), (0, 0, 1.38), material=team_glow(), bev=0.0, parent=root)
    return root


def _capture_base(root, r=4.0):
    cyl("Base", r, 0.45, (0, 0, 0.22), material=m_dark(), verts=24, bev=0.08, parent=root)
    cyl("Plate", r - 0.5, 0.14, (0, 0, 0.5), material=m_metal(), verts=24, bev=0.03, parent=root)
    torus("OwnerRing", r - 0.4, 0.09, (0, 0, 0.58), material=team_glow(), seg=40, ring=6, parent=root)
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        box("Hazard%d" % i, (1.0, 0.35, 0.05), (math.cos(a) * (r - 1.1), math.sin(a) * (r - 1.1), 0.58),
            (0, 0, math.degrees(a) + 90), material=m_hazard(), bev=0.01, parent=root)


def build_capture_supply():
    """Extrator de suprimentos: torre de sondagem com broca giratória, tanques e tubos."""
    root = empty("capture_supply")
    _capture_base(root)
    cyl("Collar", 1.5, 1.1, (0, 0, 1.1), material=m_metal(), verts=14, bev=0.1, parent=root)
    cyl("Housing", 0.9, 0.6, (0, 0, 1.7), material=m_dark(), verts=12, bev=0.06, parent=root)
    for i, a in enumerate((0.3, 2.4, 4.5)):
        x, y = math.cos(a) * 1.1, math.sin(a) * 1.1
        rod("Leg%d" % i, (x, y, 0.6), (x * 0.3, y * 0.3, 5.6), 0.15, 0.1, m_dark(), root, 6)
    box("Top", (2.2, 2.2, 0.35), (0, 0, 5.7), material=m_metal(), bev=0.07, parent=root, taper=0.85)
    cyl("Shaft", 0.14, 3.6, (0, 0, 3.6), material=m_dark(), verts=8, bev=0.01, parent=root)
    torus("DerrickRing", 1.2, 0.08, (0, 0, 2.5), material=team_glow(), seg=24, ring=5, parent=root)
    for sx in (-1, 1):
        sphere("Tank", 0.85, (sx * 2.6, 0.5, 1.3), team_paint(), subdiv=2, parent=root, scale=(1, 1, 1.1))
        cyl("Brace", 0.5, 0.2, (sx * 2.6, 0.5, 0.65), material=m_dark(), verts=10, bev=0.02, parent=root)
        rod("Pipe%d" % sx, (sx * 1.7, 0.5, 0.9), (sx * 1.0, 0.2, 1.1), 0.12, 0.12, m_dark(), root, 8)
    box("Crane", (0.15, 0.15, 3.0), (-1.2, -1.6, 2.0), material=m_metal(), bev=0.02, parent=root)
    box("CraneArm", (0.12, 2.4, 0.12), (-1.2, -0.5, 3.4), material=m_metal(), bev=0.02, parent=root)
    drill = empty("Spin_FastDrill", (0, 0, 5.4), root)
    cyl("Bit", 0.45, 1.8, (0, 0, -0.9), (180, 0, 0), m_metal(), verts=8, bev=0.0, parent=drill, radius_top=0.02)
    torus("BitRing", 0.34, 0.06, (0, 0, -0.35), material=m_dark(), seg=12, ring=4, parent=drill)
    torus("BitRing2", 0.22, 0.05, (0, 0, -0.9), material=m_dark(), seg=12, ring=4, parent=drill)
    lamp = empty("Bob_Lamp", (0, 0, 6.5), root)
    sphere("Lamp", 0.22, (0, 0, 0), team_glow(), subdiv=2, parent=lamp)
    return root


def build_capture_energy():
    """Nó de energia: bobina empilhada com orbe flutuante, anel giratório e três pilares com esferas."""
    root = empty("capture_energy")
    _capture_base(root)
    for i in range(6):
        r = 1.55 - i * 0.2
        cyl("Coil%d" % i, r, 0.42, (0, 0, 1.0 + i * 0.5), material=m_dark(), verts=14, bev=0.05, parent=root)
        torus("CoilGlow%d" % i, r + 0.02, 0.05, (0, 0, 1.2 + i * 0.5), material=team_glow(), seg=20, ring=4, parent=root)
    cyl("Neck", 0.28, 1.6, (0, 0, 4.6), material=m_metal(), verts=10, bev=0.03, parent=root, radius_top=0.2)
    for i in range(3):
        a = 2 * math.pi * i / 3
        x, y = math.cos(a) * 2.6, math.sin(a) * 2.6
        rod("Pylon%d" % i, (x, y, 0.6), (x * 0.9, y * 0.9, 4.2), 0.24, 0.12, m_dark(), root, 8)
        cyl("PylonBase%d" % i, 0.3, 0.5, (x, y, 0.85), material=team_paint(), verts=8, bev=0.03, parent=root)
        sphere("PylonOrb%d" % i, 0.2, (x * 0.9, y * 0.9, 4.45), team_glow(), subdiv=1, parent=root)
    orb = empty("Bob_Orb", (0, 0, 5.9), root)
    sphere("Orb", 0.7, (0, 0, 0), team_glow(), subdiv=2, parent=orb)
    torus("OrbRing", 1.0, 0.05, (0, 0, 0), (70, 0, 0), m_metal(), seg=20, ring=4, parent=orb)
    ring = empty("Spin_Ring", (0, 0, 4.7), root)
    torus("Halo", 1.5, 0.07, (0, 0, 0), (14, 0, 0), team_glow(), seg=26, ring=4, parent=ring)
    for sx in (-1, 1):
        box("Tick", (0.3, 0.14, 0.14), (sx * 1.5, 0, 0), material=m_metal(), bev=0.02, parent=ring)
    return root


def build_capture_control():
    """Ponto de controle: torre-farol com coroa giratória, bandeirola e luz."""
    root = empty("capture_control")
    _capture_base(root, 4.2)
    cyl("Plinth", 1.3, 1.2, (0, 0, 1.2), material=m_metal(), verts=8, bev=0.08, parent=root, radius_top=0.6)
    cyl("Mast", 0.38, 6.4, (0, 0, 4.6), material=m_dark(), verts=8, bev=0.03, parent=root, radius_top=0.22)
    for i in range(3):
        a = 2 * math.pi * i / 3 + 0.5
        x, y = math.cos(a) * 1.5, math.sin(a) * 1.5
        rod("Brace%d" % i, (x, y, 0.6), (x * 0.25, y * 0.25, 3.6), 0.14, 0.1, m_dark(), root, 6)
        box("Foot%d" % i, (0.9, 0.9, 0.3), (math.cos(a) * 2.7, math.sin(a) * 2.7, 0.65), (0, 0, math.degrees(a)),
            material=m_hazard(), bev=0.04, parent=root)
    torus("MastRing1", 0.7, 0.08, (0, 0, 2.3), material=team_glow(), seg=20, ring=4, parent=root)
    torus("MastRing2", 0.5, 0.07, (0, 0, 4.4), material=team_glow(), seg=20, ring=4, parent=root)
    box("Pennant", (1.5, 0.06, 1.0), (0.85, 0, 6.6), material=team_paint(), bev=0.0, parent=root, taper=0.7)
    box("PennantBar", (0.12, 0.12, 1.6), (0.06, 0, 6.5), material=m_metal(), bev=0.01, parent=root)
    crown = empty("Spin_Crown", (0, 0, 7.5), root)
    torus("CrownRing", 0.95, 0.07, (0, 0, 0), material=m_metal(), seg=22, ring=5, parent=crown)
    for i in range(4):
        a = 2 * math.pi * i / 4
        box("Fin%d" % i, (0.2, 0.2, 0.55), (math.cos(a) * 0.95, math.sin(a) * 0.95, 0.3), (0, 0, math.degrees(a)),
            material=team_glow(), bev=0.02, parent=crown)
    beacon = empty("Bob_Beacon", (0, 0, 8.7), root)
    sphere("Beacon", 0.5, (0, 0, 0), team_glow(), subdiv=2, parent=beacon)
    return root


def build_expansion_pad():
    """Plataforma de expansão ~14 m de diâmetro, fina, com marcações e anel do dono."""
    root = empty("expansion_pad")
    cyl("Slab", 7.0, 0.3, (0, 0, 0.15), material=m_dark(), verts=36, bev=0.06, parent=root)
    cyl("Plate", 6.2, 0.1, (0, 0, 0.33), material=m_metal(), verts=36, bev=0.02, parent=root)
    torus("OwnerRing", 6.6, 0.1, (0, 0, 0.37), material=team_glow(), seg=56, ring=5, parent=root)
    torus("MidRing", 4.2, 0.05, (0, 0, 0.38), material=m_dark(), seg=44, ring=4, parent=root)
    torus("CoreRing", 1.7, 0.07, (0, 0, 0.39), material=team_glow(), seg=32, ring=4, parent=root)
    for i in range(8):
        a = 2 * math.pi * i / 8
        box("Chevron%d" % i, (1.6, 0.4, 0.06), (math.cos(a) * 5.4, math.sin(a) * 5.4, 0.38), (0, 0, math.degrees(a) + 90),
            material=m_hazard(), bev=0.01, parent=root)
    for i in range(4):
        a = 2 * math.pi * i / 4 + math.pi / 4
        box("Bracket%d" % i, (1.0, 1.0, 0.22), (math.cos(a) * 7.0, math.sin(a) * 7.0, 0.22), (0, 0, math.degrees(a)),
            material=m_dark(), bev=0.05, parent=root)
        box("BracketGlow%d" % i, (0.5, 0.12, 0.06), (math.cos(a) * 6.5, math.sin(a) * 6.5, 0.36), (0, 0, math.degrees(a) + 90),
            material=team_glow(), bev=0.0, parent=root)
    box("MarkX", (0.2, 2.6, 0.05), (0, 0, 0.4), material=m_metal(), bev=0.0, parent=root)
    box("MarkY", (2.6, 0.2, 0.05), (0, 0, 0.4), material=m_metal(), bev=0.0, parent=root)
    return root


# ---------------------------------------------------------------- catálogo

ASSETS = [
    # id, função, ângulo de suavização (graus; baixo = facetado), normais ponderadas
    ("rock_small_a", lambda: build_rock_small("a"), 4.0, False),
    ("rock_small_b", lambda: build_rock_small("b"), 4.0, False),
    ("rock_large_a", lambda: build_rock_large("a"), 4.0, False),
    ("rock_large_b", lambda: build_rock_large("b"), 4.0, False),
    ("cliff_a", build_cliff, 4.0, False),
    ("crystal_a", lambda: build_crystal("a"), 4.0, False),
    ("crystal_b", lambda: build_crystal("b"), 4.0, False),
    ("wreck_a", build_wreck_a, 35.0, True),
    ("wreck_b", build_wreck_b, 35.0, True),
    ("plant_a", lambda: build_plant("a"), 35.0, True),
    ("plant_b", lambda: build_plant("b"), 35.0, True),
    ("spire_a", build_spire, 4.0, False),
    ("debris_a", build_debris, 35.0, True),
    ("supply_crate", build_crate, 35.0, True),
    ("capture_supply", build_capture_supply, 35.0, True),
    ("capture_energy", build_capture_energy, 35.0, True),
    ("capture_control", build_capture_control, 35.0, True),
    ("expansion_pad", build_expansion_pad, 35.0, True),
]


def build_all(only=None):
    for asset_id, fn, ang, wn in ASSETS:
        if only and asset_id not in only:
            continue
        reset_scene()
        root = fn()
        finalize(root, smooth_angle=ang, weighted=wn)
        tris = count_tris(root)
        path = os.path.join(MODELS_DIR, OUT_DIR, asset_id + ".glb")
        export_glb(root, path)
        print("[OK] %-18s %6d tris -> %s" % (asset_id, tris, os.path.relpath(path, PROJECT_ROOT)))


# ---------------------------------------------------------------- folha de contato

def contact_sheet():
    """Renderiza todos os props numa cena (vista 3/4 de cima, como a câmera RTS) em docs/art/props_sheet.png."""
    reset_scene()
    layout = [
        # (id, x, y) em metros
        ("rock_small_a", -34, 22), ("rock_small_b", -24, 22), ("rock_large_a", -10, 22), ("rock_large_b", 6, 22),
        ("crystal_a", 18, 22), ("crystal_b", 26, 22), ("spire_a", 36, 22),
        ("wreck_a", -34, 6), ("wreck_b", -24, 6), ("debris_a", -14, 6), ("plant_a", -5, 6), ("plant_b", 3, 6),
        ("supply_crate", 12, 6), ("cliff_a", 32, 6),
        ("capture_supply", -30, -12), ("capture_energy", -18, -12), ("capture_control", -6, -12),
        ("expansion_pad", 14, -12),
    ]
    lookup = {a[0]: a for a in ASSETS}
    for asset_id, x, y in layout:
        _, fn, ang, wn = lookup[asset_id]
        root = fn()
        finalize(root, smooth_angle=ang, weighted=wn)
        root.location = (x, y, 0)
    # chão
    bpy.ops.mesh.primitive_plane_add(size=240, location=(0, 0, -0.02))
    ground = bpy.context.active_object
    gm = mat("GroundSheet", (0.40, 0.31, 0.24), 0.0, 0.95)
    ground.data.materials.append(gm)
    # luz e câmera
    sun_data = bpy.data.lights.new("Sun", "SUN")
    sun_data.energy = 4.0
    sun = bpy.data.objects.new("Sun", sun_data)
    bpy.context.scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(52), math.radians(8), math.radians(-35))
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.35, 0.40, 0.48, 1.0)
    bg.inputs[1].default_value = 0.9
    bpy.context.scene.world = world
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 98
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.scene.collection.objects.link(cam)
    tilt = math.radians(38)  # 0 = olhando reto para baixo; elevação ~52 graus
    tx, ty = 6.0, 6.0
    dist = 90.0
    cam.location = (tx, ty - dist * math.sin(tilt), dist * math.cos(tilt))
    cam.rotation_euler = (tilt, 0, 0)
    bpy.context.scene.camera = cam
    scn = bpy.context.scene
    scn.render.resolution_x = 2000
    scn.render.resolution_y = 1100
    scn.render.filepath = SHEET_PATH
    scn.render.image_settings.file_format = "PNG"
    os.makedirs(os.path.dirname(SHEET_PATH), exist_ok=True)
    engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
    done = False
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT", "BLENDER_WORKBENCH"):
        if eng not in engines:
            continue
        try:
            scn.render.engine = eng
            if "EEVEE" in eng:
                try:
                    scn.eevee.taa_render_samples = 24
                except Exception:
                    pass
            else:
                scn.display.shading.light = "STUDIO"
                scn.display.shading.color_type = "MATERIAL"
            bpy.ops.render.render(write_still=True)
            done = True
            break
        except Exception as ex:  # noqa
            print("[sheet] falha com", eng, ex)
    print("[OK] folha de contato:" if done else "[ERRO] sem render:", SHEET_PATH)


if __name__ == "__main__":
    a = args()
    only = C.only_filter()
    if "--sheet-only" not in a:
        build_all(only)
    if "--no-sheet" not in a and not only:
        contact_sheet()
