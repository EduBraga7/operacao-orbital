"""
Limpeza, separacao de cabeca da torreta, modulos T2/T3/Spin/Bob, modelagem hard-surface
chunky (garage/hangar/pad) e exportacao GLB das 9 estruturas da CET.

Uso:
    blender --background --factory-startup --python tools/blender/ai_cleanup_cet_buildings.py
    blender --background --factory-startup --python tools/blender/ai_cleanup_cet_buildings.py -- --only cet_hub,cet_turret
"""
import os
import sys
import math
import bpy
import bmesh
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

import common

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(line_buffering=True)

RAW_DIR = r"C:\Users\du-xb\.gemini\antigravity\brain\da4b10a0-7edf-4131-88f3-7bd9718e3b24\scratch\raw_bldg"
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "cet")
BLEND_DIR = os.path.join(SCRIPT_DIR, "ai")
SHEET_OUT = os.path.join(PROJECT_ROOT, "docs", "art", "concepts", "cet_buildings_v2_blender.png")

BLDG_SPECS = {
    "cet_hub": {
        "source": "hunyuan",
        "seed": 777,
        "rot_z_deg": 0.0,
        "target_xy": 13.6,
        "body_tris": 6800,
    },
    "cet_supply": {
        "source": "hunyuan",
        "seed": 777,
        "rot_z_deg": 0.0,
        "target_xy": 6.6,
        "body_tris": 4000,
    },
    "cet_power": {
        "source": "hunyuan",
        "seed": 777,
        "rot_z_deg": 0.0,
        "target_xy": 6.4,
        "body_tris": 3800,
    },
    "cet_barracks": {
        "source": "hunyuan",
        "seed": 777,
        "rot_z_deg": 0.0,
        "target_xy": 6.6,
        "body_tris": 4000,
    },
    "cet_armory": {
        "source": "hunyuan",
        "seed": 777,
        "rot_z_deg": 0.0,
        "target_xy": 6.6,
        "body_tris": 4000,
    },
    "cet_turret": {
        "source": "hunyuan_turret",
        "seed": 777,
        "rot_z_deg": 0.0,
        "target_xy": 3.0,
        "deck_z": 1.02,
        "body_tris": 1600,
        "head_tris": 1200,
    },
    "cet_garage": {
        "source": "blender",
    },
    "cet_hangar": {
        "source": "blender",
    },
    "cet_pad": {
        "source": "blender",
    },
}


def bbox_world(objs):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            wc = o.matrix_world @ Vector(c)
            mn.x = min(mn.x, wc.x); mn.y = min(mn.y, wc.y); mn.z = min(mn.z, wc.z)
            mx.x = max(mx.x, wc.x); mx.y = max(mx.y, wc.y); mx.z = max(mx.z, wc.z)
    return mn, mx


def apply_all_transforms(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def decimate_object(obj, target_tris):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj

    cur_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if cur_tris > 40000:
        m_pre = obj.modifiers.new("DecimatePre", "DECIMATE")
        m_pre.decimate_type = "COLLAPSE"
        m_pre.ratio = 40000.0 / float(cur_tris)
        m_pre.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m_pre.name)

    m_plan = obj.modifiers.new("DecimatePlanar", "DECIMATE")
    m_plan.decimate_type = "DISSOLVE"
    m_plan.angle_limit = math.radians(4.0)
    bpy.ops.object.modifier_apply(modifier=m_plan.name)

    mid_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    if mid_tris > target_tris:
        ratio = max(0.005, float(target_tris) / float(mid_tris))
        m_col = obj.modifiers.new("DecimateCollapse", "DECIMATE")
        m_col.decimate_type = "COLLAPSE"
        m_col.ratio = ratio
        m_col.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m_col.name)

    obj.data.validate(clean_customdata=False)
    after_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    print(f"  [decimate] {obj.name}: {cur_tris} -> {after_tris} tris (target {target_tris})")


def setup_palette_slots(obj):
    mat_hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)      # 0
    mat_dark = common.pal("cet", "hull_dark", metallic=0.30, roughness=0.68) # 1
    mat_metal = common.pal("cet", "metal", metallic=0.80, roughness=0.35)    # 2
    mat_paint = common.team_paint()                                          # 3
    mat_glass = common.pal("cet", "glass", metallic=0.15, roughness=0.12)    # 4
    mat_acc = common.pal("cet", "accent", metallic=0.25, roughness=0.45)     # 5
    mat_glow = common.pal("cet", "glow", metallic=0.0, roughness=0.25, emissive=True, strength=2.6)  # 6
    obj.data.materials.clear()
    for m in (mat_hull, mat_dark, mat_metal, mat_paint, mat_glass, mat_acc, mat_glow):
        obj.data.materials.append(m)


def import_clean_raw(uid, spec):
    common.reset_scene()
    common._MAT_CACHE.clear()
    in_glb = os.path.join(RAW_DIR, f"{uid}_s{spec['seed']}.glb")
    bpy.ops.import_scene.gltf(filepath=in_glb)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert meshes, f"No mesh in {in_glb}"
    if len(meshes) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active or meshes[0]
    obj.name = "Body"
    for o in list(bpy.data.objects):
        if o != obj:
            bpy.data.objects.remove(o, do_unlink=True)
    obj.parent = None
    apply_all_transforms(obj)

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.faces.ensure_lookup_table()
    visited = set()
    islands = []
    for f in bm.faces:
        if f.index in visited:
            continue
        st = [f]
        comp = []
        visited.add(f.index)
        while st:
            cur = st.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in visited:
                        visited.add(nf.index)
                        st.append(nf)
        islands.append(comp)
    if len(islands) > 1:
        islands.sort(key=len, reverse=True)
        to_del = [f for cp in islands[1:] if len(cp) < max(50, int(len(islands[0]) * 0.01)) for f in cp]
        if to_del:
            bmesh.ops.delete(bm, geom=to_del, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.validate(clean_customdata=False)
    obj.data.update()

    if abs(spec["rot_z_deg"]) > 0.01:
        obj.rotation_euler = (0.0, 0.0, math.radians(spec["rot_z_deg"]))
        apply_all_transforms(obj)

    mn, mx = bbox_world([obj])
    dims = mx - mn
    max_xy = max(dims.x, dims.y)
    s = spec["target_xy"] / max_xy
    obj.scale = (s, s, s)
    apply_all_transforms(obj)

    mn, mx = bbox_world([obj])
    dims = mx - mn
    cx = (mn.x + mx.x) * 0.5
    cy = (mn.y + mx.y) * 0.5
    obj.location = (-cx, -cy, -mn.z)
    apply_all_transforms(obj)

    mn, mx = bbox_world([obj])
    dims = mx - mn
    print(f"[{uid}] scaled dims=({dims.x:.2f}, {dims.y:.2f}, {dims.z:.2f}) min={tuple(round(x,2) for x in mn)} max={tuple(round(x,2) for x in mx)}")
    return obj, mn, mx, dims


def local_z_at(obj, x, y, radius=0.8):
    pts = [v.co.z for v in obj.data.vertices if math.hypot(v.co.x - x, v.co.y - y) <= radius]
    if pts:
        return max(pts)
    return max(v.co.z for v in obj.data.vertices)


def assign_building_materials(uid, obj, mn, mx, dims):
    setup_palette_slots(obj)
    half_x = max(abs(mn.x), abs(mx.x))
    half_y = max(abs(mn.y), abs(mx.y))
    h = dims.z

    total_area = 0.0
    paint_area = 0.0

    for p in obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0

        if uid == "cet_hub":
            # Heavy concrete foundation & dark lower outer wall base / entry gate
            if c.z < 0.14 * h:
                mi = 1
            elif c.y < -0.26 * half_y and abs(c.x) < 0.25 * half_x and c.z < 0.34 * h:
                mi = 1 if c.z > 0.12 * h else 2
            # Armored front visor window
            elif n.y < -0.45 and abs(c.x) < 0.26 * half_x and (-0.42 * half_y) < c.y < (-0.12 * half_y) and 0.36 * h < c.z < 0.54 * h:
                mi = 4
            # Corner bunker turret caps, wall tops & upper citadel armor plates in TeamPaint
            elif (
                (n.z > 0.55 and c.z > 0.64 * h and abs(c.x) < 0.36 * half_x and abs(c.y) < 0.36 * half_y)
                or (n.z > 0.45 and abs(c.x) > 0.40 * half_x and abs(c.y) > 0.36 * half_y and 0.28 * h < c.z < 0.52 * h)
                or (n.z > 0.60 and 0.28 * h < c.z < 0.46 * h and (abs(c.x) > 0.48 * half_x or abs(c.y) > 0.48 * half_y))
            ):
                mi = 3
            # Top comm masts metallic
            elif c.z > 0.85 * h:
                mi = 2

        elif uid == "cet_supply":
            if c.z < 0.16 * h:
                mi = 1
            # Front roll-up door + bay dock
            elif c.y < -0.52 * half_y and abs(c.x) < 0.38 * half_x and c.z < 0.42 * h:
                mi = 1 if c.z > 0.15 * h else 2
            # Three vertical silos in rear (+Y) metallic/steel
            elif c.y > 0.08 * half_y and c.z > 0.46 * h:
                mi = 2 if (c.z < 0.74 * h or c.z > 0.83 * h) else 3
            # Warehouse roof TeamPaint strips
            elif n.z > 0.62 and c.y < 0.08 * half_y and 0.48 * h < c.z < 0.64 * h and abs(c.x) < 0.68 * half_x:
                mi = 3

        elif uid == "cet_power":
            if c.z < 0.15 * h:
                mi = 1
            # Side cooling exhaust stacks
            elif abs(c.x) > 0.48 * half_x and c.z > 0.32 * h:
                mi = 2 if c.z > 0.62 * h else 1
            # Glowing central reactor core cavity inside top opening
            elif c.z > 0.60 * h and math.hypot(c.x, c.y) < 0.30 * half_x:
                mi = 6
            # TeamPaint collar around central drum
            elif 0.38 * h < c.z < 0.85 * h and math.hypot(c.x, c.y) < 0.58 * half_x and abs(n.z) < 0.72:
                mi = 3

        elif uid == "cet_barracks":
            if c.z < 0.16 * h:
                mi = 1
            # Front blast door
            elif c.y < -0.55 * half_y and abs(c.x) < 0.32 * half_x and c.z < 0.58 * h:
                mi = 1 if n.y < -0.4 else 2
            # Observation windows
            elif n.y < -0.40 and 0.28 * half_x < abs(c.x) < 0.62 * half_x and 0.46 * h < c.z < 0.68 * h and c.y < -0.25 * half_y:
                mi = 4
            # Sloped upper roof panels in TeamPaint
            elif n.z > 0.68 and c.z > 0.80 * h and abs(c.x) < 0.68 * half_x and abs(c.y) < 0.62 * half_y:
                mi = 3

        elif uid == "cet_armory":
            if c.z < 0.15 * h:
                mi = 1
            # Front recessed blast door
            elif c.y < -0.55 * half_y and abs(c.x) < 0.30 * half_x and c.z < 0.52 * h:
                mi = 1
            # Side generator ribs metallic
            elif abs(c.x) > 0.58 * half_x and 0.20 * h < c.z < 0.52 * h:
                mi = 2
            # Central armored dome TeamPaint collar + side pod roofs
            elif (
                (0.50 * h < c.z < 0.88 * h and math.hypot(c.x, c.y) < 0.65 * half_x and n.z > 0.30)
                or (n.z > 0.55 and abs(c.x) > 0.48 * half_x and 0.34 * h < c.z < 0.64 * h)
            ):
                mi = 3

        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    pct = (paint_area / max(total_area, 1e-6)) * 100.0
    print(f"  [materials] {uid} TeamPaint: {pct:.2f}%")


def add_building_modules(uid, root, body_obj, mn, mx, dims):
    hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)
    dark = common.pal("cet", "hull_dark", metallic=0.30, roughness=0.68)
    metal = common.pal("cet", "metal", metallic=0.80, roughness=0.35)
    acc = common.pal("cet", "accent", metallic=0.25, roughness=0.45)
    paint = common.team_paint()
    tglow = common.team_glow()
    glow = common.pal("cet", "glow", metallic=0.0, roughness=0.25, emissive=True, strength=2.6)

    half_x = max(abs(mn.x), abs(mx.x))
    half_y = max(abs(mn.y), abs(mx.y))

    # Ground/front TeamGlow trim bar for readability
    if uid == "cet_hub":
        common.torus("HubBaseGlow", 6.65, 0.07, loc=(0, 0, 0.25), material=tglow, seg=8, ring=4, parent=root)
        # Spin_Radar on top center
        z_top = local_z_at(body_obj, 0.0, 0.0, radius=1.2)
        rad = common.empty("Spin_Radar", (0.0, 0.0, z_top - 0.1), parent=root)
        common.cyl("RadarMast", 0.14, 0.7, loc=(0, 0, 0.35), material=metal, verts=8, bev=0.01, seg=1, parent=rad)
        common.box("RadarBar", (2.6, 0.38, 0.14), loc=(0, 0, 0.75), material=metal, bev=0.02, seg=1, parent=rad)
        common.box("RadarTip", (0.35, 0.35, 0.26), loc=(1.1, 0, 0.85), material=acc, bev=0.02, seg=1, parent=rad)

        # T2_Towers: reinforced side defense towers
        t2 = common.empty("T2_Towers", (0.0, 0.0, 0.0), parent=root)
        for sx in (-1.0, 1.0):
            zh = local_z_at(body_obj, sx * 3.8, -0.3, radius=1.0)
            common.box("T2_Tower" + ("R" if sx > 0 else "L"), (1.5, 1.5, 1.8), loc=(sx * 3.8, -0.3, max(2.2, zh - 0.3)), material=hull, bev=0.08, seg=1, parent=t2, taper=0.82)
            common.box("T2_Cap" + ("R" if sx > 0 else "L"), (1.35, 1.35, 0.24), loc=(sx * 3.8, -0.3, max(2.2, zh - 0.3) + 0.98), material=paint, bev=0.04, seg=1, parent=t2)
            common.box("T2_Glow" + ("R" if sx > 0 else "L"), (1.1, 0.08, 0.08), loc=(sx * 3.8, -0.3 - 0.72, max(2.2, zh - 0.3) + 0.55), material=tglow, bev=0.0, seg=1, parent=t2)

        # T3_Arsenal: heavy missile pods & sensor mast on upper citadel
        t3 = common.empty("T3_Arsenal", (0.0, 0.0, z_top - 0.35), parent=root)
        common.cyl("T3_Mast", 0.14, 3.2, loc=(1.4, 0.6, 1.5), material=metal, verts=8, bev=0.01, seg=1, parent=t3)
        common.box("T3_Cross", (1.2, 0.12, 0.12), loc=(1.4, 0.6, 2.7), material=acc, bev=0.01, seg=1, parent=t3)
        for sx in (-1.0, 1.0):
            common.box("T3_Pod" + ("R" if sx > 0 else "L"), (1.1, 0.9, 0.55), loc=(sx * 1.45, -0.5, 0.3), rot=(-25, 0, 0), material=dark, bev=0.05, seg=1, parent=t3)
            for k in (-0.32, 0.0, 0.32):
                common.cyl(f"T3_Tube_{sx}_{k}", 0.10, 0.7, loc=(sx * 1.45 + k, -0.82, 0.48), rot=(65, 0, 0), material=metal, verts=8, bev=0.01, seg=1, parent=t3)

    elif uid == "cet_supply":
        common.box("FrontGlow", (2.4, 0.08, 0.07), loc=(0, -half_y * 0.92, 0.35), material=tglow, bev=0.0, seg=1, parent=root)
        z_roof = local_z_at(body_obj, 0.0, -0.8, radius=1.2)
        t2 = common.empty("T2_Beacon", (0.0, -0.8, z_roof - 0.12), parent=root)
        common.cyl("T2_Base", 0.58, 0.36, loc=(0, 0, 0.18), material=paint, verts=10, bev=0.04, seg=1, parent=t2)
        common.torus("T2_Ring", 0.60, 0.05, loc=(0, 0, 0.22), material=tglow, seg=14, ring=4, parent=t2)
        common.cyl("T2_Antenna", 0.09, 1.1, loc=(0, 0, 0.8), material=metal, verts=8, bev=0.01, seg=1, parent=t2)

    elif uid == "cet_power":
        common.torus("BaseGlow", half_x * 0.92, 0.06, loc=(0, 0, 0.22), material=tglow, seg=16, ring=4, parent=root)
        z_top = local_z_at(body_obj, 0.0, 0.0, radius=1.0)
        core = common.empty("Bob_Core", (0.0, 0.0, z_top + 0.35), parent=root)
        common.sphere("CoreOrb", 0.68, loc=(0, 0, 0), material=glow, subdiv=2, parent=core)
        ring = common.empty("Spin_Ring", (0.0, 0.0, z_top + 0.35), parent=root)
        common.torus("EnergyRing", 1.22, 0.07, loc=(0, 0, 0), material=tglow, seg=20, ring=4, parent=ring)
        common.box("RingNode", (0.28, 0.28, 0.14), loc=(1.22, 0, 0), material=acc, bev=0.02, seg=1, parent=ring)
        z_back = local_z_at(body_obj, 0.0, 1.6, radius=0.9)
        t2 = common.empty("T2_Stack", (0.0, 1.6, max(1.8, z_back - 0.25)), parent=root)
        common.cyl("T2_Pipe", 0.45, 1.5, loc=(0, 0, 0.75), material=metal, verts=10, bev=0.04, seg=1, parent=t2)
        common.cyl("T2_Cap", 0.49, 0.16, loc=(0, 0, 1.5), material=acc, verts=10, bev=0.02, seg=1, parent=t2)

    elif uid == "cet_barracks":
        common.box("FrontGlow", (2.6, 0.08, 0.07), loc=(0, -half_y * 0.86, 1.45), material=tglow, bev=0.0, seg=1, parent=root)
        z_roof = local_z_at(body_obj, 0.0, 0.2, radius=1.2)
        t2 = common.empty("T2_Annex", (0.0, 0.2, z_roof - 0.15), parent=root)
        common.box("T2_Box", (2.2, 2.0, 0.85), loc=(0, 0, 0.42), material=hull, bev=0.08, seg=1, parent=t2, taper=0.84)
        common.box("T2_Stripe", (2.25, 0.18, 0.10), loc=(0, -0.95, 0.82), material=acc, bev=0.01, seg=1, parent=t2)
        common.cyl("T2_Mast", 0.06, 1.1, loc=(0.75, 0.5, 1.25), material=metal, verts=6, bev=0.01, seg=1, parent=t2)

    elif uid == "cet_armory":
        common.torus("ArmoryGlow", half_x * 0.82, 0.06, loc=(0, 0, 0.24), material=tglow, seg=16, ring=4, parent=root)
        z_top = local_z_at(body_obj, 0.0, 0.0, radius=0.9)
        rad = common.empty("Spin_Radar", (0.0, 0.0, z_top - 0.10), parent=root)
        common.cyl("Dish", 0.75, 0.30, loc=(0, 0, 0.22), rot=(180, 0, 0), material=metal, verts=12, bev=0.02, seg=1, parent=rad, radius_top=0.12)
        common.cyl("Mast", 0.06, 0.55, loc=(0, 0, 0.35), material=metal, verts=6, bev=0.01, seg=1, parent=rad)
        common.box("Feed", (0.12, 0.45, 0.12), loc=(0, -0.2, 0.60), material=acc, bev=0.01, seg=1, parent=rad)

        z_side = local_z_at(body_obj, -2.0, 1.1, radius=0.9)
        t2 = common.empty("T2_Tower", (-2.0, 1.1, max(1.4, z_side - 0.20)), parent=root)
        common.box("T2_Body", (1.15, 1.15, 1.9), loc=(0, 0, 0.95), material=hull, bev=0.06, seg=1, parent=t2, taper=0.82)
        common.box("T2_Sensor", (0.85, 0.85, 0.28), loc=(0, 0, 1.98), material=common.pal("cet", "glass", metallic=0.15, roughness=0.12), bev=0.03, seg=1, parent=t2)
        common.box("T2_Glow", (0.95, 0.07, 0.06), loc=(0, -0.56, 1.45), material=tglow, bev=0.0, seg=1, parent=t2)


def build_cet_turret(uid, spec):
    obj, mn, mx, dims = import_clean_raw(uid, spec)
    deck_z = spec["deck_z"]

    # Detect neck footprint around deck_z
    neck_verts = [v.co for v in obj.data.vertices if (deck_z - 0.08) <= v.co.z <= (deck_z + 0.08)]
    tur_cx = (min(v.x for v in neck_verts) + max(v.x for v in neck_verts)) * 0.5
    tur_cy = (min(v.y for v in neck_verts) + max(v.y for v in neck_verts)) * 0.5

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.bisect_plane(
        bm,
        geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        dist=0.0005,
        plane_co=Vector((0.0, 0.0, deck_z)),
        plane_no=Vector((0.0, 0.0, 1.0)),
    )
    bm.faces.ensure_lookup_table()
    head_faces = [f for f in bm.faces if f.calc_center_median().z > deck_z]

    bm_head = bmesh.new()
    vmap = {}
    for f in head_faces:
        nvs = []
        for v in f.verts:
            nv = vmap.get(v.index)
            if nv is None:
                nv = bm_head.verts.new(v.co)
                vmap[v.index] = nv
            nvs.append(nv)
        try:
            bm_head.faces.new(nvs)
        except ValueError:
            pass
    bmesh.ops.delete(bm, geom=head_faces, context="FACES")

    for bp in (bm, bm_head):
        bp.edges.ensure_lookup_table()
        be = [e for e in bp.edges if e.is_boundary]
        if be:
            bmesh.ops.holes_fill(bp, edges=be, sides=0)
        bmesh.ops.recalc_face_normals(bp, faces=bp.faces)

    obj.name = "Body"
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.validate(clean_customdata=False)
    obj.data.update()

    head_mesh = bpy.data.meshes.new("HeadBody")
    bm_head.to_mesh(head_mesh)
    bm_head.free()
    head_mesh.validate(clean_customdata=False)
    head_obj = bpy.data.objects.new("HeadBody", head_mesh)
    bpy.context.scene.collection.objects.link(head_obj)

    for v in head_obj.data.vertices:
        v.co.x -= tur_cx
        v.co.y -= tur_cy
        v.co.z -= deck_z
    head_obj.data.update()

    decimate_object(obj, spec["body_tris"])
    decimate_object(head_obj, spec["head_tris"])

    setup_palette_slots(obj)
    setup_palette_slots(head_obj)

    total_area = 0.0
    paint_area = 0.0
    for p in obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0
        if c.z < 0.25 or c.z > 0.80:
            mi = 1
        elif 0.35 < c.z < 0.72 and abs(n.z) < 0.55 and (abs(n.x) > 0.45 or abs(n.y) > 0.45):
            mi = 3
        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    # HeadBody local space: barrels point toward -Y
    h_ys = [v.co.y for v in head_obj.data.vertices]
    for p in head_obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0
        # Twin autocannon barrels extending forward (-Y)
        if c.y < -0.62 and abs(c.x) < 0.65:
            mi = 2
        # Side ammo drums
        elif abs(c.x) > 0.95:
            mi = 1
        # Optics lens
        elif c.y < -0.45 and abs(c.x) < 0.25 and c.z > 0.55 and n.y < -0.4:
            mi = 4
        # TeamPaint on turret top/side cheeks
        elif 0.38 < c.z < 1.15 and abs(n.x) > 0.42 and -0.45 < c.y < 0.95:
            mi = 3
        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    pct = (paint_area / max(total_area, 1e-6)) * 100.0
    print(f"  [materials] cet_turret TeamPaint: {pct:.2f}%")

    root = common.empty("cet_turret", (0, 0, 0))
    obj.parent = root

    tglow = common.team_glow()
    hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)
    acc = common.pal("cet", "accent", metallic=0.25, roughness=0.45)

    common.torus("BaseGlow", 1.24, 0.05, loc=(0, 0, 0.24), material=tglow, seg=8, ring=4, parent=root)

    head_pivot = common.empty("Head", (tur_cx, tur_cy, deck_z), parent=root)
    head_obj.location = (0, 0, 0)
    head_obj.parent = head_pivot

    common.box("HeadGlow", (0.70, 0.05, 0.05), loc=(0.0, -0.55, 1.12), material=tglow, bev=0.005, seg=1, parent=head_pivot)
    t2 = common.empty("T2_Shields", (0, 0, 0), parent=head_pivot)
    for sx in (-1.0, 1.0):
        common.box("T2_Shield" + ("R" if sx > 0 else "L"), (0.14, 0.85, 0.65), loc=(sx * 0.92, -0.1, 0.68), material=hull, bev=0.03, seg=1, parent=t2)
        common.box("T2_Trim" + ("R" if sx > 0 else "L"), (0.16, 0.86, 0.08), loc=(sx * 0.92, -0.1, 0.98), material=acc, bev=0.01, seg=1, parent=t2)

    return root


def build_cet_garage():
    common.reset_scene()
    common._MAT_CACHE.clear()

    hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)
    dark = common.pal("cet", "hull_dark", metallic=0.30, roughness=0.68)
    metal = common.pal("cet", "metal", metallic=0.80, roughness=0.35)
    acc = common.pal("cet", "accent", metallic=0.25, roughness=0.45)
    paint = common.team_paint()
    tglow = common.team_glow()

    root = common.empty("cet_garage", (0, 0, 0))
    # Heavy octagonal concrete slab (6.8 m diameter)
    common.cyl("BaseSlab", 3.35, 0.34, loc=(0, 0, 0.17), material=dark, verts=8, bev=0.06, seg=1, parent=root, radius_top=3.20)
    common.torus("BaseGlow", 3.25, 0.05, loc=(0, 0, 0.35), material=tglow, seg=8, ring=4, parent=root)

    # Main armored bay body
    common.box("BayHull", (5.5, 4.6, 2.3), loc=(0, 0.15, 1.48), material=hull, bev=0.16, seg=2, parent=root, taper=0.90)
    common.box("BayPlinth", (5.8, 4.9, 0.45), loc=(0, 0.15, 0.52), material=dark, bev=0.08, seg=1, parent=root)

    # Thick structural side ribs / buttresses
    for sy in (-1.35, 0.0, 1.35):
        for sx in (-1.0, 1.0):
            common.box(f"Rib_{sx}_{sy}", (0.55, 0.65, 2.35), loc=(sx * 2.75, sy + 0.15, 1.48), material=hull, bev=0.08, seg=1, parent=root, taper=0.85)
            common.box(f"RibFoot_{sx}_{sy}", (0.65, 0.78, 0.65), loc=(sx * 2.95, sy + 0.15, 0.62), material=dark, bev=0.06, seg=1, parent=root, taper=0.82)

    # Roof stepped armor plates (TeamPaint ~11%)
    common.box("RoofTeamDeck", (4.5, 3.7, 0.36), loc=(0, 0.15, 2.78), material=paint, bev=0.08, seg=1, parent=root, taper=0.88)
    common.box("RoofSpine", (2.0, 4.0, 0.30), loc=(0, 0.15, 3.05), material=hull, bev=0.06, seg=1, parent=root, taper=0.85)

    # Front (-Y) wide armored bay gate + hazard trim + ramp
    common.box("GateFrame", (3.8, 0.45, 2.15), loc=(0, -2.18, 1.40), material=hull, bev=0.08, seg=1, parent=root)
    common.box("GateRecess", (3.2, 0.25, 1.80), loc=(0, -2.30, 1.24), material=dark, bev=0.04, seg=1, parent=root)
    for k in range(4):
        common.box(f"GateSlat{k}", (3.1, 0.28, 0.14), loc=(0, -2.35, 0.62 + k * 0.40), material=metal, bev=0.02, seg=1, parent=root)
    common.box("GateHeaderHazard", (3.9, 0.50, 0.16), loc=(0, -2.22, 2.48), material=acc, bev=0.02, seg=1, parent=root)
    common.box("FrontRamp", (3.4, 1.15, 0.22), loc=(0, -2.85, 0.20), rot=(-10, 0, 0), material=dark, bev=0.04, seg=1, parent=root)
    common.box("FrontGlow", (3.6, 0.08, 0.07), loc=(0, -2.44, 2.66), material=tglow, bev=0.0, seg=1, parent=root)

    # Twin chunky rear exhaust stacks
    for sx in (-1.0, 1.0):
        common.box(f"StackBase_{sx}", (0.85, 0.85, 1.4), loc=(sx * 1.9, 2.25, 2.2), material=dark, bev=0.06, seg=1, parent=root)
        common.cyl(f"Stack_{sx}", 0.34, 1.9, loc=(sx * 1.9, 2.25, 3.65), material=metal, verts=10, bev=0.04, seg=1, parent=root)
        common.cyl(f"StackCollar_{sx}", 0.38, 0.18, loc=(sx * 1.9, 2.25, 4.55), material=acc, verts=10, bev=0.02, seg=1, parent=root)

    # T2_Crane on roof
    t2 = common.empty("T2_Crane", (1.6, -0.3, 2.95), parent=root)
    common.box("T2_Base", (0.85, 0.85, 0.45), loc=(0, 0, 0.22), material=dark, bev=0.05, seg=1, parent=t2)
    common.box("T2_Mast", (0.34, 0.34, 1.45), loc=(0, 0, 1.05), material=metal, bev=0.03, seg=1, parent=t2)
    common.box("T2_Boom", (0.28, 2.4, 0.28), loc=(0, -0.95, 1.75), material=metal, bev=0.03, seg=1, parent=t2)
    common.box("T2_Hook", (0.48, 0.48, 0.42), loc=(0, -2.0, 1.42), material=acc, bev=0.04, seg=1, parent=t2)

    return root


def build_cet_hangar():
    common.reset_scene()
    common._MAT_CACHE.clear()

    hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)
    dark = common.pal("cet", "hull_dark", metallic=0.30, roughness=0.68)
    metal = common.pal("cet", "metal", metallic=0.80, roughness=0.35)
    acc = common.pal("cet", "accent", metallic=0.25, roughness=0.45)
    glass = common.pal("cet", "glass", metallic=0.15, roughness=0.12)
    paint = common.team_paint()
    tglow = common.team_glow()

    root = common.empty("cet_hangar", (0, 0, 0))
    # Wide armored foundation (7.0 m span)
    common.box("BaseFoundation", (6.8, 6.6, 0.36), loc=(0, 0, 0.18), material=dark, bev=0.12, seg=1, parent=root)

    # VTOL landing pad in front (-Y)
    common.cyl("PadDeck", 2.55, 0.24, loc=(-0.3, -1.15, 0.42), material=dark, verts=8, bev=0.05, seg=1, parent=root)
    common.torus("PadGlow", 2.48, 0.05, loc=(-0.3, -1.15, 0.54), material=tglow, seg=8, ring=4, parent=root)
    # Yellow H marking
    common.box("H_L", (0.22, 1.85, 0.06), loc=(-0.95, -1.15, 0.55), material=acc, bev=0.01, seg=1, parent=root)
    common.box("H_R", (0.22, 1.85, 0.06), loc=(0.35, -1.15, 0.55), material=acc, bev=0.01, seg=1, parent=root)
    common.box("H_Mid", (1.45, 0.22, 0.06), loc=(-0.3, -1.15, 0.55), material=acc, bev=0.01, seg=1, parent=root)

    # Rear (+Y) armored aircraft shelter bay with chunky ribs
    common.box("ShelterBay", (4.2, 2.8, 2.2), loc=(-0.85, 1.75, 1.45), material=hull, bev=0.18, seg=2, parent=root, taper=0.86)
    common.box("ShelterRoofPaint", (3.5, 2.2, 0.35), loc=(-0.85, 1.75, 2.65), material=paint, bev=0.08, seg=1, parent=root, taper=0.85)
    for sx in (-2.2, -0.85, 0.5):
        common.box(f"ShelterRib_{sx}", (0.45, 2.95, 2.35), loc=(sx, 1.75, 1.50), material=hull, bev=0.08, seg=1, parent=root, taper=0.85)
    common.box("ShelterDoor", (2.8, 0.28, 1.65), loc=(-0.85, 0.35, 1.18), material=dark, bev=0.05, seg=1, parent=root)
    common.box("ShelterGlow", (2.9, 0.08, 0.07), loc=(-0.85, 0.28, 2.25), material=tglow, bev=0.0, seg=1, parent=root)

    # Right-side sturdy ATC control tower
    common.box("TowerShaft", (1.45, 1.45, 3.1), loc=(2.35, 1.35, 1.85), material=hull, bev=0.10, seg=1, parent=root, taper=0.88)
    common.box("TowerBase", (1.70, 1.70, 0.55), loc=(2.35, 1.35, 0.62), material=dark, bev=0.06, seg=1, parent=root)
    common.box("TowerCab", (1.65, 1.65, 0.72), loc=(2.35, 1.35, 3.72), material=glass, bev=0.08, seg=1, parent=root, taper=1.10)
    common.box("TowerRoof", (1.90, 1.90, 0.26), loc=(2.35, 1.35, 4.18), material=paint, bev=0.06, seg=1, parent=root)

    # Spin_Radar atop ATC tower
    rad = common.empty("Spin_Radar", (2.35, 1.35, 4.30), parent=root)
    common.cyl("RadarPost", 0.08, 0.45, loc=(0, 0, 0.22), material=metal, verts=6, bev=0.01, seg=1, parent=rad)
    common.box("RadarBar", (1.45, 0.24, 0.10), loc=(0, 0, 0.48), material=metal, bev=0.02, seg=1, parent=rad)
    common.box("RadarTip", (0.20, 0.20, 0.16), loc=(0.65, 0, 0.54), material=acc, bev=0.01, seg=1, parent=rad)

    # T2_Gantry at front edge of pad
    t2 = common.empty("T2_Gantry", (-0.3, -2.95, 0.35), parent=root)
    for sx in (-1.0, 1.0):
        common.box("T2_Pillar" + ("R" if sx > 0 else "L"), (0.36, 0.36, 1.1), loc=(sx * 1.15, 0, 0.55), material=hull, bev=0.04, seg=1, parent=t2)
    common.box("T2_Beam", (2.7, 0.38, 0.32), loc=(0, 0, 1.15), material=acc, bev=0.04, seg=1, parent=t2)
    common.box("T2_Glow", (2.2, 0.08, 0.07), loc=(0, -0.18, 1.15), material=tglow, bev=0.0, seg=1, parent=t2)

    return root


def build_cet_pad():
    common.reset_scene()
    common._MAT_CACHE.clear()

    hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)
    dark = common.pal("cet", "hull_dark", metallic=0.30, roughness=0.68)
    acc = common.pal("cet", "accent", metallic=0.25, roughness=0.45)
    tglow = common.team_glow()

    root = common.empty("cet_pad", (0, 0, 0))
    common.cyl("PadOuter", 4.0, 0.22, loc=(0, 0, 0.11), material=dark, verts=8, bev=0.05, seg=1, parent=root)
    common.cyl("PadInner", 3.5, 0.08, loc=(0, 0, 0.23), material=hull, verts=8, bev=0.02, seg=1, parent=root)
    common.torus("PadGlow", 3.76, 0.05, loc=(0, 0, 0.25), material=tglow, seg=8, ring=4, parent=root)
    for i in range(4):
        a = (math.pi * 0.5) * i + math.pi * 0.25
        common.box(f"PadCorner_{i}", (0.95, 0.22, 0.05), loc=(math.cos(a) * 3.15, math.sin(a) * 3.15, 0.27), rot=(0, 0, math.degrees(a) + 90.0), material=acc, bev=0.01, seg=1, parent=root)
    common.box("CenterCrossX", (0.95, 0.14, 0.04), loc=(0, 0, 0.27), material=acc, bev=0.0, seg=1, parent=root)
    common.box("CenterCrossY", (0.14, 0.95, 0.04), loc=(0, 0, 0.27), material=acc, bev=0.0, seg=1, parent=root)
    return root


def render_sheet():
    common.reset_scene()
    scene = bpy.context.scene
    scene.render.engine = (
        "BLENDER_EEVEE_NEXT"
        if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
        else "BLENDER_EEVEE"
    )
    scene.render.resolution_x = 1800
    scene.render.resolution_y = 1100

    world = bpy.data.worlds.new("W")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.20, 0.23, 0.28, 1.0)

    for rot in ((42, 18, -38), (55, 0, 145)):
        ld = bpy.data.lights.new("S", type="SUN")
        ld.energy = 3.0 if rot[0] == 42 else 1.1
        lo = bpy.data.objects.new("S", ld)
        lo.rotation_euler = tuple(math.radians(a) for a in rot)
        scene.collection.objects.link(lo)

    order = ["cet_hub", "cet_supply", "cet_power", "cet_barracks", "cet_garage", "cet_hangar", "cet_armory", "cet_turret", "cet_pad"]
    for idx, uid in enumerate(order):
        glb = os.path.join(OUT_DIR, f"{uid}.glb")
        if not os.path.exists(glb):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=glb)
        added = [o for o in bpy.data.objects if o not in before]
        col_i = idx % 3
        row_i = idx // 3
        x_off = (col_i - 1.0) * 14.5
        y_off = -(row_i - 1.0) * 14.0
        for rt in [o for o in added if o.parent is None]:
            rt.location = (x_off, y_off, 0.0)

    for m in bpy.data.materials:
        if m.name.startswith("TeamPaint") and m.use_nodes:
            bsdf = m.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = (0.12, 0.42, 0.85, 1.0)
        elif m.name.startswith("TeamGlow") and m.use_nodes:
            bsdf = m.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = (0.20, 0.65, 1.0, 1.0)
                bsdf.inputs["Emission Color"].default_value = (0.20, 0.65, 1.0, 1.0)

    cd = bpy.data.cameras.new("Cam")
    cd.type = "ORTHO"
    cd.ortho_scale = 46.0
    co = bpy.data.objects.new("Cam", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = (18.0, -34.0, 27.0)
    co.rotation_euler = (Vector((0.0, 0.0, 1.5)) - co.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(os.path.dirname(SHEET_OUT), exist_ok=True)
    scene.render.filepath = SHEET_OUT
    bpy.ops.render.render(write_still=True)
    print(f"[sheet] Saved {SHEET_OUT}")


def main():
    only = common.only_filter()
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(BLEND_DIR, exist_ok=True)

    for uid, spec in BLDG_SPECS.items():
        if only and uid not in only:
            continue
        src = spec["source"]
        if src == "hunyuan":
            obj, mn, mx, dims = import_clean_raw(uid, spec)
            decimate_object(obj, spec["body_tris"])
            assign_building_materials(uid, obj, mn, mx, dims)
            root = common.empty(uid, (0, 0, 0))
            obj.parent = root
            add_building_modules(uid, root, obj, mn, mx, dims)
        elif src == "hunyuan_turret":
            root = build_cet_turret(uid, spec)
        elif uid == "cet_garage":
            root = build_cet_garage()
        elif uid == "cet_hangar":
            root = build_cet_hangar()
        else:
            root = build_cet_pad()

        common.finalize(root, smooth_angle=35.0, weighted=True)
        total_tris = common.count_tris(root)
        print(f"[OK] {uid:16s} {total_tris:5d} tris")

        blend_path = os.path.join(BLEND_DIR, f"{uid}_ai.blend")
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)
        glb_path = os.path.join(OUT_DIR, f"{uid}.glb")
        common.export_glb(root, glb_path)

    render_sheet()


if __name__ == "__main__":
    main()
