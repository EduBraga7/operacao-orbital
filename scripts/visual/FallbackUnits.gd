extends RefCounted
## Fallbacks procedurais de UNIDADES (um soldado por modelo de infantaria; Models monta o esquadrão).
## Estilos: CET militar (chanfros, esteiras, âmbar) / CX alienígena (curvas, cristais magenta) / VS sintético (cerâmica
## branca, anéis, luzes verdes). Frente = +Z; origem no chão (aeronaves: centro do corpo). OWNER: models-lib.

const Kit = preload("res://scripts/visual/ModelKit.gd")
const Bake = preload("res://scripts/visual/ModelBake.gd")


static func build(faction: String, model_id: String, def: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = model_id
	var cls: String = str(def.get("class", "infantry"))
	var p: Dictionary = Kit.palette(faction)
	var key: String = model_id
	if key.begins_with(faction + "_"):
		key = key.substr(faction.length() + 1)
	var done: bool = true
	match faction:
		"cet":
			done = _cet(root, p, key, cls)
		"cx":
			done = _cx(root, p, key, cls)
		"vs":
			done = _vs(root, p, key, cls)
		_:
			done = false
	if not done or root.get_child_count() == 0:
		_generic(root, p, cls)
	return root


static func _pivot(parent: Node3D, nm: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n


## ----------------------------------------------------------------------------------------------- CET

static func _cet(root: Node3D, p: Dictionary, key: String, cls: String) -> bool:
	match key:
		"riflemen":
			_cet_soldier(root, p, 0)
		"engineers":
			_cet_soldier(root, p, 1)
		"rocketeers":
			_cet_soldier(root, p, 2)
		"falcon":
			_cet_falcon(root, p)
		"titan":
			_cet_titan(root, p)
		"bastion":
			_cet_bastion(root, p)
		"wasp":
			_cet_wasp(root, p)
		"condor":
			_cet_condor(root, p)
		_:
			return false
	return true


static func _cet_soldier(root: Node3D, p: Dictionary, kind: int) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var glass: Material = p["glass"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	# pernas e botas
	b.box(dark, Vector3(0.2, 0.74, 0.26), Vector3(0.16, 0.45, 0), Vector3.ZERO, 0.04, Vector2.ONE, true)
	b.box(hull, Vector3(0.24, 0.16, 0.38), Vector3(0.16, 0.08, 0.05), Vector3.ZERO, 0.05, Vector2.ONE, true)
	b.box(hull, Vector3(0.24, 0.26, 0.3), Vector3(0.16, 0.6, 0.04), Vector3.ZERO, 0.06, Vector2.ONE, true)
	# tronco, colete e cinto
	b.box(hull, Vector3(0.62, 0.52, 0.36), Vector3(0, 1.1, 0), Vector3.ZERO, 0.08, Vector2(0.86, 0.9))
	b.box(paint, Vector3(0.5, 0.34, 0.1), Vector3(0, 1.16, 0.2), Vector3.ZERO, 0.05)
	b.box(dark, Vector3(0.56, 0.1, 0.38), Vector3(0, 0.86, 0), Vector3.ZERO, 0.03)
	b.box(acc, Vector3(0.12, 0.08, 0.04), Vector3(0, 0.88, 0.2), Vector3.ZERO, 0.01)
	# ombreiras (cor do time) e cabeça
	b.box(paint, Vector3(0.26, 0.2, 0.38), Vector3(0.42, 1.38, 0), Vector3.ZERO, 0.07, Vector2.ONE, true)
	b.ell(hull, 0.22, 0.22, Vector3(0, 1.64, 0), Vector3.ZERO, Vector3(1, 1, 1.05), 10)
	b.box(glass, Vector3(0.3, 0.1, 0.14), Vector3(0, 1.64, 0.17), Vector3.ZERO, 0.02)
	b.box(acc, Vector3(0.07, 0.05, 0.34), Vector3(0, 1.85, 0), Vector3.ZERO, 0.02)
	# mochila
	b.box(dark, Vector3(0.44, 0.52, 0.24), Vector3(0, 1.1, -0.3), Vector3.ZERO, 0.05)
	b.box(tg, Vector3(0.3, 0.05, 0.03), Vector3(0, 1.32, -0.43), Vector3.ZERO, 0.0)
	match kind:
		0:
			# fuzileiro: fuzil de assalto em ambas as mãos
			b.box(hull, Vector3(0.13, 0.46, 0.14), Vector3(0.38, 1.12, 0.14), Vector3(-55, 0, 0), 0.03, Vector2.ONE, true)
			b.box(metal, Vector3(0.1, 0.14, 0.95), Vector3(0.0, 1.14, 0.58), Vector3.ZERO, 0.03)
			b.cyl(dark, 0.025, 0.025, 0.35, Vector3(0, 1.14, 1.2), Vector3(90, 0, 0), 6)
			b.box(acc, Vector3(0.08, 0.1, 0.12), Vector3(0, 1.06, 0.3), Vector3.ZERO, 0.0)
		1:
			# engenheiro: mochila grande, ferramenta e capacete com óculos
			b.box(dark, Vector3(0.6, 0.62, 0.34), Vector3(0, 1.14, -0.36), Vector3.ZERO, 0.06)
			b.cyl(acc, 0.09, 0.09, 0.5, Vector3(0.28, 1.5, -0.4), Vector3.ZERO, 8)
			b.box(hull, Vector3(0.13, 0.46, 0.14), Vector3(0.38, 1.1, 0.16), Vector3(-65, 0, 0), 0.03, Vector2.ONE, true)
			b.box(metal, Vector3(0.1, 0.1, 0.7), Vector3(0.0, 1.06, 0.5), Vector3.ZERO, 0.03)
			b.box(acc, Vector3(0.28, 0.16, 0.12), Vector3(0, 1.04, 0.92), Vector3.ZERO, 0.03)
			b.box(acc, Vector3(0.34, 0.06, 0.3), Vector3(0, 1.8, 0.02), Vector3.ZERO, 0.02)
		2:
			# lança-mísseis: tubo no ombro
			b.cyl(dark, 0.12, 0.12, 1.3, Vector3(0.36, 1.5, 0.05), Vector3(90, 0, 0), 10)
			b.cyl(metal, 0.16, 0.12, 0.2, Vector3(0.36, 1.5, 0.72), Vector3(90, 0, 0), 10)
			b.cyl(acc, 0.13, 0.13, 0.08, Vector3(0.36, 1.5, 0.3), Vector3(90, 0, 0), 10)
			b.box(hull, Vector3(0.13, 0.46, 0.14), Vector3(-0.38, 1.12, 0.14), Vector3(-45, 0, 0), 0.03)
			b.box(dark, Vector3(0.1, 0.5, 0.1), Vector3(0.0, 1.2, 0.2), Vector3.ZERO, 0.0)
	b.commit(root, "Body")


static func _wheel(b: Bake, tire: Material, hub: Material, pos: Vector3, r: float, w: float) -> void:
	b.cyl(tire, r, r, w, pos, Vector3(0, 0, 90), 14)
	b.cyl(hub, r * 0.55, r * 0.55, w + 0.04, pos, Vector3(0, 0, 90), 10)


static func _cet_falcon(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var glass: Material = p["glass"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var rub: Material = p["rubber"]
	# chassi e carroceria
	b.box(dark, Vector3(1.7, 0.4, 3.5), Vector3(0, 0.62, 0), Vector3.ZERO, 0.08)
	b.box(hull, Vector3(1.9, 0.5, 3.0), Vector3(0, 0.98, -0.1), Vector3.ZERO, 0.14, Vector2(0.88, 0.92))
	b.box(paint, Vector3(1.5, 0.12, 1.1), Vector3(0, 1.28, 0.95), Vector3(10, 0, 0), 0.04)
	b.box(glass, Vector3(1.3, 0.38, 0.12), Vector3(0, 1.38, 0.4), Vector3(-30, 0, 0), 0.02)
	b.box(acc, Vector3(1.92, 0.07, 0.5), Vector3(0, 0.84, 1.45), Vector3.ZERO, 0.01)
	b.box(tg, Vector3(0.8, 0.07, 0.05), Vector3(0, 0.95, 1.58), Vector3.ZERO, 0.0)
	# rodas
	for z in [1.15, -1.15]:
		_wheel(b, rub, metal, Vector3(1.0, 0.48, z), 0.48, 0.42)
		_wheel(b, rub, metal, Vector3(-1.0, 0.48, z), 0.48, 0.42)
	# santo-antônio, faróis e antena
	b.cyl(metal, 0.03, 0.03, 1.2, Vector3(-0.75, 1.9, -1.2), Vector3.ZERO, 5)
	b.box(glass, Vector3(0.25, 0.14, 0.06), Vector3(0.55, 0.98, 1.75), Vector3.ZERO, 0.0, Vector2.ONE, true)
	b.box(dark, Vector3(1.4, 0.45, 0.9), Vector3(0, 1.1, -1.35), Vector3.ZERO, 0.08)
	b.commit(root, "Body")
	# torre: lança-chamas/metralhadora no teto
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 1.35, -0.55))
	var t := Bake.new()
	t.cylb(hull, 0.42, 0.28, 0.06, Vector3(0, 0.1, 0), Vector3.ZERO, 14)
	t.box(paint, Vector3(0.62, 0.4, 0.75), Vector3(0, 0.4, 0.05), Vector3.ZERO, 0.08, Vector2(0.9, 0.8))
	t.cyl(metal, 0.075, 0.075, 1.15, Vector3(0.0, 0.42, 0.9), Vector3(90, 0, 0), 8)
	t.cyl(acc, 0.11, 0.11, 0.22, Vector3(0.0, 0.42, 1.35), Vector3(90, 0, 0), 8)
	t.box(tg, Vector3(0.4, 0.05, 0.04), Vector3(0, 0.62, 0.4), Vector3.ZERO, 0.0)
	t.commit(tr, "TurretMesh")


static func _tracks(b: Bake, rub: Material, metal: Material, dark: Material, x: float, length: float, h: float, wheels: int) -> void:
	b.box(rub, Vector3(0.9, h, length), Vector3(x, h * 0.5 + 0.05, 0), Vector3.ZERO, 0.22)
	b.box(dark, Vector3(0.96, h * 0.55, length * 0.82), Vector3(x * 1.04, h * 0.62, 0), Vector3.ZERO, 0.1)
	for i in wheels:
		var z: float = (float(i) / float(wheels - 1) - 0.5) * (length - h * 0.9)
		b.cyl(metal, h * 0.36, h * 0.36, 0.98, Vector3(x, h * 0.5 + 0.05, z), Vector3(0, 0, 90), 10)


static func _cet_titan(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var glass: Material = p["glass"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var rub: Material = p["rubber"]
	_tracks(b, rub, metal, dark, 1.75, 6.0, 1.1, 6)
	_tracks(b, rub, metal, dark, -1.75, 6.0, 1.1, 6)
	b.box(hull, Vector3(3.0, 0.9, 5.6), Vector3(0, 1.0, 0), Vector3.ZERO, 0.2, Vector2(0.9, 0.9))
	b.frustum(hull, Vector2(3.0, 1.2), Vector2(2.6, 0.2), 0.7, Vector3(0, 1.55, 2.5), Vector3.ZERO, 0.0, 0.08)
	b.box(acc, Vector3(3.1, 0.08, 0.35), Vector3(0, 1.18, 2.9), Vector3.ZERO, 0.01)
	b.box(dark, Vector3(2.6, 0.5, 1.2), Vector3(0, 1.6, -2.3), Vector3.ZERO, 0.1)
	b.box(tg, Vector3(0.9, 0.08, 0.05), Vector3(0, 1.0, 2.85), Vector3.ZERO, 0.0)
	b.box(glass, Vector3(0.5, 0.18, 0.1), Vector3(0.8, 1.45, 2.6), Vector3.ZERO, 0.0, Vector2.ONE, true)
	for sx in [1.0, -1.0]:
		b.box(paint, Vector3(0.12, 0.7, 3.8), Vector3(sx * 1.55, 1.4, 0.3), Vector3.ZERO, 0.04)
	b.cyl(metal, 0.03, 0.03, 1.8, Vector3(1.2, 2.3, -2.6), Vector3.ZERO, 5)
	b.commit(root, "Body")
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 1.75, -0.2))
	var t := Bake.new()
	t.cylb(dark, 1.2, 0.3, 0.06, Vector3(0, 0.15, 0), Vector3.ZERO, 18)
	t.frustum(paint, Vector2(2.4, 3.0), Vector2(1.9, 2.0), 0.9, Vector3(0, 0.75, 0.1), Vector3.ZERO, 0.2, 0.12)
	t.box(hull, Vector3(1.3, 0.4, 0.8), Vector3(0, 0.78, 1.5), Vector3.ZERO, 0.08, Vector2(0.9, 0.7))
	t.cyl(metal, 0.17, 0.17, 3.0, Vector3(0, 0.78, 2.9), Vector3(90, 0, 0), 12)
	t.cyl(dark, 0.3, 0.3, 0.9, Vector3(0, 0.78, 1.8), Vector3(90, 0, 0), 12)
	t.cyl(acc, 0.24, 0.2, 0.3, Vector3(0, 0.78, 4.5), Vector3(90, 0, 0), 12)
	t.cyl(dark, 0.3, 0.3, 0.5, Vector3(0.7, 1.4, -0.2), Vector3.ZERO, 12)
	t.box(tg, Vector3(1.1, 0.06, 0.05), Vector3(0, 1.0, 1.45), Vector3.ZERO, 0.0)
	t.box(acc, Vector3(0.9, 0.06, 0.06), Vector3(0, 1.22, -0.9), Vector3.ZERO, 0.0)
	t.commit(tr, "TurretMesh")


static func _cet_bastion(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var rub: Material = p["rubber"]
	_tracks(b, rub, metal, dark, 1.8, 5.6, 1.0, 5)
	_tracks(b, rub, metal, dark, -1.8, 5.6, 1.0, 5)
	b.box(hull, Vector3(3.1, 0.8, 5.2), Vector3(0, 0.95, 0), Vector3.ZERO, 0.18, Vector2(0.92, 0.92))
	b.box(dark, Vector3(2.6, 0.7, 1.6), Vector3(0, 1.5, 1.7), Vector3.ZERO, 0.1)
	b.box(glass_mat(p), Vector3(1.8, 0.2, 0.1), Vector3(0, 1.62, 2.52), Vector3.ZERO, 0.0)
	# estabilizadores traseiros
	for sx in [1.0, -1.0]:
		b.box(acc, Vector3(0.3, 0.12, 1.2), Vector3(sx * 1.7, 0.55, -2.9), Vector3(0, 0, 0), 0.03)
		b.cyl(metal, 0.12, 0.12, 0.7, Vector3(sx * 1.7, 0.3, -3.4), Vector3.ZERO, 8)
	b.box(tg, Vector3(1.0, 0.07, 0.05), Vector3(0, 1.0, 2.65), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 1.4, -0.6))
	var t := Bake.new()
	t.cylb(dark, 1.15, 0.3, 0.06, Vector3(0, 0.1, 0), Vector3.ZERO, 16)
	t.box(paint, Vector3(2.3, 0.9, 2.4), Vector3(0, 0.75, -0.1), Vector3.ZERO, 0.14, Vector2(0.85, 0.85))
	# canhão longo elevado
	t.box(hull, Vector3(0.9, 0.6, 1.0), Vector3(0, 1.1, 1.0), Vector3(-25, 0, 0), 0.1)
	t.cyl(metal, 0.2, 0.2, 4.4, Vector3(0, 1.9, 2.6), Vector3(65, 0, 0), 12)
	t.cyl(dark, 0.3, 0.3, 1.3, Vector3(0, 1.45, 1.55), Vector3(65, 0, 0), 12)
	t.cyl(acc, 0.28, 0.22, 0.4, Vector3(0, 3.35, 4.3), Vector3(65, 0, 0), 12)
	t.box(acc, Vector3(1.4, 0.08, 1.4), Vector3(0, 1.22, -0.5), Vector3.ZERO, 0.02)
	t.box(tg, Vector3(1.2, 0.06, 0.05), Vector3(0, 0.95, 1.2), Vector3.ZERO, 0.0)
	t.box(dark, Vector3(1.4, 0.7, 0.6), Vector3(0, 0.9, -1.45), Vector3.ZERO, 0.06)
	t.commit(tr, "TurretMesh")


static func glass_mat(p: Dictionary) -> Material:
	return p["glass"]


static func _cet_wasp(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var glass: Material = p["glass"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	# fuselagem afilada
	b.ell(hull, 0.55, 2.4, Vector3(0, 0, 0.2), Vector3(90, 0, 0), Vector3(1.0, 1.0, 0.8), 12)
	b.dome(glass, 0.42, 0.45, Vector3(0, 0.22, 1.0), Vector3(-10, 0, 0), 10)
	b.box(paint, Vector3(0.9, 0.12, 1.6), Vector3(0, 0.38, -0.5), Vector3.ZERO, 0.04, Vector2(0.8, 0.9))
	# asas em flecha (prismas)
	var wing := PackedVector2Array([Vector2(0.4, 0.8), Vector2(2.6, -1.2), Vector2(2.6, -1.8), Vector2(0.4, -1.4)])
	b.prism(hull, wing, -0.05, 0.07, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	b.prism(acc, PackedVector2Array([Vector2(2.4, -1.1), Vector2(2.7, -1.2), Vector2(2.7, -1.9), Vector2(2.4, -1.8)]), -0.07, 0.09, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	# estabilizadores V-tail e motores
	var tail := PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.9, -0.7), Vector2(0.9, -1.0), Vector2(0.0, -0.9)])
	b.prism(dark, tail, 0.0, 0.07, Vector3(0.2, 0.2, -1.6), Vector3(0, 0, 50), 1.0, true)
	b.cyl(dark, 0.3, 0.34, 1.1, Vector3(0.0, 0.0, -2.0), Vector3(90, 0, 0), 12)
	b.cyl(tg, 0.2, 0.2, 0.08, Vector3(0.0, 0.0, -2.58), Vector3(90, 0, 0), 12)
	# foguetes sob as asas
	for x in [1.2, 1.8]:
		b.cyl(metal, 0.09, 0.09, 0.9, Vector3(x, -0.2, -0.3), Vector3(90, 0, 0), 8, true, true)
		b.cyl(acc, 0.01, 0.09, 0.2, Vector3(x, -0.2, 0.22), Vector3(90, 0, 0), 8, true, true)
	b.box(tg, Vector3(0.05, 0.04, 0.5), Vector3(2.6, 0.02, -1.5), Vector3.ZERO, 0.0, Vector2.ONE, true)
	b.commit(root, "Body")


static func _cet_condor(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var glass: Material = p["glass"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	b.ell(hull, 0.95, 3.2, Vector3(0, 0, 0), Vector3(90, 0, 0), Vector3(1.0, 1.0, 0.85), 14)
	b.dome(glass, 0.55, 0.55, Vector3(0, 0.55, 1.9), Vector3(-8, 0, 0), 10)
	b.box(paint, Vector3(1.5, 0.16, 3.0), Vector3(0, 0.8, -0.4), Vector3.ZERO, 0.06, Vector2(0.8, 0.9))
	b.box(dark, Vector3(1.2, 0.5, 1.8), Vector3(0, -0.8, -0.2), Vector3.ZERO, 0.1)
	var wing := PackedVector2Array([Vector2(0.8, 1.0), Vector2(4.6, -0.6), Vector2(4.6, -1.8), Vector2(0.8, -1.8)])
	b.prism(hull, wing, -0.1, 0.12, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	b.prism(paint, PackedVector2Array([Vector2(1.4, 0.5), Vector2(3.4, -0.2), Vector2(3.4, -0.7), Vector2(1.4, -0.7)]), 0.1, 0.16, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	b.prism(acc, PackedVector2Array([Vector2(4.2, -0.5), Vector2(4.62, -0.62), Vector2(4.62, -1.8), Vector2(4.2, -1.8)]), -0.12, 0.14, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	# quatro motores
	for x in [1.5, 2.8]:
		b.cyl(dark, 0.4, 0.46, 1.6, Vector3(x, -0.05, -1.4), Vector3(90, 0, 0), 12, true, true)
		b.cyl(metal, 0.32, 0.4, 0.5, Vector3(x, -0.05, -0.55), Vector3(90, 0, 0), 12, true, true)
		b.cyl(tg, 0.28, 0.28, 0.08, Vector3(x, -0.05, -2.22), Vector3(90, 0, 0), 12, true, true)
	# cauda
	b.prism(hull, PackedVector2Array([Vector2(0.0, -2.4), Vector2(0.05, -3.8), Vector2(-0.05, -3.8)]), 0.1, 1.9, Vector3.ZERO, Vector3.ZERO, 0.5)
	b.prism(hull, PackedVector2Array([Vector2(0.1, -3.2), Vector2(1.5, -3.8), Vector2(1.5, -4.1), Vector2(0.1, -3.9)]), 0.9, 0.98, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	# bombas externas
	for x in [0.7]:
		b.ell(acc, 0.22, 0.6, Vector3(x, -0.95, 0.4), Vector3(90, 0, 0), Vector3.ONE, 8, true)
	b.commit(root, "Body")


## ----------------------------------------------------------------------------------------------- CX

static func _cx(root: Node3D, p: Dictionary, key: String, cls: String) -> bool:
	match key:
		"stingers":
			_cx_stinger(root, p)
		"weavers":
			_cx_weaver(root, p)
		"plasma_hunters":
			_cx_hunter(root, p)
		"specter":
			_cx_specter(root, p)
		"colossus":
			_cx_colossus(root, p)
		"phase_blade":
			_cx_blade(root, p)
		"manta":
			_cx_manta(root, p)
		"devastator":
			_cx_devastator(root, p)
		_:
			return false
	return true


static func _cx_stinger(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# tronco encurvado
	b.ell(hull, 0.3, 0.62, Vector3(0, 0.98, -0.05), Vector3(38, 0, 0), Vector3(1, 1, 0.8), 10)
	b.ell(paint, 0.24, 0.5, Vector3(0, 1.12, -0.2), Vector3(38, 0, 0), Vector3(1.0, 1, 0.5), 10)
	# cabeça alongada
	b.ell(dark, 0.2, 0.28, Vector3(0, 1.38, 0.42), Vector3(70, 0, 0), Vector3(1, 1, 0.9), 10)
	b.ell(glow, 0.06, 0.06, Vector3(0.1, 1.42, 0.66), Vector3.ZERO, Vector3.ONE, 6, true)
	# pernas digitígradas
	b.cyl(dark, 0.07, 0.11, 0.65, Vector3(0.2, 0.78, -0.2), Vector3(-30, 0, -8), 6, true, true)
	b.cyl(hull, 0.04, 0.07, 0.62, Vector3(0.24, 0.32, -0.02), Vector3(32, 0, -4), 6, true, true)
	b.box(dark, Vector3(0.12, 0.08, 0.3), Vector3(0.26, 0.04, 0.12), Vector3.ZERO, 0.02, Vector2.ONE, true)
	# braços com lâminas
	b.cyl(hull, 0.05, 0.08, 0.6, Vector3(0.32, 1.12, 0.3), Vector3(70, 0, 12), 6, true, true)
	b.gem(metal, 0.07, 0.85, Vector3(0.38, 1.0, 0.78), Vector3(90, 0, 0), 4, 0.0, true)
	# espinhos dorsais com cristal
	for i in 3:
		b.gem(glow, 0.07, 0.38 - float(i) * 0.06, Vector3(0, 1.28 - float(i) * 0.1, -0.35 - float(i) * 0.18), Vector3(-40 - float(i) * 12, 0, 0), 5)
	b.cyl(acc, 0.02, 0.07, 0.7, Vector3(0, 0.82, -0.62), Vector3(-80, 0, 0), 6)
	b.box(tg, Vector3(0.06, 0.04, 0.5), Vector3(0, 1.3, -0.1), Vector3(38, 0, 0), 0.0)
	b.commit(root, "Body")


static func _cx_weaver(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# veste cônica
	b.cyl(dark, 0.12, 0.42, 1.2, Vector3(0, 0.62, 0), Vector3.ZERO, 12)
	b.cyl(hull, 0.18, 0.3, 0.55, Vector3(0, 1.18, 0), Vector3.ZERO, 12)
	b.cyl(paint, 0.2, 0.2, 0.1, Vector3(0, 0.98, 0), Vector3.ZERO, 12)
	b.ell(acc, 0.2, 0.22, Vector3(0, 1.58, 0.02), Vector3.ZERO, Vector3(0.9, 1, 1.1), 10)
	b.ell(glow, 0.12, 0.05, Vector3(0, 1.58, 0.16), Vector3(0, 0, 0), Vector3.ONE, 8)
	b.gem(glow, 0.06, 0.32, Vector3(0, 1.74, -0.06), Vector3(-25, 0, 0), 5)
	# braços e orbe de escudo flutuante
	b.cyl(hull, 0.05, 0.07, 0.5, Vector3(0.3, 1.2, 0.18), Vector3(60, 0, 20), 6, true, true)
	b.ell(glow, 0.16, 0.16, Vector3(0, 1.28, 0.55), Vector3.ZERO, Vector3.ONE, 10)
	b.torus(acc, 0.24, 0.025, Vector3(0, 1.28, 0.55), Vector3(70, 0, 0), 16, 5)
	# halo traseiro (cor do time)
	b.torus(tg, 0.42, 0.03, Vector3(0, 1.45, -0.3), Vector3(75, 0, 0), 20, 5)
	b.commit(root, "Body")


static func _cx_hunter(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.cyl(dark, 0.09, 0.13, 0.8, Vector3(0.2, 0.42, 0), Vector3.ZERO, 6, true, true)
	b.box(dark, Vector3(0.2, 0.1, 0.34), Vector3(0.2, 0.05, 0.06), Vector3.ZERO, 0.02, Vector2.ONE, true)
	b.ell(hull, 0.38, 0.5, Vector3(0, 1.2, 0), Vector3.ZERO, Vector3(1, 1, 0.8), 12)
	b.ell(paint, 0.4, 0.2, Vector3(0, 1.58, 0), Vector3.ZERO, Vector3(1, 1, 0.9), 12)
	b.ell(acc, 0.22, 0.24, Vector3(0, 1.84, 0.1), Vector3.ZERO, Vector3(0.9, 1, 1.15), 10)
	b.ell(glow, 0.07, 0.07, Vector3(0.09, 1.86, 0.3), Vector3.ZERO, Vector3.ONE, 6, true)
	b.gem(glow, 0.09, 0.5, Vector3(0.38, 1.6, -0.2), Vector3(0, 0, 20), 5, 0.0, true)
	# canhão de plasma longo no ombro
	b.cyl(metal, 0.1, 0.13, 1.4, Vector3(0.0, 1.42, 0.8), Vector3(90, 0, 0), 10)
	b.cyl(dark, 0.17, 0.17, 0.7, Vector3(0.0, 1.42, 0.2), Vector3(90, 0, 0), 10)
	b.torus(glow, 0.14, 0.03, Vector3(0, 1.42, 1.15), Vector3(90, 0, 0), 14, 5)
	b.ell(glow, 0.1, 0.1, Vector3(0, 1.42, 1.5), Vector3.ZERO, Vector3.ONE, 8)
	b.cyl(hull, 0.06, 0.09, 0.55, Vector3(0.4, 1.2, 0.3), Vector3(55, 0, 0), 6, true, true)
	b.box(tg, Vector3(0.4, 0.05, 0.04), Vector3(0, 1.4, -0.34), Vector3.ZERO, 0.0)
	b.commit(root, "Body")


static func _cx_specter(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var glass: Material = p["glass"]
	var tg: Material = p["tglow"]
	# corpo em lâmina
	b.ell(hull, 0.85, 0.5, Vector3(0, 0.95, 0), Vector3.ZERO, Vector3(1.0, 0.8, 2.1), 14)
	b.ell(paint, 0.7, 0.3, Vector3(0, 1.15, -0.15), Vector3.ZERO, Vector3(1.0, 0.7, 1.9), 12)
	b.dome(glass, 0.38, 0.35, Vector3(0, 1.1, 0.5), Vector3(-8, 0, 0), 10)
	# nariz de prisma
	b.prism(metal, PackedVector2Array([Vector2(-0.25, 1.4), Vector2(0.25, 1.4), Vector2(0.0, 2.3)]), 0.7, 1.0, Vector3.ZERO, Vector3.ZERO, 0.4)
	# pods laterais com anel antigravidade
	for s in [1.0]:
		b.ell(dark, 0.28, 0.28, Vector3(1.05, 0.7, -0.35), Vector3.ZERO, Vector3(1, 1, 2.2), 10, true)
		b.torus(glow, 0.3, 0.05, Vector3(1.05, 0.46, -0.35), Vector3.ZERO, 16, 5, true)
		b.gem(glow, 0.1, 0.55, Vector3(1.05, 0.95, -0.8), Vector3(-35, 0, 12), 5, 0.0, true)
		b.box(hull, Vector3(0.6, 0.06, 0.4), Vector3(0.75, 0.82, -0.3), Vector3.ZERO, 0.02, Vector2.ONE, true)
	# aletas de cristal na traseira
	b.gem(acc, 0.12, 0.9, Vector3(0, 1.2, -1.6), Vector3(-70, 0, 0), 5)
	b.box(tg, Vector3(0.7, 0.04, 0.05), Vector3(0, 0.95, 1.12), Vector3.ZERO, 0.0)
	b.cyl(dark, 0.45, 0.5, 0.08, Vector3(0, 0.42, 0), Vector3.ZERO, 16)
	b.commit(root, "Body")
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 1.3, -0.2))
	var t := Bake.new()
	t.ell(metal, 0.22, 0.18, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 8)
	t.cyl(glow, 0.04, 0.06, 0.7, Vector3(0, 0.05, 0.45), Vector3(90, 0, 0), 6)
	t.commit(tr, "TurretMesh")


static func _cx_colossus(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# quatro patas articuladas
	for sz in [1.0, -1.0]:
		var zf: float = sz * 1.9
		b.cyl(dark, 0.24, 0.34, 2.3, Vector3(2.0, 2.5, zf), Vector3(0, 0, 32), 8, true, true)
		b.ell(metal, 0.4, 0.4, Vector3(1.5, 3.35, zf), Vector3.ZERO, Vector3.ONE, 8, true)
		b.cyl(hull, 0.14, 0.26, 2.6, Vector3(2.6, 1.15, zf), Vector3(0, 0, -12), 8, true, true)
		b.gem(acc, 0.35, 0.5, Vector3(2.75, 0.0, zf), Vector3(180, 0, 0), 6, 0.0, true)
		b.gem(metal, 0.1, 0.5, Vector3(2.75, 0.0, zf + sz * 0.3), Vector3(180, 0, 0), 4, 0.0, true)
	# corpo principal
	b.ell(hull, 1.9, 1.15, Vector3(0, 3.6, 0), Vector3.ZERO, Vector3(1.0, 0.82, 1.55), 16)
	b.ell(paint, 1.7, 0.8, Vector3(0, 4.15, -0.4), Vector3.ZERO, Vector3(1.0, 0.7, 1.6), 14)
	b.ell(dark, 1.2, 0.8, Vector3(0, 3.2, 0.2), Vector3.ZERO, Vector3(1.0, 0.9, 2.0), 12)
	# crista de cristais nas costas
	for i in 5:
		var z: float = -2.4 + float(i) * 0.75
		b.gem(glow, 0.2, 1.0 + 0.2 * sin(float(i) * 1.7), Vector3(0, 4.35, z), Vector3(-15, 0, 0), 5)
		b.gem(acc, 0.16, 0.7, Vector3(0.7, 4.1, z + 0.2), Vector3(-10, 0, 25), 5, 0.0, true)
	b.box(tg, Vector3(1.6, 0.1, 0.06), Vector3(0, 3.2, 2.95), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	# cabeça-canhão térmico
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 4.5, 1.3))
	var t := Bake.new()
	t.ell(hull, 0.75, 0.6, Vector3(0, 0.1, 0), Vector3.ZERO, Vector3(1, 1, 1.2), 12)
	t.cyl(metal, 0.3, 0.42, 1.9, Vector3(0, 0.2, 1.4), Vector3(90, 0, 0), 12)
	t.torus(glow, 0.38, 0.07, Vector3(0, 0.2, 1.0), Vector3(90, 0, 0), 16, 5)
	t.torus(glow, 0.34, 0.06, Vector3(0, 0.2, 1.8), Vector3(90, 0, 0), 16, 5)
	t.ell(glow, 0.28, 0.28, Vector3(0, 0.2, 2.35), Vector3.ZERO, Vector3.ONE, 10)
	t.gem(acc, 0.12, 0.7, Vector3(0.4, 0.6, -0.3), Vector3(-30, 0, 15), 5, 0.0, true)
	t.commit(tr, "TurretMesh")


static func _cx_blade(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.ell(hull, 0.9, 0.5, Vector3(0, 1.0, 0), Vector3.ZERO, Vector3(1, 0.85, 1.7), 14)
	b.ell(paint, 0.7, 0.3, Vector3(0, 1.25, -0.2), Vector3.ZERO, Vector3(1, 0.7, 1.6), 12)
	# duas lâminas frontais (prismas) + lâmina central de cristal
	var blade := PackedVector2Array([Vector2(0.15, 0.8), Vector2(0.95, 0.4), Vector2(0.3, 3.2)])
	b.prism(metal, blade, 0.75, 0.88, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	b.prism(acc, PackedVector2Array([Vector2(0.2, 0.9), Vector2(0.7, 0.6), Vector2(0.3, 2.9)]), 0.88, 0.95, Vector3.ZERO, Vector3.ZERO, 0.6, true)
	b.gem(glow, 0.14, 1.5, Vector3(0, 0.9, 1.4), Vector3(90, 0, 0), 5, 0.0)
	# asas traseiras em foice
	b.prism(dark, PackedVector2Array([Vector2(0.7, -0.6), Vector2(1.9, -1.9), Vector2(1.0, -1.9)]), 0.95, 1.05, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	b.gem(glow, 0.1, 0.9, Vector3(1.6, 1.0, -1.7), Vector3(-60, 0, -20), 5, 0.0, true)
	# anel de salto (gira)
	b.cyl(dark, 0.45, 0.5, 0.08, Vector3(0, 0.45, 0), Vector3.ZERO, 16)
	b.box(tg, Vector3(0.6, 0.05, 0.05), Vector3(0, 1.1, 1.2), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	var ring := _pivot(root, "Spin_Rift", Vector3(0, 0.4, 0))
	var r := Bake.new()
	r.torus(glow, 0.95, 0.06, Vector3.ZERO, Vector3.ZERO, 24, 5)
	r.gem(glow, 0.06, 0.3, Vector3(0.95, 0, 0), Vector3(0, 0, -90), 4)
	r.gem(glow, 0.06, 0.3, Vector3(-0.95, 0, 0), Vector3(0, 0, 90), 4)
	r.gem(glow, 0.06, 0.3, Vector3(0, 0, 0.95), Vector3(90, 0, 0), 4)
	r.gem(glow, 0.06, 0.3, Vector3(0, 0, -0.95), Vector3(-90, 0, 0), 4)
	r.commit(ring, "Mesh")


static func _cx_manta(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.ell(hull, 0.8, 0.5, Vector3(0, 0, 0.1), Vector3.ZERO, Vector3(1.0, 0.7, 2.2), 14)
	b.ell(paint, 0.6, 0.3, Vector3(0, 0.22, -0.2), Vector3.ZERO, Vector3(1.0, 0.6, 2.0), 12)
	# asas largas arredondadas
	b.prism(hull, PackedVector2Array([Vector2(0.4, 1.2), Vector2(2.2, 0.4), Vector2(3.5, -0.8), Vector2(3.2, -1.4), Vector2(0.5, -1.2)]), -0.07, 0.1, Vector3.ZERO, Vector3.ZERO, 0.9, true)
	b.prism(acc, PackedVector2Array([Vector2(1.0, 0.9), Vector2(2.3, 0.3), Vector2(3.2, -0.6), Vector2(1.2, -0.7)]), 0.1, 0.16, Vector3.ZERO, Vector3.ZERO, 0.8, true)
	b.gem(glow, 0.07, 1.0, Vector3(3.4, 0.0, -1.0), Vector3(-90, 0, 0), 5, 0.0, true)
	# cauda e cristal de proa
	b.cyl(metal, 0.02, 0.14, 2.2, Vector3(0, 0.0, -2.4), Vector3(-90, 0, 0), 6)
	b.gem(glow, 0.18, 0.9, Vector3(0, -0.05, 1.5), Vector3(90, 0, 0), 5)
	# bolsões de bomba sob o corpo
	for z in [0.3, -0.5]:
		b.ell(dark, 0.3, 0.3, Vector3(0.55, -0.32, z), Vector3.ZERO, Vector3.ONE, 8, true)
		b.ell(glow, 0.14, 0.14, Vector3(0.55, -0.5, z), Vector3.ZERO, Vector3.ONE, 6, true)
	b.box(tg, Vector3(0.05, 0.04, 1.4), Vector3(0.5, 0.26, 0.3), Vector3.ZERO, 0.0, Vector2.ONE, true)
	b.commit(root, "Body")


static func _cx_devastator(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.ell(hull, 1.3, 0.8, Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.0, 0.8, 2.3), 16)
	b.ell(paint, 1.0, 0.5, Vector3(0, 0.4, -0.3), Vector3.ZERO, Vector3(1.0, 0.6, 2.1), 14)
	b.ell(dark, 0.9, 0.5, Vector3(0, -0.45, 0.3), Vector3.ZERO, Vector3(1.0, 0.8, 2.0), 12)
	# asas-foice enormes
	b.prism(hull, PackedVector2Array([Vector2(0.9, 1.5), Vector2(3.0, 0.5), Vector2(4.6, -1.6), Vector2(3.4, -1.2), Vector2(1.0, -1.0)]), -0.1, 0.14, Vector3.ZERO, Vector3.ZERO, 0.85, true)
	b.prism(acc, PackedVector2Array([Vector2(1.4, 1.0), Vector2(3.0, 0.2), Vector2(3.6, -0.7), Vector2(1.5, -0.6)]), 0.14, 0.22, Vector3.ZERO, Vector3.ZERO, 0.8, true)
	for sx in [1.0, -1.0]:
		b.gem(glow, 0.12, 1.4, Vector3(sx * 4.4, 0.0, -1.5), Vector3(-90, 0, 0), 5)
		b.gem(glow, 0.09, 1.0, Vector3(sx * 3.2, 0.0, 0.2), Vector3(90, 0, 0), 5)
	# cristal-cidadela central
	b.gem(glow, 0.45, 1.8, Vector3(0, 0.55, 0.4), Vector3(0, 0, 0), 6)
	b.gem(acc, 0.3, 1.3, Vector3(0.6, 0.5, -0.5), Vector3(-10, 0, 20), 5, 0.0, true)
	b.cyl(metal, 0.02, 0.2, 3.0, Vector3(0, 0.0, -4.0), Vector3(-90, 0, 0), 6)
	b.box(tg, Vector3(0.06, 0.05, 2.0), Vector3(0.9, 0.55, 0.2), Vector3.ZERO, 0.0, Vector2.ONE, true)
	b.commit(root, "Body")
	var ring := _pivot(root, "Spin_Ring", Vector3(0, -0.7, 0.2))
	var r := Bake.new()
	r.torus(glow, 1.1, 0.07, Vector3.ZERO, Vector3.ZERO, 24, 5)
	r.torus(tg, 0.7, 0.05, Vector3.ZERO, Vector3.ZERO, 20, 5)
	r.commit(ring, "Mesh")


## ----------------------------------------------------------------------------------------------- VS

static func _vs(root: Node3D, p: Dictionary, key: String, cls: String) -> bool:
	match key:
		"sentinels":
			_vs_sentinel(root, p)
		"menders":
			_vs_mender(root, p)
		"lancers":
			_vs_lancer(root, p)
		"strider":
			_vs_strider(root, p)
		"monolith":
			_vs_monolith(root, p)
		"swarmer":
			_vs_swarmer(root, p)
		"prism":
			_vs_prism(root, p)
		"ark":
			_vs_ark(root, p)
		"drone":
			_vs_drone(root, p)
		"ghost_tower":
			_vs_ghost_tower(root, p)
		_:
			return false
	return true


static func _vs_sentinel(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# pernas finas e pés
	b.cyl(dark, 0.05, 0.07, 0.9, Vector3(0.14, 0.5, 0.0), Vector3.ZERO, 8, true, true)
	b.ell(hull, 0.1, 0.06, Vector3(0.14, 0.06, 0.04), Vector3.ZERO, Vector3(1, 1, 1.8), 8, true)
	b.ell(hull, 0.09, 0.14, Vector3(0.14, 0.96, 0), Vector3.ZERO, Vector3.ONE, 8, true)
	# torso-cápsula
	b.ell(hull, 0.3, 0.42, Vector3(0, 1.28, 0), Vector3.ZERO, Vector3(1, 1, 0.8), 12)
	b.ell(paint, 0.22, 0.2, Vector3(0, 1.38, 0.1), Vector3.ZERO, Vector3(1.0, 1, 0.8), 10)
	b.torus(tg, 0.22, 0.03, Vector3(0, 1.02, 0), Vector3.ZERO, 14, 5)
	# cabeça com um olho
	b.ell(hull, 0.2, 0.17, Vector3(0, 1.78, 0.02), Vector3.ZERO, Vector3.ONE, 10)
	b.ell(glow, 0.1, 0.08, Vector3(0, 1.78, 0.14), Vector3.ZERO, Vector3(1, 0.8, 0.5), 8)
	b.torus(acc, 0.17, 0.02, Vector3(0, 1.62, 0), Vector3.ZERO, 12, 4)
	# braços e canhões flutuantes
	b.cyl(dark, 0.04, 0.05, 0.5, Vector3(0.38, 1.25, 0.1), Vector3(40, 0, 10), 6, true, true)
	b.box(metal, Vector3(0.1, 0.12, 0.7), Vector3(0.36, 1.12, 0.5), Vector3.ZERO, 0.03, Vector2.ONE, true)
	b.cyl(glow, 0.03, 0.03, 0.12, Vector3(0.36, 1.12, 0.9), Vector3(90, 0, 0), 6, true, true)
	b.box(acc, Vector3(0.28, 0.06, 0.2), Vector3(0, 1.62, -0.25), Vector3.ZERO, 0.01)
	b.commit(root, "Body")


static func _vs_mender(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# corpo esférico em coluna única + base hover
	b.cyl(dark, 0.1, 0.26, 0.5, Vector3(0, 0.3, 0), Vector3.ZERO, 12)
	b.torus(tg, 0.3, 0.04, Vector3(0, 0.1, 0), Vector3.ZERO, 16, 5)
	b.ell(hull, 0.46, 0.5, Vector3(0, 1.0, 0), Vector3.ZERO, Vector3.ONE, 14)
	b.ell(paint, 0.3, 0.22, Vector3(0, 1.32, 0.18), Vector3.ZERO, Vector3(1, 1, 0.7), 10)
	b.box(glow, Vector3(0.28, 0.07, 0.04), Vector3(0, 1.0, 0.46), Vector3.ZERO, 0.0)
	b.box(glow, Vector3(0.07, 0.28, 0.04), Vector3(0, 1.0, 0.46), Vector3.ZERO, 0.0)
	b.ell(acc, 0.18, 0.15, Vector3(0, 1.62, 0), Vector3.ZERO, Vector3.ONE, 10)
	b.ell(glow, 0.09, 0.07, Vector3(0, 1.62, 0.12), Vector3.ZERO, Vector3(1, 0.8, 0.5), 8)
	# quatro braços com emissores de nanites
	for x in [0.5]:
		b.cyl(metal, 0.04, 0.06, 0.6, Vector3(x, 1.1, 0.1), Vector3(35, 0, 55), 6, true, true)
		b.ell(glow, 0.09, 0.09, Vector3(0.75, 0.88, 0.38), Vector3.ZERO, Vector3.ONE, 8, true)
		b.cyl(metal, 0.04, 0.06, 0.55, Vector3(x * 0.9, 1.35, -0.1), Vector3(-20, 0, 30), 6, true, true)
		b.ell(glow, 0.08, 0.08, Vector3(0.78, 1.55, -0.2), Vector3.ZERO, Vector3.ONE, 8, true)
	b.commit(root, "Body")


static func _vs_lancer(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.cyl(dark, 0.04, 0.06, 1.0, Vector3(0.12, 0.52, 0), Vector3.ZERO, 8, true, true)
	b.ell(hull, 0.09, 0.05, Vector3(0.12, 0.05, 0.05), Vector3.ZERO, Vector3(1, 1, 2), 8, true)
	b.ell(hull, 0.26, 0.45, Vector3(0, 1.3, 0), Vector3.ZERO, Vector3(1, 1, 0.75), 12)
	b.ell(paint, 0.2, 0.22, Vector3(0, 1.42, 0.08), Vector3.ZERO, Vector3(1, 1, 0.8), 10)
	b.ell(hull, 0.15, 0.2, Vector3(0, 1.88, 0.0), Vector3.ZERO, Vector3.ONE, 10)
	b.box(glow, Vector3(0.18, 0.04, 0.05), Vector3(0, 1.9, 0.13), Vector3.ZERO, 0.0)
	# aletas-capa
	b.prism(acc, PackedVector2Array([Vector2(-0.2, -0.2), Vector2(0.2, -0.2), Vector2(0.0, -0.85)]), 0.9, 1.5, Vector3.ZERO, Vector3.ZERO, 0.4)
	b.torus(tg, 0.2, 0.03, Vector3(0, 1.6, 0), Vector3.ZERO, 14, 5)
	# lança fotônica longa
	b.cyl(metal, 0.035, 0.035, 2.5, Vector3(0.32, 1.22, 0.55), Vector3(90, 0, 0), 8)
	b.cyl(acc, 0.06, 0.06, 0.5, Vector3(0.32, 1.22, 0.1), Vector3(90, 0, 0), 8)
	b.gem(glow, 0.07, 0.4, Vector3(0.32, 1.22, 1.75), Vector3(90, 0, 0), 6)
	b.cyl(dark, 0.03, 0.04, 0.55, Vector3(0.3, 1.2, 0.2), Vector3(60, 0, 0), 6)
	b.commit(root, "Body")


static func _vs_strider(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# casulo central
	b.ell(hull, 0.95, 0.65, Vector3(0, 1.55, 0), Vector3.ZERO, Vector3(1.0, 0.85, 1.45), 14)
	b.ell(paint, 0.7, 0.35, Vector3(0, 1.95, -0.1), Vector3.ZERO, Vector3(1.0, 0.7, 1.4), 12)
	b.ell(dark, 0.5, 0.3, Vector3(0, 1.2, 0.2), Vector3.ZERO, Vector3(1.0, 0.7, 1.7), 10)
	for x in [-0.25, 0.0, 0.25]:
		b.ell(glow, 0.09, 0.09, Vector3(x, 1.65, 1.2), Vector3.ZERO, Vector3.ONE, 6)
	# 6 pernas de aranha (2 segmentos)
	for i in 3:
		var z: float = 0.9 - float(i) * 0.85
		var sp: float = 28.0 - float(i) * 10.0
		b.cyl(metal, 0.06, 0.09, 1.7, Vector3(1.35, 1.95, z), Vector3(0, -float(i) * 6.0 + 6.0, -58), 8, true, true)
		b.cyl(dark, 0.04, 0.06, 2.0, Vector3(2.3, 0.95, z), Vector3(0, -float(i) * 6.0 + 6.0, 20), 8, true, true)
		b.ell(acc, 0.12, 0.12, Vector3(1.8, 2.4, z), Vector3.ZERO, Vector3.ONE, 8, true)
		b.cyl(acc, 0.01, 0.06, 0.2, Vector3(2.72, 0.05, z), Vector3.ZERO, 6, true, true)
		sp = sp
	b.box(tg, Vector3(0.9, 0.06, 0.05), Vector3(0, 1.28, 1.35), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 2.35, 0.1))
	var t := Bake.new()
	t.ell(hull, 0.3, 0.2, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, 10)
	t.cyl(metal, 0.05, 0.07, 0.9, Vector3(0, 0.05, 0.6), Vector3(90, 0, 0), 8)
	t.ell(glow, 0.07, 0.07, Vector3(0, 0.05, 1.06), Vector3.ZERO, Vector3.ONE, 6)
	t.commit(tr, "TurretMesh")


static func _vs_monolith(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# quatro pés/esteiras de grafite
	for sx in [1.0, -1.0]:
		for sz in [1.0, -1.0]:
			b.box(dark, Vector3(1.0, 0.9, 2.2), Vector3(sx * 2.0, 0.55, sz * 1.9), Vector3.ZERO, 0.2)
			b.box(acc, Vector3(1.04, 0.1, 2.0), Vector3(sx * 2.0, 1.02, sz * 1.9), Vector3.ZERO, 0.02)
	b.box(dark, Vector3(3.8, 0.7, 5.6), Vector3(0, 1.35, 0), Vector3.ZERO, 0.2)
	b.box(hull, Vector3(3.4, 1.6, 5.0), Vector3(0, 2.4, 0), Vector3.ZERO, 0.2, Vector2(0.9, 0.9))
	b.box(paint, Vector3(2.6, 0.2, 3.4), Vector3(0, 3.35, -0.4), Vector3.ZERO, 0.08)
	b.box(acc, Vector3(3.5, 0.08, 0.3), Vector3(0, 2.3, 2.55), Vector3.ZERO, 0.0)
	b.box(tg, Vector3(2.4, 0.08, 0.06), Vector3(0, 3.0, 2.5), Vector3.ZERO, 0.0)
	b.box(glow, Vector3(0.1, 1.1, 0.05), Vector3(1.3, 2.4, 2.52), Vector3.ZERO, 0.0, Vector2.ONE, true)
	b.commit(root, "Body")
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 3.5, 0.2))
	var t := Bake.new()
	t.cylb(dark, 1.0, 0.3, 0.05, Vector3(0, 0.15, 0), Vector3.ZERO, 16)
	t.box(hull, Vector3(1.5, 0.9, 1.7), Vector3(0, 0.75, 0.0), Vector3.ZERO, 0.14, Vector2(0.8, 0.8))
	# emissor desintegrador: prato + lente
	t.cyl(metal, 0.8, 0.45, 0.7, Vector3(0, 0.85, 1.3), Vector3(90, 0, 0), 16)
	t.torus(acc, 0.8, 0.07, Vector3(0, 0.85, 1.65), Vector3(90, 0, 0), 20, 5)
	t.ell(glow, 0.38, 0.38, Vector3(0, 0.85, 1.4), Vector3.ZERO, Vector3(1, 1, 0.8), 12)
	t.box(tg, Vector3(1.0, 0.06, 0.05), Vector3(0, 0.45, 0.9), Vector3.ZERO, 0.0)
	t.commit(tr, "TurretMesh")


static func _vs_swarmer(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# esteiras segmentadas esféricas (4 rodas-esfera) + casco largo
	for sx in [1.0, -1.0]:
		for z in [1.9, 0.0, -1.9]:
			b.ell(dark, 0.62, 0.62, Vector3(sx * 1.85, 0.7, z), Vector3.ZERO, Vector3.ONE, 10)
			b.torus(acc, 0.6, 0.05, Vector3(sx * 1.85 + sx * 0.2, 0.7, z), Vector3(0, 0, 90), 14, 4)
	b.box(hull, Vector3(2.9, 1.0, 5.6), Vector3(0, 1.3, 0), Vector3.ZERO, 0.25, Vector2(0.88, 0.9))
	b.box(paint, Vector3(2.4, 0.3, 4.4), Vector3(0, 1.9, 0), Vector3.ZERO, 0.1)
	# baias de drones (3 portas)
	for z in [1.3, 0.0, -1.3]:
		b.box(dark, Vector3(1.8, 0.1, 0.9), Vector3(0, 2.07, z), Vector3.ZERO, 0.03)
		b.box(glow, Vector3(1.4, 0.04, 0.12), Vector3(0, 2.13, z), Vector3.ZERO, 0.0)
	b.dome(hull, 0.7, 0.55, Vector3(0, 2.05, 2.2), Vector3.ZERO, 10)
	b.box(tg, Vector3(1.8, 0.06, 0.05), Vector3(0, 1.1, 2.85), Vector3.ZERO, 0.0)
	b.cyl(metal, 0.04, 0.04, 1.4, Vector3(-1.0, 2.5, -2.2), Vector3.ZERO, 5)
	b.commit(root, "Body")
	var tr: Node3D = _pivot(root, "Turret", Vector3(0, 2.7, -0.8))
	var t := Bake.new()
	t.ell(hull, 0.35, 0.25, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 8)
	t.ell(glow, 0.12, 0.12, Vector3(0, 0.05, 0.32), Vector3.ZERO, Vector3.ONE, 6)
	t.commit(tr, "TurretMesh")
	var ring := _pivot(root, "Spin_Dish", Vector3(0, 2.35, -1.9))
	var r := Bake.new()
	r.cyl(metal, 0.5, 0.05, 0.15, Vector3(0, 0.15, 0), Vector3.ZERO, 12)
	r.cyl(acc, 0.03, 0.03, 0.4, Vector3(0, 0.3, 0), Vector3.ZERO, 6)
	r.commit(ring, "Mesh")


static func _vs_prism(root: Node3D, p: Dictionary) -> void:
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# dois cones (octaedro) alongados: ponta da frente e popa
	var c := Bake.new()
	c.add(hull, Kit.cyl(0.0, 0.75, 1.6, 4, false), Vector3(0, 0, 0.8), Vector3(90, 0, 0))
	c.add(paint, Kit.cyl(0.0, 0.75, 2.0, 4, false), Vector3(0, 0, -1.0), Vector3(-90, 0, 0))
	c.add(glow, Kit.cyl(0.0, 0.3, 0.7, 4, false), Vector3(0, 0, 1.1), Vector3(90, 0, 0))
	# asas pequenas em losango
	c.prism(dark, PackedVector2Array([Vector2(0.5, 0.4), Vector2(2.4, -0.6), Vector2(0.5, -1.0)]), -0.04, 0.06, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	c.box(tg, Vector3(0.05, 0.05, 1.0), Vector3(1.4, 0.04, -0.4), Vector3(0, 20, 0), 0.0, Vector2.ONE, true)
	c.gem(acc, 0.08, 0.6, Vector3(2.4, 0.0, -0.6), Vector3(90, 0, 0), 4, 0.0, true)
	c.commit(root, "Body")
	var ring := _pivot(root, "Spin_Ring", Vector3(0, 0, 0.0))
	var r := Bake.new()
	r.torus(metal, 0.95, 0.05, Vector3.ZERO, Vector3(90, 0, 0), 24, 5)
	r.torus(glow, 0.8, 0.03, Vector3(0, 0, 0.0), Vector3(90, 0, 0), 24, 4)
	r.commit(ring, "Mesh")


static func _vs_ark(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	# núcleo esférico em anel gravitacional
	b.ell(hull, 1.3, 1.1, Vector3(0, 0, 0), Vector3.ZERO, Vector3(1.0, 0.8, 1.9), 16)
	b.ell(paint, 1.0, 0.6, Vector3(0, 0.45, -0.2), Vector3.ZERO, Vector3(1.0, 0.6, 1.9), 14)
	b.torus(acc, 1.9, 0.12, Vector3(0, 0, 0.2), Vector3.ZERO, 28, 6)
	b.torus(dark, 1.9, 0.2, Vector3(0, -0.1, 0.2), Vector3.ZERO, 28, 6)
	# quatro braços com emissores gravitacionais
	for i in 4:
		var a: float = float(i) * PI * 0.5 + PI * 0.25
		var dx: float = cos(a) * 1.9
		var dz: float = sin(a) * 1.9 + 0.2
		b.box(metal, Vector3(0.3, 0.2, 1.1), Vector3(dx * 0.5, 0.0, 0.2 + (dz - 0.2) * 0.5), Vector3(0, -rad_to_deg(a) + 90.0, 0), 0.04)
		b.ell(glow, 0.3, 0.3, Vector3(dx, -0.35, dz), Vector3.ZERO, Vector3.ONE, 10)
		b.cyl(dark, 0.28, 0.2, 0.5, Vector3(dx, 0.0, dz), Vector3.ZERO, 10)
	b.gem(glow, 0.4, 1.6, Vector3(0, 0.4, 0.4), Vector3.ZERO, 6)
	b.cyl(metal, 0.05, 0.4, 2.0, Vector3(0, -0.1, -2.4), Vector3(-90, 0, 0), 8)
	b.box(tg, Vector3(0.06, 0.05, 1.6), Vector3(0.8, 0.8, 0.0), Vector3.ZERO, 0.0, Vector2.ONE, true)
	b.commit(root, "Body")
	var ring := _pivot(root, "Spin_Ring", Vector3(0, -0.5, 0.2))
	var r := Bake.new()
	r.torus(glow, 1.5, 0.06, Vector3.ZERO, Vector3.ZERO, 26, 5)
	r.torus(tg, 1.2, 0.05, Vector3.ZERO, Vector3.ZERO, 22, 5)
	r.commit(ring, "Mesh")


static func _vs_drone(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var acc: Material = p["accent"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.ell(hull, 0.38, 0.3, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1, 1.3), 10)
	b.ell(glow, 0.14, 0.1, Vector3(0, 0.02, 0.4), Vector3.ZERO, Vector3(1, 1, 0.6), 8)
	b.prism(dark, PackedVector2Array([Vector2(0.2, 0.2), Vector2(0.95, -0.3), Vector2(0.2, -0.45)]), -0.02, 0.03, Vector3.ZERO, Vector3.ZERO, 1.0, true)
	b.cyl(acc, 0.03, 0.03, 0.4, Vector3(0.18, -0.12, 0.45), Vector3(90, 0, 0), 6, true, true)
	b.torus(tg, 0.3, 0.03, Vector3(0, 0, -0.05), Vector3.ZERO, 12, 4)
	b.commit(root, "Body")


static func _vs_ghost_tower(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	var ghost: StandardMaterial3D = Kit.mat(Color(0.75, 1.0, 0.85, 0.5), 0.0, 0.2, Color(0.4, 1.0, 0.65), 1.2)
	var dark: Material = p["dark"]
	var glow: Material = p["glow"]
	var tg: Material = p["tglow"]
	b.cyl(dark, 0.7, 0.9, 0.3, Vector3(0, 0.15, 0), Vector3.ZERO, 8)
	b.cyl(ghost, 0.3, 0.55, 2.6, Vector3(0, 1.5, 0), Vector3.ZERO, 8)
	b.gem(ghost, 0.3, 1.3, Vector3(0, 2.7, 0), Vector3.ZERO, 6)
	b.ell(glow, 0.22, 0.22, Vector3(0, 2.2, 0), Vector3.ZERO, Vector3.ONE, 8)
	b.torus(tg, 0.5, 0.04, Vector3(0, 0.5, 0), Vector3.ZERO, 14, 4)
	b.commit(root, "Body")
	var ring := _pivot(root, "Spin_Ring", Vector3(0, 1.8, 0))
	var r := Bake.new()
	r.torus(glow, 0.8, 0.05, Vector3.ZERO, Vector3(80, 0, 0), 20, 4)
	r.commit(ring, "Mesh")
	var ring2 := _pivot(root, "Spin_RingRev", Vector3(0, 1.3, 0))
	var r2 := Bake.new()
	r2.torus(tg, 0.6, 0.04, Vector3.ZERO, Vector3(-75, 0, 0), 20, 4)
	r2.commit(ring2, "Mesh")


## ----------------------------------------------------------------------------------------------- genérico

static func _generic(root: Node3D, p: Dictionary, cls: String) -> void:
	for c in root.get_children():
		root.remove_child(c)
		c.free()
	var b := Bake.new()
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glass: Material = p["glass"]
	match cls:
		"aircraft":
			b.ell(hull, 0.6, 2.0, Vector3.ZERO, Vector3(90, 0, 0), Vector3.ONE, 12)
			b.prism(paint, PackedVector2Array([Vector2(0.3, 0.6), Vector2(2.4, -1.0), Vector2(0.3, -1.2)]), -0.05, 0.07, Vector3.ZERO, Vector3.ZERO, 1.0, true)
			b.box(tg, Vector3(0.4, 0.05, 0.05), Vector3(0, 0.3, 0.8), Vector3.ZERO, 0.0)
		"vehicle":
			b.box(hull, Vector3(2.0, 0.9, 3.6), Vector3(0, 0.8, 0), Vector3.ZERO, 0.15, Vector2(0.9, 0.9))
			b.box(dark, Vector3(0.5, 0.5, 3.6), Vector3(1.1, 0.35, 0), Vector3.ZERO, 0.1, Vector2.ONE, true)
			b.box(paint, Vector3(1.2, 0.5, 1.4), Vector3(0, 1.45, -0.2), Vector3.ZERO, 0.1)
			b.cyl(acc, 0.1, 0.1, 1.6, Vector3(0, 1.5, 1.0), Vector3(90, 0, 0), 8)
			b.box(tg, Vector3(0.8, 0.06, 0.05), Vector3(0, 0.85, 1.8), Vector3.ZERO, 0.0)
		_:
			b.box(dark, Vector3(0.2, 0.8, 0.26), Vector3(0.16, 0.4, 0), Vector3.ZERO, 0.04, Vector2.ONE, true)
			b.box(hull, Vector3(0.6, 0.55, 0.34), Vector3(0, 1.1, 0), Vector3.ZERO, 0.07)
			b.box(paint, Vector3(0.26, 0.2, 0.36), Vector3(0.42, 1.38, 0), Vector3.ZERO, 0.06, Vector2.ONE, true)
			b.ell(hull, 0.2, 0.2, Vector3(0, 1.64, 0), Vector3.ZERO, Vector3.ONE, 10)
			b.box(glass, Vector3(0.26, 0.08, 0.12), Vector3(0, 1.64, 0.15), Vector3.ZERO, 0.0)
			b.box(tg, Vector3(0.3, 0.05, 0.03), Vector3(0, 1.3, -0.2), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
