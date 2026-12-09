extends RefCounted
## Acumula formas (ModelKit.Shape) transformadas por material e gera UMA ArrayMesh com uma superfície por material.
## Uso: var b := Bake.new(); b.box(m, size, pos); ...; b.commit(parent, "Body"). OWNER: models-lib.

const Kit = preload("res://scripts/visual/ModelKit.gd")


class Acc:
	extends RefCounted
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()


var _acc: Dictionary = {}
var _order: Array[Material] = []


func _get_acc(m: Material) -> Acc:
	if _acc.has(m):
		return _acc[m]
	var a := Acc.new()
	_acc[m] = a
	_order.append(m)
	return a


func is_empty() -> bool:
	return _order.is_empty()


## Adiciona uma forma com transformação (pos, rot em graus, escala). mirror=true duplica espelhado em X.
func add(m: Material, s: Kit.Shape, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, mirror: bool = false) -> void:
	var basis := Basis.from_euler(rot_deg * (PI / 180.0)) * Basis.from_scale(scl)
	_add_xf(m, s, pos, basis)
	if mirror:
		var mb := Basis.from_scale(Vector3(-1, 1, 1)) * basis
		_add_xf(m, s, Vector3(-pos.x, pos.y, pos.z), mb)


func _add_xf(m: Material, s: Kit.Shape, pos: Vector3, basis: Basis) -> void:
	var acc: Acc = _get_acc(m)
	var nb: Basis = basis.inverse().transposed()
	var off: int = acc.v.size()
	var cnt: int = s.v.size()
	for i in cnt:
		acc.v.append(pos + basis * s.v[i])
		acc.n.append((nb * s.n[i]).normalized())
	var flip: bool = basis.determinant() < 0.0
	var ic: int = s.idx.size()
	var i2: int = 0
	while i2 < ic:
		if flip:
			acc.idx.append(s.idx[i2] + off)
			acc.idx.append(s.idx[i2 + 2] + off)
			acc.idx.append(s.idx[i2 + 1] + off)
		else:
			acc.idx.append(s.idx[i2] + off)
			acc.idx.append(s.idx[i2 + 1] + off)
			acc.idx.append(s.idx[i2 + 2] + off)
		i2 += 3


# ---- atalhos

func box(m: Material, size: Vector3, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, bev: float = 0.0, taper: Vector2 = Vector2.ONE, mirror: bool = false) -> void:
	add(m, Kit.box(size, bev, taper), pos, rot_deg, Vector3.ONE, mirror)


func frustum(m: Material, bottom: Vector2, top: Vector2, h: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, top_dz: float = 0.0, bev: float = 0.0, mirror: bool = false) -> void:
	add(m, Kit.frustum(bottom, top, h, top_dz, bev), pos, rot_deg, Vector3.ONE, mirror)


func cyl(m: Material, r_top: float, r_bot: float, h: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, segs: int = 12, smooth: bool = true, mirror: bool = false) -> void:
	add(m, Kit.cyl(r_top, r_bot, h, segs, smooth), pos, rot_deg, Vector3.ONE, mirror)


func cylb(m: Material, r: float, h: float, bev: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, segs: int = 16, mirror: bool = false) -> void:
	add(m, Kit.cyl_bev(r, h, bev, segs), pos, rot_deg, Vector3.ONE, mirror)


func ell(m: Material, rx: float, ry: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE, segs: int = 12, mirror: bool = false) -> void:
	add(m, Kit.ell(rx, ry, segs, maxi(4, segs / 2)), pos, rot_deg, scl, mirror)


func dome(m: Material, r: float, h: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, segs: int = 14, mirror: bool = false) -> void:
	add(m, Kit.dome(r, h, segs), pos, rot_deg, Vector3.ONE, mirror)


func torus(m: Material, R: float, r: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, segs: int = 20, rsegs: int = 6, mirror: bool = false) -> void:
	add(m, Kit.torus(R, r, segs, rsegs), pos, rot_deg, Vector3.ONE, mirror)


func prism(m: Material, pts: PackedVector2Array, y0: float, y1: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, scale_top: float = 1.0, mirror: bool = false) -> void:
	add(m, Kit.prism(pts, y0, y1, scale_top), pos, rot_deg, Vector3.ONE, mirror)


func ngon(m: Material, n: int, r_bot: float, r_top: float, h: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, rot: float = 0.0, mirror: bool = false) -> void:
	add(m, Kit.ngon(n, r_bot, r_top, h, rot), pos, rot_deg, Vector3.ONE, mirror)


func gem(m: Material, r: float, h: float, pos: Vector3 = Vector3.ZERO, rot_deg: Vector3 = Vector3.ZERO, sides: int = 6, tip: float = 0.0, mirror: bool = false) -> void:
	add(m, Kit.gem(r, h, sides, tip), pos, rot_deg, Vector3.ONE, mirror)


## Cria o MeshInstance3D com todas as superfícies e o anexa em `parent`.
func commit(parent: Node, node_name: String, pos: Vector3 = Vector3.ZERO, cast_shadow: bool = true) -> MeshInstance3D:
	var am := ArrayMesh.new()
	for m in _order:
		var acc: Acc = _acc[m]
		if acc.v.is_empty():
			continue
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = acc.v
		arrays[Mesh.ARRAY_NORMAL] = acc.n
		arrays[Mesh.ARRAY_INDEX] = acc.idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		am.surface_set_material(am.get_surface_count() - 1, m)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = am
	mi.position = pos
	if not cast_shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
