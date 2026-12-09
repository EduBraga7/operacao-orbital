"""
Biblioteca comum para gerar os modelos do Operação Orbital no Blender (modo background).

Uso típico (um script por facção):
    blender --background --factory-startup --python tools/blender/build_cet.py -- --only cet_riflemen

Convenções (ver docs/ARCHITECTURE.md §Arte):
  * Unidades em METROS. Z para cima. Origem do objeto-raiz no chão (z = 0), centrado em XY.
  * FRENTE do modelo = -Y no Blender  (vira +Z no Godot, que é o MODEL_FRONT usado pelo jogo).
  * Materiais "TeamPaint" (albedo) e "TeamGlow" (emissivo) recebem a cor do jogador no jogo.
    Use team_paint() / team_glow(). Demais materiais: paleta da facção (pal(faction, key)).
  * Objetos/vazios com nome "Turret" (veículos) e "Head" (torretas) viram pivôs que o jogo gira.
    O pivô deve ficar no eixo de rotação; filhos (canhão) parentados a ele.
  * Peças de upgrade: nomes começando com "T2_" / "T3_" (o jogo esconde até o tier/nível).
  * Estilo: hard-surface estilizado — chanfros (bevel), placas, frisos emissivos, silhueta forte.
    Orçamento: infantaria <= 1.5k tris, veículos <= 4k, aeronaves <= 4k, prédios <= 8k, base <= 14k.
"""
import bpy
import bmesh
import math
import os
import sys
from mathutils import Vector, Euler

PROJECT_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MODELS_DIR = os.path.join(PROJECT_ROOT, "assets", "models")

# ---------------------------------------------------------------- paletas
PALETTES = {
    # CET: militar pragmático — aço oliva/cinza, detalhes amarelo-alerta
    # (valores LINEARES = sRGB dos fallbacks em ModelKit.gd convertidos; oliva 0.34/0.39/0.27 sRGB)
    "cet": {
        "hull": (0.094, 0.127, 0.060), "hull_dark": (0.022, 0.027, 0.019), "metal": (0.32, 0.34, 0.37),
        "accent": (0.89, 0.45, 0.017), "glass": (0.12, 0.30, 0.42), "rubber": (0.006, 0.006, 0.006),
        "glow": (0.45, 0.85, 1.0),
    },
    # CX: alienígena xenotécnico — violeta escuro, cerâmica perolada, cristais magenta/teal
    "cx": {
        "hull": (0.20, 0.13, 0.30), "hull_dark": (0.09, 0.06, 0.14), "metal": (0.62, 0.58, 0.70),
        "accent": (0.85, 0.80, 0.92), "glass": (0.55, 0.10, 0.60), "rubber": (0.05, 0.03, 0.07),
        "glow": (0.95, 0.30, 1.0),
    },
    # VS: sintético — cerâmica branca/cinza, juntas grafite, luzes douradas/verdes
    "vs": {
        "hull": (0.80, 0.80, 0.78), "hull_dark": (0.20, 0.21, 0.23), "metal": (0.40, 0.42, 0.45),
        "accent": (0.90, 0.68, 0.22), "glass": (0.10, 0.45, 0.35), "rubber": (0.05, 0.05, 0.06),
        "glow": (0.40, 1.0, 0.60),
    },
    "props": {
        "rock": (0.42, 0.33, 0.27), "rock_dark": (0.25, 0.20, 0.17), "metal": (0.45, 0.45, 0.47),
        "crystal": (0.30, 0.85, 1.0), "wood": (0.35, 0.24, 0.15), "hull": (0.35, 0.36, 0.38),
        "hull_dark": (0.15, 0.15, 0.17), "accent": (0.90, 0.60, 0.15), "glow": (1.0, 0.75, 0.3),
    },
}

_MAT_CACHE = {}


def args():
    """Argumentos após '--' na linha de comando do Blender."""
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MAT_CACHE.clear()
    scn = bpy.context.scene
    scn.unit_settings.system = "METRIC"
    scn.unit_settings.scale_length = 1.0


def _principled(m):
    return next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def _set_input(node, names, value):
    for nm in names:
        if nm in node.inputs:
            node.inputs[nm].default_value = value
            return True
    return False


def mat(name, color, metallic=0.4, roughness=0.5, emission=None, strength=0.0):
    """Material PBR simples (cacheado por nome). color/emission = (r,g,b) lineares 0..1."""
    if name in _MAT_CACHE:
        return _MAT_CACHE[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = _principled(m)
    _set_input(bsdf, ["Base Color"], (*color, 1.0))
    _set_input(bsdf, ["Metallic"], metallic)
    _set_input(bsdf, ["Roughness"], roughness)
    if emission is not None and strength > 0.0:
        _set_input(bsdf, ["Emission Color", "Emission"], (*emission, 1.0))
        _set_input(bsdf, ["Emission Strength"], strength)
    m.diffuse_color = (*color, 1.0)
    _MAT_CACHE[name] = m
    return m


def pal(faction, key, metallic=None, roughness=None, emissive=False, strength=2.0):
    """Material da paleta da facção. Ex.: pal("cet", "hull"), pal("cx", "glow", emissive=True)."""
    c = PALETTES[faction][key]
    defaults = {
        "hull": (0.35, 0.55), "hull_dark": (0.4, 0.6), "metal": (0.75, 0.38), "accent": (0.3, 0.45),
        "glass": (0.1, 0.08), "rubber": (0.0, 0.9), "glow": (0.0, 0.3), "rock": (0.0, 0.9),
        "rock_dark": (0.0, 0.95), "crystal": (0.1, 0.1), "wood": (0.0, 0.8),
    }
    dm, dr = defaults.get(key, (0.4, 0.5))
    metallic = dm if metallic is None else metallic
    roughness = dr if roughness is None else roughness
    nm = "%s_%s%s" % (faction, key, "_E" if emissive else "")
    if emissive:
        return mat(nm, c, metallic, roughness, emission=c, strength=strength)
    return mat(nm, c, metallic, roughness)


def team_paint():
    """Pintura na cor do jogador (albedo). Base clara para o tint ficar bonito."""
    return mat("TeamPaint", (0.75, 0.75, 0.75), 0.45, 0.4)


def team_glow():
    """Frisos/luzes na cor do jogador (emissivo)."""
    return mat("TeamGlow", (1.0, 1.0, 1.0), 0.0, 0.3, emission=(1.0, 1.0, 1.0), strength=3.0)


# ---------------------------------------------------------------- objetos

def _link(obj):
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _mesh_obj(name, bm, material=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    _link(obj)
    if material is not None:
        obj.data.materials.append(material)
    return obj


def _place(obj, loc, rot, parent):
    obj.location = Vector(loc)
    obj.rotation_euler = Euler([math.radians(a) for a in rot])
    if parent is not None:
        obj.parent = parent
    return obj


def bevel(obj, width=0.04, segments=2, angle=35.0):
    if width <= 0:
        return obj
    md = obj.modifiers.new("Bevel", "BEVEL")
    md.width = width
    md.segments = segments
    md.limit_method = "ANGLE"
    md.angle_limit = math.radians(angle)
    md.harden_normals = False
    return obj


def box(name, size, loc=(0, 0, 0), rot=(0, 0, 0), material=None, bev=0.05, seg=2, parent=None, taper=1.0):
    """Caixa com tamanho (x, y, z) centrada em loc. taper<1 afunila o topo (cunha/trapézio)."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
        if taper != 1.0 and v.co.z > 0:
            v.co.x *= taper
            v.co.y *= taper
    obj = _mesh_obj(name, bm, material)
    bevel(obj, min(bev, min(size) * 0.45), seg)
    return _place(obj, loc, rot, parent)


def cyl(name, radius, depth, loc=(0, 0, 0), rot=(0, 0, 0), material=None, verts=16, bev=0.03, seg=2, parent=None, radius_top=None):
    """Cilindro (eixo Z) centrado em loc. radius_top para cone truncado."""
    bm = bmesh.new()
    r2 = radius if radius_top is None else radius_top
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=radius, radius2=r2, depth=depth)
    obj = _mesh_obj(name, bm, material)
    bevel(obj, min(bev, radius * 0.3, depth * 0.3), seg)
    return _place(obj, loc, rot, parent)


def sphere(name, radius, loc=(0, 0, 0), material=None, subdiv=2, parent=None, scale=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius)
    obj = _mesh_obj(name, bm, material)
    obj.scale = Vector(scale)
    return _place(obj, loc, (0, 0, 0), parent)


def torus(name, major, minor, loc=(0, 0, 0), rot=(0, 0, 0), material=None, seg=24, ring=8, parent=None):
    bm = bmesh.new()
    for i in range(seg):
        a = 2 * math.pi * i / seg
        for j in range(ring):
            b = 2 * math.pi * j / ring
            x = (major + minor * math.cos(b)) * math.cos(a)
            y = (major + minor * math.cos(b)) * math.sin(a)
            z = minor * math.sin(b)
            bm.verts.new((x, y, z))
    bm.verts.ensure_lookup_table()
    for i in range(seg):
        for j in range(ring):
            a = i * ring + j
            b = ((i + 1) % seg) * ring + j
            c = ((i + 1) % seg) * ring + (j + 1) % ring
            d = i * ring + (j + 1) % ring
            bm.faces.new((bm.verts[a], bm.verts[b], bm.verts[c], bm.verts[d]))
    obj = _mesh_obj(name, bm, material)
    return _place(obj, loc, rot, parent)


def prism(name, points_xy, height, loc=(0, 0, 0), rot=(0, 0, 0), material=None, bev=0.04, seg=2, parent=None):
    """Extrusão vertical de um polígono (lista de (x,y) no sentido anti-horário), base em z=0 local."""
    bm = bmesh.new()
    bottom = [bm.verts.new((x, y, 0.0)) for (x, y) in points_xy]
    top = [bm.verts.new((x, y, height)) for (x, y) in points_xy]
    n = len(points_xy)
    bm.faces.new(list(reversed(bottom)))
    bm.faces.new(top)
    for i in range(n):
        bm.faces.new((bottom[i], bottom[(i + 1) % n], top[(i + 1) % n], top[i]))
    obj = _mesh_obj(name, bm, material)
    bevel(obj, bev, seg)
    return _place(obj, loc, rot, parent)


def empty(name, loc=(0, 0, 0), parent=None):
    """Vazio usado como pivô (ex.: "Turret", "Head") ou raiz."""
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_size = 0.5
    _link(obj)
    return _place(obj, loc, (0, 0, 0), parent)


def mirror_x(obj, name=None):
    """Duplica o objeto espelhado no eixo X (lado esquerdo/direito)."""
    dup = obj.copy()
    dup.data = obj.data.copy()
    dup.name = name or (obj.name + "_R")
    _link(dup)
    dup.location.x = -obj.location.x
    dup.rotation_euler.y = -obj.rotation_euler.y
    dup.rotation_euler.z = -obj.rotation_euler.z
    dup.scale.x = obj.scale.x
    # espelha a malha
    for v in dup.data.vertices:
        v.co.x = -v.co.x
    dup.data.flip_normals()
    dup.parent = obj.parent
    return dup


# ---------------------------------------------------------------- finalização / exportação

def _all_children(obj):
    out = [obj]
    for c in obj.children:
        out.extend(_all_children(c))
    return out


def finalize(root, smooth_angle=35.0, weighted=True):
    """Suavização por ângulo + normais ponderadas em todas as malhas da hierarquia."""
    for o in _all_children(root):
        if o.type != "MESH":
            continue
        for p in o.data.polygons:
            p.use_smooth = True
        # arestas "afiadas" por ângulo (Blender 4.1+: sem auto smooth)
        try:
            bpy.context.view_layer.objects.active = o
            for s in bpy.context.selected_objects:
                s.select_set(False)
            o.select_set(True)
            bpy.ops.object.shade_smooth_by_angle(angle=math.radians(smooth_angle))
        except Exception:
            pass
        if weighted and not any(m.type == "WEIGHTED_NORMAL" for m in o.modifiers):
            wn = o.modifiers.new("WeightedNormal", "WEIGHTED_NORMAL")
            wn.keep_sharp = True


def count_tris(root):
    deps = bpy.context.evaluated_depsgraph_get()
    total = 0
    for o in _all_children(root):
        if o.type != "MESH":
            continue
        ev = o.evaluated_get(deps)
        me = ev.to_mesh()
        me.calc_loop_triangles()
        total += len(me.loop_triangles)
        ev.to_mesh_clear()
    return total


def export_glb(root, path):
    """Exporta a hierarquia de `root` como GLB (aplica modificadores, Y-up)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in _all_children(root):
        o.select_set(True)
    bpy.context.view_layer.objects.active = root
    kwargs = dict(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    try:
        bpy.ops.export_scene.gltf(**kwargs, export_materials="EXPORT", export_animations=False)
    except TypeError:
        bpy.ops.export_scene.gltf(**kwargs)
    return path


def build(asset_id, faction_dir, fn, only=None):
    """Reseta a cena, chama fn() -> objeto raiz, finaliza e exporta para assets/models/<faction_dir>/<asset_id>.glb."""
    if only and asset_id not in only:
        return None
    reset_scene()
    root = fn()
    finalize(root)
    tris = count_tris(root)
    path = os.path.join(MODELS_DIR, faction_dir, asset_id + ".glb")
    export_glb(root, path)
    print("[OK] %-28s %6d tris -> %s" % (asset_id, tris, os.path.relpath(path, PROJECT_ROOT)))
    return path


def only_filter():
    """Lê '--only a,b,c' dos argumentos (filtra quais assets gerar)."""
    a = args()
    if "--only" in a:
        i = a.index("--only")
        if i + 1 < len(a):
            return set(a[i + 1].split(","))
    return None
