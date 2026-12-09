"""
Limpeza, separacao de pivô, decimacao, materiais e exportacao GLB das 7 unidades
restantes da CET geradas via Hunyuan3D-2mini-Turbo (estilo B chunky).

Uso:
    blender --background --factory-startup --python tools/blender/ai_cleanup_cet.py
    blender --background --factory-startup --python tools/blender/ai_cleanup_cet.py -- --only cet_bastion,cet_falcon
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

RAW_DIR = r"C:\Users\du-xb\.gemini\antigravity\brain\da4b10a0-7edf-4131-88f3-7bd9718e3b24\scratch\raw"
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models", "cet")
BLEND_DIR = os.path.join(SCRIPT_DIR, "ai")
SHEET_OUT = os.path.join(PROJECT_ROOT, "docs", "art", "concepts", "cet_all_v2_blender.png")

UNIT_SPECS = {
    "cet_bastion": {
        "kind": "vehicle_turret",
        "seed": 777,
        "rot_z_deg": 0.0,
        "scale_axis": "x",
        "target_dim": 4.30,
        "deck_z": 2.66,
        "hull_tris": 2400,
        "turret_tris": 1350,
    },
    "cet_falcon": {
        "kind": "vehicle_turret",
        "seed": 777,
        "rot_z_deg": 0.0,
        "scale_axis": "x",
        "target_dim": 2.55,
        "deck_z": 1.76,  # 1.73 * (2.55/2.50)
        "hull_tris": 2150,
        "turret_tris": 1050,
    },
    "cet_wasp": {
        "kind": "aircraft",
        "seed": 777,
        "rot_z_deg": 0.0,
        "scale_axis": "x",
        "target_dim": 5.40,
        "body_tris": 3250,
    },
    "cet_condor": {
        "kind": "aircraft",
        "seed": 777,
        "rot_z_deg": 0.0,
        "scale_axis": "x",
        "target_dim": 9.00,
        "body_tris": 3550,
    },
    "cet_riflemen": {
        "kind": "infantry",
        "seed": 777,
        "rot_z_deg": 42.0,
        "scale_axis": "z",
        "target_dim": 1.90,
        "body_tris": 1320,
    },
    "cet_engineers": {
        "kind": "infantry",
        "seed": 777,
        "rot_z_deg": -20.0,
        "scale_axis": "z",
        "target_dim": 1.85,
        "body_tris": 1320,
    },
    "cet_rocketeers": {
        "kind": "infantry",
        "seed": 777,
        "rot_z_deg": -24.0,
        "scale_axis": "z",
        "target_dim": 1.90,
        "body_tris": 1320,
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


def import_and_clean(uid, spec):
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

    # Merge doubles + remove tiny disconnected islands + recalc normals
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

    # Rotate Z to orient front = -Y
    if abs(spec["rot_z_deg"]) > 0.01:
        obj.rotation_euler = (0.0, 0.0, math.radians(spec["rot_z_deg"]))
        apply_all_transforms(obj)

    # Scale uniformly by target axis
    mn, mx = bbox_world([obj])
    dims = mx - mn
    axis_idx = {"x": 0, "y": 1, "z": 2}[spec["scale_axis"]]
    s = spec["target_dim"] / dims[axis_idx]
    obj.scale = (s, s, s)
    apply_all_transforms(obj)

    # Position origin
    mn, mx = bbox_world([obj])
    dims = mx - mn
    if spec["kind"] == "aircraft":
        # Aircraft origin at bbox CENTER (0, 0, 0)
        cx = (mn.x + mx.x) * 0.5
        cy = (mn.y + mx.y) * 0.5
        cz = (mn.z + mx.z) * 0.5
        obj.location = (-cx, -cy, -cz)
    elif spec["kind"] == "vehicle_turret":
        # Center XY on lower hull (below 55% height), base at z=0
        hv = [v.co for v in obj.data.vertices if v.co.z < mn.z + 0.55 * dims.z]
        cx = (min(v.x for v in hv) + max(v.x for v in hv)) * 0.5
        cy = (min(v.y for v in hv) + max(v.y for v in hv)) * 0.5
        obj.location = (-cx, -cy, -mn.z)
    else:
        # Infantry: center XY on lower torso/feet, base at z=0
        cx = (mn.x + mx.x) * 0.5
        cy = (mn.y + mx.y) * 0.5
        obj.location = (-cx, -cy, -mn.z)
    apply_all_transforms(obj)

    mn, mx = bbox_world([obj])
    dims = mx - mn
    print(f"[{uid}] scaled dims=({dims.x:.2f}, {dims.y:.2f}, {dims.z:.2f}) min={tuple(round(x,2) for x in mn)} max={tuple(round(x,2) for x in mx)}")
    return obj, mn, mx, dims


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
    obj.data.materials.clear()
    for m in (mat_hull, mat_dark, mat_metal, mat_paint, mat_glass, mat_acc):
        obj.data.materials.append(m)


def build_vehicle_turret(uid, spec, hull_obj, mn, mx, dims):
    hull_obj.name = "Hull"
    deck_z = spec["deck_z"]

    # Footprint of turret above deck_z + 0.08, excluding cannon barrel
    tur_verts = [v.co for v in hull_obj.data.vertices if v.co.z > deck_z + 0.08]
    ty_min = min(v.y for v in tur_verts)
    ty_max = max(v.y for v in tur_verts)
    t_wx_max = 0.0
    bins = []
    for b in range(28):
        ya = ty_min + (ty_max - ty_min) * (b / 28.0)
        yb = ty_min + (ty_max - ty_min) * ((b + 1) / 28.0)
        bv = [v for v in tur_verts if ya <= v.y < yb]
        wx = (max(v.x for v in bv) - min(v.x for v in bv)) if len(bv) > 4 else 0.0
        t_wx_max = max(t_wx_max, wx)
        bins.append((wx, bv))
    mass_verts = [v for wx, bv in bins if wx >= t_wx_max * 0.45 for v in bv] or tur_verts
    fp_xmin, fp_xmax = min(v.x for v in mass_verts), max(v.x for v in mass_verts)
    fp_ymin, fp_ymax = min(v.y for v in mass_verts), max(v.y for v in mass_verts)
    tur_cx = (fp_xmin + fp_xmax) * 0.5
    tur_cy = (fp_ymin + fp_ymax) * 0.5

    # Bisect horizontally at deck_z
    bm = bmesh.new()
    bm.from_mesh(hull_obj.data)
    bmesh.ops.bisect_plane(
        bm,
        geom=list(bm.verts) + list(bm.edges) + list(bm.faces),
        dist=0.0005,
        plane_co=Vector((0.0, 0.0, deck_z)),
        plane_no=Vector((0.0, 0.0, 1.0)),
    )
    bm.faces.ensure_lookup_table()
    tur_faces = [f for f in bm.faces if f.calc_center_median().z > deck_z]
    bm_tur = bmesh.new()
    vmap = {}
    for f in tur_faces:
        nv_list = []
        for v in f.verts:
            nv = vmap.get(v.index)
            if nv is None:
                nv = bm_tur.verts.new(v.co)
                vmap[v.index] = nv
            nv_list.append(nv)
        try:
            bm_tur.faces.new(nv_list)
        except ValueError:
            pass
    bmesh.ops.delete(bm, geom=tur_faces, context="FACES")

    for bp in (bm, bm_tur):
        bp.edges.ensure_lookup_table()
        be = [e for e in bp.edges if e.is_boundary]
        if be:
            bmesh.ops.holes_fill(bp, edges=be, sides=0)
        bmesh.ops.recalc_face_normals(bp, faces=bp.faces)

    bm.to_mesh(hull_obj.data)
    bm.free()
    hull_obj.data.validate(clean_customdata=False)
    hull_obj.data.update()

    tur_mesh = bpy.data.meshes.new("TurretBody")
    bm_tur.to_mesh(tur_mesh)
    bm_tur.free()
    tur_mesh.validate(clean_customdata=False)
    tur_obj = bpy.data.objects.new("TurretBody", tur_mesh)
    bpy.context.scene.collection.objects.link(tur_obj)

    for v in tur_obj.data.vertices:
        v.co.x -= tur_cx
        v.co.y -= tur_cy
        v.co.z -= deck_z
    tur_obj.data.update()

    decimate_object(hull_obj, spec["hull_tris"])
    decimate_object(tur_obj, spec["turret_tris"])

    setup_palette_slots(hull_obj)
    setup_palette_slots(tur_obj)

    h_xs = [v.co.x for v in hull_obj.data.vertices]
    h_ys = [v.co.y for v in hull_obj.data.vertices]
    h_zs = [v.co.z for v in hull_obj.data.vertices]
    half_w = max(abs(min(h_xs)), abs(max(h_xs)))
    hull_h = max(h_zs) - min(h_zs)
    hull_ymin, hull_ymax = min(h_ys), max(h_ys)
    hull_len = hull_ymax - hull_ymin

    t_zs = [v.co.z for v in tur_obj.data.vertices]
    t_zmin, t_zmax = min(t_zs), max(t_zs)
    t_h = t_zmax - t_zmin
    fp_ymin_loc = fp_ymin - tur_cy
    fp_ymax_loc = fp_ymax - tur_cy

    total_area = 0.0
    paint_area = 0.0

    for p in hull_obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0
        if uid == "cet_falcon":
            # Tires in outer X and wheel arches
            if (abs(c.x) > 0.62 * half_w and c.z < 0.60 * hull_h) or c.z < 0.16 * hull_h:
                mi = 1
            # Angled front armored windshield + side cab windows
            elif (
                (n.y < -0.40 and n.z > 0.25 and abs(c.x) < 0.48 * half_w and 0.60 * hull_h < c.z < 0.88 * hull_h and -0.45 * hull_len < c.y < 0.15 * hull_len)
                or (abs(n.x) > 0.60 and 0.62 * hull_h < c.z < 0.88 * hull_h and -0.15 * hull_len < c.y < 0.28 * hull_len)
            ):
                mi = 4
            # TeamPaint on hood top, fender tops & side cab trim
            elif (
                (n.z > 0.45 and abs(c.x) < 0.48 * half_w and c.y < 0.0 * hull_len and 0.42 * hull_h < c.z < 0.72 * hull_h)
                or (n.z > 0.48 and abs(c.x) > 0.48 * half_w and c.z > 0.44 * hull_h and abs(c.y) < 0.40 * hull_len)
                or (abs(n.x) > 0.55 and 0.44 * hull_h < c.z < 0.72 * hull_h and -0.18 * hull_len < c.y < 0.34 * hull_len)
            ):
                mi = 3
        else:
            # cet_bastion: tracks & rear stabilizer spades dark
            if (c.z < 0.36 * hull_h and abs(c.x) > 0.55 * half_w) or c.z < 0.16 * hull_h or c.y > hull_ymax - 0.65:
                mi = 1
            # Front cab visor slit
            elif n.y < -0.5 and abs(c.x) < 0.45 * half_w and 0.55 * hull_h < c.z < 0.78 * hull_h and c.y < -0.25 * hull_len:
                mi = 4
            # TeamPaint on top of side armor skirts
            elif n.z > 0.68 and abs(c.x) > 0.54 * half_w and 0.44 * hull_h < c.z < 0.90 * hull_h and (hull_ymin + 0.6) < c.y < (hull_ymax - 0.6):
                mi = 3
        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    cannon_cut_y = fp_ymin_loc - 0.08
    for p in tur_obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0
        if c.y < cannon_cut_y and abs(c.x) < (0.45 if uid == "cet_bastion" else 0.35):
            mi = 2
        elif c.z < t_zmin + 0.14 * t_h:
            mi = 1
        elif (
            abs(n.x) > 0.50
            and (t_zmin + 0.15 * t_h) < c.z < (t_zmin + 0.78 * t_h)
            and (fp_ymin_loc + 0.05) < c.y < (fp_ymax_loc - 0.05)
        ):
            mi = 3
        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    pct = (paint_area / max(total_area, 1e-6)) * 100.0
    print(f"  [materials] {uid} TeamPaint: {pct:.2f}%")

    root = common.empty(uid, (0, 0, 0))
    hull_obj.parent = root
    tur_pivot = common.empty("Turret", (tur_cx, tur_cy, deck_z), parent=root)
    tur_obj.location = (0, 0, 0)
    tur_obj.parent = tur_pivot

    mat_tglow = common.team_glow()
    tbv = [v.co for v in tur_obj.data.vertices if v.co.y >= fp_ymin_loc]
    tx_max = max(abs(v.x) for v in tbv) if tbv else 0.6
    tz_mid = ((min(v.z for v in tbv) + max(v.z for v in tbv)) * 0.45) if tbv else 0.3
    strip_len = 0.90 if uid == "cet_bastion" else 0.42
    for sx in (-1.0, 1.0):
        common.box(
            "TurretGlowSide" + ("R" if sx > 0 else "L"),
            (0.05, strip_len, 0.05),
            loc=(sx * (tx_max * 0.94), 0.05, tz_mid),
            material=mat_tglow,
            bev=0.008,
            seg=1,
            parent=tur_pivot,
        )

    mat_amber = common.pal("cet", "accent", metallic=0.1, roughness=0.25, emissive=True, strength=2.6)
    for sx in (-1.0, 1.0):
        tx = sx * (0.58 * half_w)
        nv = [v.co for v in hull_obj.data.vertices if abs(v.co.x - tx) < 0.25 and 0.38 * hull_h < v.co.z < 0.68 * hull_h and v.co.y < 0.0]
        if nv:
            fv = min(nv, key=lambda p: p.y)
            lx, ly, lz = tx, fv.y - 0.02, fv.z
        else:
            lx, ly, lz = tx, hull_ymin + 0.25, 0.52 * hull_h
        sz = (0.18, 0.07, 0.09) if uid == "cet_bastion" else (0.14, 0.06, 0.08)
        common.box("Headlight" + ("R" if sx > 0 else "L"), sz, loc=(lx, ly, lz), material=mat_amber, bev=0.008, seg=1, parent=hull_obj)

    return root


def build_aircraft(uid, spec, body_obj, mn, mx, dims):
    body_obj.name = "Body"
    decimate_object(body_obj, spec["body_tris"])
    setup_palette_slots(body_obj)

    xs = [v.co.x for v in body_obj.data.vertices]
    ys = [v.co.y for v in body_obj.data.vertices]
    zs = [v.co.z for v in body_obj.data.vertices]
    half_w = max(abs(min(xs)), abs(max(xs)))
    y_min, y_max = min(ys), max(ys)
    z_min, z_max = min(zs), max(zs)
    h = z_max - z_min
    length = y_max - y_min

    total_area = 0.0
    paint_area = 0.0

    for p in body_obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0
        if uid == "cet_wasp":
            # Canopy glass: front-top central cockpit
            if n.z > 0.25 and abs(c.x) < 0.14 * half_w and (-0.36 * length) < c.y < (-0.06 * length) and c.z > 0.05 * h:
                mi = 4
            # Underwing rocket pods & dark thruster/intakes
            elif (c.z < -0.12 * h and abs(c.x) > 0.24 * half_w) or c.y > 0.30 * length:
                mi = 1
            elif abs(c.x) > 0.22 * half_w and c.z < -0.05 * h and c.y < 0.05 * length:
                mi = 2
            # TeamPaint: dorsal spine stripe + wing upper panels
            elif n.z > 0.45 and (
                (abs(c.x) < 0.16 * half_w and (-0.04 * length) < c.y < (0.30 * length) and c.z > 0.04 * h)
                or (0.36 * half_w < abs(c.x) < 0.90 * half_w and (-0.12 * length) < c.y < (0.26 * length))
            ):
                mi = 3
        else:
            # cet_condor: nose glass cockpit
            if (n.z > 0.15 or n.y < -0.35) and abs(c.x) < 0.12 * half_w and c.y < -0.24 * length and c.z > -0.02 * h:
                mi = 4
            # Four wing engine pods front intakes/exhausts
            elif abs(c.x) > 0.18 * half_w and c.z < 0.08 * h and ((-0.26 * length < c.y < -0.10 * length) or (0.04 * length < c.y < 0.20 * length)):
                mi = 1 if c.y > 0 else 2
            # TeamPaint: dorsal spine (behind cockpit) + wing upper panels
            elif n.z > 0.48 and (
                (abs(c.x) < 0.11 * half_w and (-0.18 * length) < c.y < (0.24 * length) and c.z > 0.08 * h)
                or (0.24 * half_w < abs(c.x) < 0.86 * half_w and (-0.16 * length) < c.y < (0.14 * length))
            ):
                mi = 3
        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    pct = (paint_area / max(total_area, 1e-6)) * 100.0
    print(f"  [materials] {uid} TeamPaint: {pct:.2f}%")

    root = common.empty(uid, (0, 0, 0))
    body_obj.parent = root

    mat_tglow = common.team_glow()
    if uid == "cet_wasp":
        # Center rear jet thruster glow + wingtip glow
        rear_v = [v.co for v in body_obj.data.vertices if abs(v.co.x) < 0.25 and v.co.y > 0.20 * length]
        ry = max(v.y for v in rear_v) if rear_v else y_max * 0.85
        common.cyl("ThrusterGlow", 0.24, 0.10, loc=(0.0, ry - 0.05, 0.0), rot=(90, 0, 0), material=mat_tglow, verts=12, bev=0.01, seg=1, parent=root)
        for sx in (-1.0, 1.0):
            common.box("WingGlow" + ("R" if sx > 0 else "L"), (0.06, 0.45, 0.05), loc=(sx * half_w * 0.94, 0.08 * length, 0.0), material=mat_tglow, bev=0.005, seg=1, parent=root)
    else:
        # Four engine exhaust glows seated inside Condor wing pods
        for idx, (ex_ratio, ey_hint) in enumerate(((0.25, 0.12), (0.42, 0.16))):
            for sx in (-1.0, 1.0):
                tx = sx * half_w * ex_ratio
                ev = [v.co for v in body_obj.data.vertices if abs(v.co.x - tx) < 0.30 and -0.05 * length < v.co.y < 0.22 * length]
                ry = (max(v.y for v in ev) - 0.10) if ev else (ey_hint * length)
                rz = (sum(v.z for v in ev) / len(ev)) if ev else -0.04 * h
                common.cyl(f"ThrusterGlow{idx}" + ("R" if sx > 0 else "L"), 0.24, 0.12, loc=(tx, ry, rz), rot=(90, 0, 0), material=mat_tglow, verts=12, bev=0.01, seg=1, parent=root)

    return root


def build_infantry(uid, spec, body_obj, mn, mx, dims):
    body_obj.name = "Body"
    decimate_object(body_obj, spec["body_tris"])
    setup_palette_slots(body_obj)

    xs = [v.co.x for v in body_obj.data.vertices]
    ys = [v.co.y for v in body_obj.data.vertices]
    zs = [v.co.z for v in body_obj.data.vertices]
    half_w = max(abs(min(xs)), abs(max(xs)))
    y_min, y_max = min(ys), max(ys)
    h = max(zs) - min(zs)

    total_area = 0.0
    paint_area = 0.0

    for p in body_obj.data.polygons:
        c, n = p.center, p.normal
        total_area += p.area
        mi = 0
        # Helmet visor
        if c.z > 0.80 * h and c.y < -0.05 and n.y < -0.35 and abs(c.x) < 0.25 * half_w:
            mi = 5 if uid == "cet_rocketeers" else 4
        # Weapon / tool / launcher tube in gunmetal
        elif (
            (uid == "cet_rocketeers" and c.z > 0.66 * h and c.x < -0.05 and (c.y < -0.12 or c.y > 0.12))
            or (uid != "cet_rocketeers" and c.y < -0.22 and 0.36 * h < c.z < 0.72 * h)
        ):
            mi = 2
        # Boots/lower legs & backpack
        elif c.z < 0.38 * h or (c.y > 0.16 and 0.45 * h < c.z < 0.88 * h):
            mi = 1
        # TeamPaint on shoulder pads & chest plate
        elif (
            (abs(c.x) > 0.36 * half_w and 0.56 * h < c.z < 0.88 * h and abs(c.y) < 0.32)
            or (abs(c.x) < 0.36 * half_w and 0.55 * h < c.z < 0.78 * h and c.y < -0.05 and n.y < -0.15)
        ):
            mi = 3
        # Engineer yellow industrial trim on pack/chest upper collar
        elif uid == "cet_engineers" and c.z > 0.76 * h and abs(c.x) > 0.32 * half_w and c.y > 0.0:
            mi = 5
        p.material_index = mi
        if mi == 3:
            paint_area += p.area

    pct = (paint_area / max(total_area, 1e-6)) * 100.0
    print(f"  [materials] {uid} TeamPaint: {pct:.2f}%")

    root = common.empty(uid, (0, 0, 0))
    body_obj.parent = root

    mat_tglow = common.team_glow()
    pack_v = [v.co for v in body_obj.data.vertices if 0.55 * h < v.co.z < 0.82 * h and v.co.y > 0.0]
    py = max(v.y for v in pack_v) if pack_v else y_max * 0.75
    common.box("PackGlow", (0.28, 0.05, 0.06), loc=(0.0, py - 0.02, 0.72 * h), material=mat_tglow, bev=0.006, seg=1, parent=root)

    return root


def render_all_sheet():
    common.reset_scene()
    scene = bpy.context.scene
    scene.render.engine = (
        "BLENDER_EEVEE_NEXT"
        if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
        else "BLENDER_EEVEE"
    )
    scene.render.resolution_x = 1800
    scene.render.resolution_y = 1000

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

    all_ids = ["cet_riflemen", "cet_engineers", "cet_rocketeers", "cet_falcon", "cet_titan", "cet_bastion", "cet_wasp", "cet_condor"]
    for idx, uid in enumerate(all_ids):
        glb = os.path.join(OUT_DIR, f"{uid}.glb")
        if not os.path.exists(glb):
            continue
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=glb)
        added = [o for o in bpy.data.objects if o not in before]
        col_i = idx % 4
        row_i = idx // 4
        x_off = (col_i - 1.5) * 8.2
        y_off = -(row_i - 0.5) * 9.0
        z_off = 2.5 if uid in ("cet_wasp", "cet_condor") else 0.0
        for rt in [o for o in added if o.parent is None]:
            rt.location = (x_off, y_off, z_off)

    # Tint TeamPaint blue for Blender preview only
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
    cd.ortho_scale = 34.0
    co = bpy.data.objects.new("Cam", cd)
    scene.collection.objects.link(co)
    scene.camera = co
    co.location = (12.0, -24.0, 19.0)
    co.rotation_euler = (Vector((0.0, 0.0, 1.0)) - co.location).to_track_quat("-Z", "Y").to_euler()

    os.makedirs(os.path.dirname(SHEET_OUT), exist_ok=True)
    scene.render.filepath = SHEET_OUT
    bpy.ops.render.render(write_still=True)
    print(f"[sheet] Saved {SHEET_OUT}")


def main():
    only = common.only_filter()
    os.makedirs(OUT_DIR, exist_ok=True)
    os.makedirs(BLEND_DIR, exist_ok=True)

    for uid, spec in UNIT_SPECS.items():
        if only and uid not in only:
            continue
        obj, mn, mx, dims = import_and_clean(uid, spec)
        if spec["kind"] == "vehicle_turret":
            root = build_vehicle_turret(uid, spec, obj, mn, mx, dims)
        elif spec["kind"] == "aircraft":
            root = build_aircraft(uid, spec, obj, mn, mx, dims)
        else:
            root = build_infantry(uid, spec, obj, mn, mx, dims)

        common.finalize(root, smooth_angle=35.0, weighted=True)
        total_tris = common.count_tris(root)
        print(f"[OK] {uid:16s} {total_tris:5d} tris")

        blend_path = os.path.join(BLEND_DIR, f"{uid}_ai.blend")
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)
        glb_path = os.path.join(OUT_DIR, f"{uid}.glb")
        common.export_glb(root, glb_path)

    render_all_sheet()


if __name__ == "__main__":
    main()
