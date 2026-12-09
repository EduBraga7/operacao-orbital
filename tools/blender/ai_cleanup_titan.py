"""
Limpeza, separacao de torre, decimacao, materiais e exportacao GLB do Tanque Tita (cet_titan)
gerado via Hunyuan3D-2mini-Turbo.

Uso:
    blender --background --factory-startup --python tools/blender/ai_cleanup_titan.py -- <caminho_raw.glb>
"""
import os
import sys
import math
import shutil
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

DEFAULT_INPUT = r"C:\Users\du-xb\.gemini\antigravity\brain\da4b10a0-7edf-4131-88f3-7bd9718e3b24\scratch\titan_s777.glb"
SCRATCH_DIR = r"C:\Users\du-xb\.gemini\antigravity\brain\da4b10a0-7edf-4131-88f3-7bd9718e3b24\scratch"
OUT_GLB = os.path.join(PROJECT_ROOT, "assets", "models", "cet", "cet_titan.glb")
BACKUP_GLB = os.path.join(PROJECT_ROOT, "backup", "models_v1", "cet_titan.glb")
OUT_BLEND = os.path.join(SCRIPT_DIR, "ai", "cet_titan_ai.blend")


def parse_input_path():
    args = common.args()
    for a in args:
        if a.lower().endswith((".glb", ".gltf", ".obj")):
            return a
    return DEFAULT_INPUT


def bbox_world(objs):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            wc = o.matrix_world @ Vector(c)
            mn.x = min(mn.x, wc.x)
            mn.y = min(mn.y, wc.y)
            mn.z = min(mn.z, wc.z)
            mx.x = max(mx.x, wc.x)
            mx.y = max(mx.y, wc.y)
            mx.z = max(mx.z, wc.z)
    return mn, mx


def apply_all_transforms(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def clean_mesh_bmesh(obj, merge_dist=0.0005):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=merge_dist)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    visited = set()
    islands = []
    for f in bm.faces:
        if f.index in visited:
            continue
        stack = [f]
        comp = []
        visited.add(f.index)
        while stack:
            cur = stack.pop()
            comp.append(cur)
            for e in cur.edges:
                for nf in e.link_faces:
                    if nf.index not in visited:
                        visited.add(nf.index)
                        stack.append(nf)
        islands.append(comp)
    if len(islands) > 1:
        islands.sort(key=len, reverse=True)
        keep_len = len(islands[0])
        to_del = []
        for comp in islands[1:]:
            if len(comp) < max(50, int(keep_len * 0.01)):
                to_del.extend(comp)
        if to_del:
            bmesh.ops.delete(bm, geom=to_del, context="FACES")
            print(f"[clean] Removed {len(to_del)} faces from {len(islands)-1} tiny islands")
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def detect_deck_and_footprint(obj):
    verts = [v.co for v in obj.data.vertices]
    zs = [v.z for v in verts]
    z_min, z_max = min(zs), max(zs)
    dz = z_max - z_min

    # Fine slices across height to detect hull->turret neck transition
    n_slices = 48
    slices = []
    for i in range(n_slices):
        za = z_min + dz * (i / n_slices)
        zb = z_min + dz * ((i + 1) / n_slices)
        sl = [v for v in verts if za <= v.z < zb]
        if sl:
            wx = max(v.x for v in sl) - min(v.x for v in sl)
            wy = max(v.y for v in sl) - min(v.y for v in sl)
            slices.append((i, za, zb, wx, wy, sl))
        else:
            slices.append((i, za, zb, 0.0, 0.0, []))

    # 1) Find where side skirts drop off sharply (hull width drop)
    best_drop = -1.0
    skirt_drop_z = z_min + 0.55 * dz
    for i in range(1, len(slices)):
        _, za, zb, wx, wy, _ = slices[i]
        if za < z_min + 0.40 * dz or za > z_min + 0.78 * dz:
            continue
        drop = slices[i - 1][3] - wx
        if drop > best_drop and wx > 0.2:
            best_drop = drop
            skirt_drop_z = za

    # 2) Above skirt_drop_z, find the turret ring neck where rear hull deck ends (minimum wy or wx local minimum before cannon)
    deck_z = skirt_drop_z + 0.15
    min_wy = 1e9
    for i in range(len(slices)):
        _, za, zb, wx, wy, sl = slices[i]
        if za < skirt_drop_z + 0.05 or za > z_min + 0.76 * dz or not sl:
            continue
        if wy < min_wy:
            min_wy = wy
            deck_z = (za + zb) * 0.5

    # Footprint of turret body above deck_z + 0.10, excluding cannon tip
    tur_verts = [v for v in verts if v.z > deck_z + 0.10]
    ty_min = min(v.y for v in tur_verts)
    ty_max = max(v.y for v in tur_verts)
    t_wx_max = 0.0
    y_bins = 32
    bin_info = []
    for b in range(y_bins):
        ya = ty_min + (ty_max - ty_min) * (b / y_bins)
        yb = ty_min + (ty_max - ty_min) * ((b + 1) / y_bins)
        bv = [v for v in tur_verts if ya <= v.y < yb]
        wx = (max(v.x for v in bv) - min(v.x for v in bv)) if len(bv) > 5 else 0.0
        t_wx_max = max(t_wx_max, wx)
        bin_info.append((ya, yb, wx, bv))

    mass_verts = []
    for ya, yb, wx, bv in bin_info:
        if wx >= t_wx_max * 0.45:
            mass_verts.extend(bv)
    if not mass_verts:
        mass_verts = tur_verts

    fp_xmin = min(v.x for v in mass_verts)
    fp_xmax = max(v.x for v in mass_verts)
    fp_ymin = min(v.y for v in mass_verts)
    fp_ymax = max(v.y for v in mass_verts)
    return deck_z, (fp_xmin, fp_xmax, fp_ymin, fp_ymax), ty_min, ty_max


def separate_turret_clean(hull_obj, deck_z):
    # Clean horizontal bisect at deck_z so turret separates cleanly at the turret ring neck
    bm = bmesh.new()
    bm.from_mesh(hull_obj.data)
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    bmesh.ops.bisect_plane(
        bm,
        geom=geom,
        dist=0.0005,
        plane_co=Vector((0.0, 0.0, deck_z)),
        plane_no=Vector((0.0, 0.0, 1.0)),
    )
    bm.faces.ensure_lookup_table()

    tur_faces = [f for f in bm.faces if f.calc_center_median().z > deck_z]

    bm_tur = bmesh.new()
    vert_map = {}
    for f in tur_faces:
        new_verts = []
        for v in f.verts:
            nv = vert_map.get(v.index)
            if nv is None:
                nv = bm_tur.verts.new(v.co)
                vert_map[v.index] = nv
            new_verts.append(nv)
        try:
            bm_tur.faces.new(new_verts)
        except ValueError:
            pass

    bmesh.ops.delete(bm, geom=tur_faces, context="FACES")

    # Fill boundary holes on top of hull & bottom of turret so rotation never shows hollow gaps
    for bmesh_part, label in ((bm, "Hull"), (bm_tur, "TurretBody")):
        bmesh_part.edges.ensure_lookup_table()
        b_edges = [e for e in bmesh_part.edges if e.is_boundary]
        if b_edges:
            res = bmesh.ops.holes_fill(bmesh_part, edges=b_edges, sides=0)
            print(f"[holes_fill] {label}: filled {len(res.get('faces', []))} cap faces")
        bmesh.ops.recalc_face_normals(bmesh_part, faces=bmesh_part.faces)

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
    return tur_obj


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

    after_tris = sum(max(1, len(p.vertices) - 2) for p in obj.data.polygons)
    obj.data.validate(clean_customdata=False)
    print(f"[decimate] {obj.name}: {cur_tris} -> {mid_tris} -> {after_tris} tris (target {target_tris})")


def assign_materials(hull_obj, tur_obj, deck_z, fp):
    fp_xmin, fp_xmax, fp_ymin, fp_ymax = fp
    tur_cx = (fp_xmin + fp_xmax) * 0.5
    tur_cy = (fp_ymin + fp_ymax) * 0.5

    mat_hull = common.pal("cet", "hull", metallic=0.25, roughness=0.62)
    mat_dark = common.pal("cet", "hull_dark", metallic=0.30, roughness=0.68)
    mat_metal = common.pal("cet", "metal", metallic=0.80, roughness=0.35)
    mat_paint = common.team_paint()

    for obj in (hull_obj, tur_obj):
        obj.data.materials.clear()
        obj.data.materials.append(mat_hull)   # 0
        obj.data.materials.append(mat_dark)   # 1
        obj.data.materials.append(mat_metal)  # 2
        obj.data.materials.append(mat_paint)  # 3

    h_xs = [v.co.x for v in hull_obj.data.vertices]
    h_zs = [v.co.z for v in hull_obj.data.vertices]
    h_ys = [v.co.y for v in hull_obj.data.vertices]
    half_w = max(abs(min(h_xs)), abs(max(h_xs)))
    hull_h = max(h_zs) - min(h_zs)
    hull_ymin = min(h_ys)
    hull_ymax = max(h_ys)

    # TurretBody is in local coords around (tur_cx, tur_cy, deck_z)
    t_zs = [v.co.z for v in tur_obj.data.vertices]
    t_zmin, t_zmax = min(t_zs), max(t_zs)
    t_h = t_zmax - t_zmin
    fp_ymin_loc = fp_ymin - tur_cy
    fp_ymax_loc = fp_ymax - tur_cy

    total_area = 0.0
    paint_area = 0.0

    for p in hull_obj.data.polygons:
        c = p.center
        n = p.normal
        total_area += p.area
        mat_idx = 0
        # Tracks/wheels: lower third and outer width, or undercarriage
        if (c.z < 0.36 * hull_h and abs(c.x) > 0.58 * half_w) or (c.z < 0.16 * hull_h):
            mat_idx = 1
        # Rear engine vents
        elif c.y > hull_ymax - 0.65 and c.z > 0.55 * hull_h and abs(c.x) < 0.45 * half_w:
            mat_idx = 1
        # TeamPaint on flat top of side armor skirts
        elif (
            n.z > 0.72
            and abs(c.x) > 0.55 * half_w
            and 0.44 * hull_h < c.z < 0.90 * hull_h
            and (hull_ymin + 0.55) < c.y < (hull_ymax - 0.55)
        ):
            mat_idx = 3
        p.material_index = mat_idx
        if mat_idx == 3:
            paint_area += p.area

    cannon_cut_y = fp_ymin_loc - 0.10
    for p in tur_obj.data.polygons:
        c = p.center
        n = p.normal
        total_area += p.area
        mat_idx = 0
        if c.y < cannon_cut_y and abs(c.x) < 0.42:
            mat_idx = 2
        elif c.z < t_zmin + 0.14 * t_h:
            mat_idx = 1
        # TeamPaint on turret side armor cheeks
        elif (
            abs(n.x) > 0.55
            and (t_zmin + 0.16 * t_h) < c.z < (t_zmin + 0.74 * t_h)
            and (fp_ymin_loc + 0.15) < c.y < (fp_ymax_loc - 0.10)
        ):
            mat_idx = 3
        p.material_index = mat_idx
        if mat_idx == 3:
            paint_area += p.area

    pct = (paint_area / max(total_area, 1e-6)) * 100.0
    print(f"[materials] TeamPaint coverage: {pct:.2f}% ({paint_area:.2f} / {total_area:.2f} m^2)")
    return half_w, hull_h, hull_ymin


def add_accents_and_rig(hull_obj, tur_obj, deck_z, fp, half_w, hull_h, hull_ymin):
    fp_xmin, fp_xmax, fp_ymin, fp_ymax = fp
    tur_cx = (fp_xmin + fp_xmax) * 0.5
    tur_cy = (fp_ymin + fp_ymax) * 0.5

    root = common.empty("cet_titan", (0, 0, 0))
    hull_obj.parent = root

    tur_pivot = common.empty("Turret", (tur_cx, tur_cy, deck_z), parent=root)
    tur_obj.location = (0.0, 0.0, 0.0)
    tur_obj.parent = tur_pivot

    # TeamGlow strips along turret sides
    mat_tglow = common.team_glow()
    tur_body_verts = [v.co for v in tur_obj.data.vertices if v.co.y >= (fp_ymin - tur_cy)]
    tx_max = max(abs(v.x) for v in tur_body_verts) if tur_body_verts else 1.15
    tz_mid = (
        (min(v.z for v in tur_body_verts) + max(v.z for v in tur_body_verts)) * 0.45
        if tur_body_verts
        else 0.45
    )
    for sx in (-1.0, 1.0):
        common.box(
            "TurretGlowSide" + ("R" if sx > 0 else "L"),
            (0.05, 1.05, 0.06),
            loc=(sx * (tx_max * 0.96), 0.10, tz_mid),
            material=mat_tglow,
            bev=0.008,
            seg=1,
            parent=tur_pivot,
        )

    # Amber headlights placed on the actual front hull surface
    mat_amber = common.pal("cet", "accent", metallic=0.1, roughness=0.25, emissive=True, strength=2.6)
    for sx in (-1.0, 1.0):
        target_x = sx * (0.68 * half_w)
        near_verts = [
            v.co
            for v in hull_obj.data.vertices
            if abs(v.co.x - target_x) < 0.25 and 0.42 * hull_h < v.co.z < 0.72 * hull_h and v.co.y < 0.0
        ]
        if near_verts:
            front_v = min(near_verts, key=lambda p: p.y)
            lx, ly, lz = target_x, front_v.y - 0.02, front_v.z
        else:
            lx, ly, lz = target_x, hull_ymin + 0.35, 0.56 * hull_h
        common.box(
            "Headlight" + ("R" if sx > 0 else "L"),
            (0.20, 0.08, 0.10),
            loc=(lx, ly, lz),
            material=mat_amber,
            bev=0.01,
            seg=1,
            parent=hull_obj,
        )

    return root


def render_preview(root, out_png):
    scene = bpy.context.scene
    scene.render.engine = (
        "BLENDER_EEVEE_NEXT"
        if "BLENDER_EEVEE_NEXT" in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
        else "BLENDER_EEVEE"
    )
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 960

    world = bpy.data.worlds.new("PreviewW")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs[0].default_value = (0.20, 0.23, 0.28, 1.0)
        bg.inputs[1].default_value = 1.0

    tp = bpy.data.materials.get("TeamPaint")
    if tp and tp.use_nodes:
        bsdf = tp.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.12, 0.42, 0.85, 1.0)
    tg = bpy.data.materials.get("TeamGlow")
    if tg and tg.use_nodes:
        bsdf = tg.node_tree.nodes.get("Principled BSDF")
        if bsdf:
            bsdf.inputs["Base Color"].default_value = (0.20, 0.65, 1.0, 1.0)
            bsdf.inputs["Emission Color"].default_value = (0.20, 0.65, 1.0, 1.0)

    sun_data = bpy.data.lights.new("Sun", type="SUN")
    sun_data.energy = 3.2
    sun = bpy.data.objects.new("Sun", sun_data)
    sun.rotation_euler = (math.radians(42), math.radians(18), math.radians(-38))
    scene.collection.objects.link(sun)

    fill_data = bpy.data.lights.new("Fill", type="SUN")
    fill_data.energy = 1.1
    fill = bpy.data.objects.new("Fill", fill_data)
    fill.rotation_euler = (math.radians(55), 0, math.radians(145))
    scene.collection.objects.link(fill)

    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.location = (6.8, -8.5, 5.8)
    direction = Vector((0.0, -0.5, 1.2)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()

    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"[preview] Saved {out_png}")


def main():
    in_glb = parse_input_path()
    print(f"[input] {in_glb}")
    common.reset_scene()

    bpy.ops.import_scene.gltf(filepath=in_glb)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    assert len(meshes) >= 1, "No mesh imported"
    if len(meshes) > 1:
        bpy.ops.object.select_all(action="DESELECT")
        for m in meshes:
            m.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        bpy.ops.object.join()
    hull_obj = bpy.context.view_layer.objects.active or meshes[0]
    hull_obj.name = "Hull"
    for o in list(bpy.data.objects):
        if o != hull_obj:
            bpy.data.objects.remove(o, do_unlink=True)
    hull_obj.parent = None
    apply_all_transforms(hull_obj)

    clean_mesh_bmesh(hull_obj, merge_dist=0.0005)

    # Orient: long axis along Y, cannon pointing -Y
    mn, mx = bbox_world([hull_obj])
    dims = mx - mn
    if dims.x > dims.y:
        hull_obj.rotation_euler = (0.0, 0.0, math.radians(90.0))
        apply_all_transforms(hull_obj)
        mn, mx = bbox_world([hull_obj])
        dims = mx - mn

    z70 = mn.z + 0.70 * dims.z
    top_ys = [v.co.y for v in hull_obj.data.vertices if v.co.z > z70]
    ymid = (mn.y + mx.y) * 0.5
    if abs(max(top_ys) - ymid) > abs(min(top_ys) - ymid):
        hull_obj.rotation_euler = (0.0, 0.0, math.radians(180.0))
        apply_all_transforms(hull_obj)
        print("[orient] Rotated 180 deg so cannon points -Y")
    else:
        print("[orient] Cannon already points -Y")

    # Scale: target total Y ~ 8.3m, capped by max width 4.34m if width > 4.6m
    mn, mx = bbox_world([hull_obj])
    dims = mx - mn
    scale_y = 8.3 / dims.y
    s = (4.34 / dims.x) if (dims.x * scale_y > 4.6) else scale_y
    hull_obj.scale = (s, s, s)
    apply_all_transforms(hull_obj)

    # Center XY on lower hull (below 55% height), base at z=0
    mn, mx = bbox_world([hull_obj])
    dims = mx - mn
    hull_verts = [v.co for v in hull_obj.data.vertices if v.co.z < mn.z + 0.55 * dims.z]
    cx = (min(v.x for v in hull_verts) + max(v.x for v in hull_verts)) * 0.5
    cy = (min(v.y for v in hull_verts) + max(v.y for v in hull_verts)) * 0.5
    hull_obj.location = (-cx, -cy, -mn.z)
    apply_all_transforms(hull_obj)

    mn, mx = bbox_world([hull_obj])
    dims = mx - mn
    print(f"[scale] Final dims: X={dims.x:.3f}m, Y={dims.y:.3f}m, Z={dims.z:.3f}m | min={tuple(round(x,3) for x in mn)} max={tuple(round(x,3) for x in mx)}")

    # Detect turret neck & clean bisect
    deck_z, fp, ty_min, ty_max = detect_deck_and_footprint(hull_obj)
    tur_cx = (fp[0] + fp[1]) * 0.5
    tur_cy = (fp[2] + fp[3]) * 0.5
    print(f"[split] deck_z={deck_z:.3f}m | fp=({fp[0]:.3f}, {fp[1]:.3f}, {fp[2]:.3f}, {fp[3]:.3f}) | pivot=({tur_cx:.3f}, {tur_cy:.3f}, {deck_z:.3f})")

    tur_obj = separate_turret_clean(hull_obj, deck_z)
    print(f"[split] Hull faces={len(hull_obj.data.polygons)}, TurretBody faces={len(tur_obj.data.polygons)}")

    # Shift TurretBody vertices into Turret local space so TurretBody sits at (0,0,0) under Turret pivot
    for v in tur_obj.data.vertices:
        v.co.x -= tur_cx
        v.co.y -= tur_cy
        v.co.z -= deck_z
    tur_obj.data.update()

    # Decimate to <= 4000 tris total (leaving ~176 tris for glow strips & headlights)
    decimate_object(hull_obj, 2460)
    decimate_object(tur_obj, 1340)

    # Assign materials
    half_w, hull_h, hull_ymin = assign_materials(hull_obj, tur_obj, deck_z, fp)

    # Rig hierarchy & glow/headlights
    root = add_accents_and_rig(hull_obj, tur_obj, deck_z, fp, half_w, hull_h, hull_ymin)

    # Finalize smooth + weighted normal
    common.finalize(root, smooth_angle=35.0, weighted=True)

    deps = bpy.context.evaluated_depsgraph_get()
    for o in common._all_children(root):
        if o.type == "MESH":
            ev = o.evaluated_get(deps)
            me = ev.to_mesh()
            me.calc_loop_triangles()
            print(f"[tris] {o.name}: {len(me.loop_triangles)}")
            ev.to_mesh_clear()
    total_tris = common.count_tris(root)
    print(f"[tris] TOTAL: {total_tris}")

    if os.path.exists(OUT_GLB) and not os.path.exists(BACKUP_GLB):
        os.makedirs(os.path.dirname(BACKUP_GLB), exist_ok=True)
        shutil.copy2(OUT_GLB, BACKUP_GLB)
        print(f"[backup] Copied v1 GLB to {BACKUP_GLB}")

    os.makedirs(os.path.dirname(OUT_BLEND), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
    print(f"[blend] Saved {OUT_BLEND}")

    common.export_glb(root, OUT_GLB)
    print(f"[export] Exported {OUT_GLB}")

    render_preview(root, os.path.join(SCRATCH_DIR, "titan_final.png"))


if __name__ == "__main__":
    main()
