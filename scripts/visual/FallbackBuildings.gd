extends RefCounted
## Fallbacks procedurais de PRÉDIOS, BASES (hub), TORRETAS e PLATAFORMAS DE SLOT, por facção e papel.
## Pegada ~6,5 m (cabe na plataforma de 8 m); base ~14 m com T2_*/T3_*; torretas ~3 m com pivô "Head".
## Nós "Spin_*"/"Bob_*" são animados por Models. Peças "T2_*" aparecem ao melhorar o prédio. OWNER: models-lib.

const Kit = preload("res://scripts/visual/ModelKit.gd")
const Bake = preload("res://scripts/visual/ModelBake.gd")


static func _pivot(parent: Node3D, nm: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n


## Cria um nó filho com uma malha assada (parte animável/condicional).
static func _part(root: Node3D, nm: String, pos: Vector3, b: Bake) -> Node3D:
	var n: Node3D = _pivot(root, nm, pos)
	b.commit(n, "Mesh")
	return n


# =================================================================================== prédios

static func build_building(faction: String, building_id: String, _def: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "%s_%s" % [faction, building_id]
	var p: Dictionary = Kit.palette(faction)
	var ok: bool = true
	match faction:
		"cx":
			ok = _cx_building(root, p, building_id)
		"vs":
			ok = _vs_building(root, p, building_id)
		_:
			ok = _cet_building(root, p, building_id)
	if not ok or root.get_child_count() == 0:
		_generic_building(root, p)
	return root


static func _base_slab(b: Bake, p: Dictionary, r: float = 3.2, h: float = 0.3) -> void:
	b.cylb(p["dark"], r, h, 0.06, Vector3(0, h * 0.5, 0), Vector3.ZERO, 8)
	b.torus(p["tglow"], r - 0.05, 0.05, Vector3(0, h + 0.02, 0), Vector3.ZERO, 24, 4)


static func _generic_building(root: Node3D, p: Dictionary) -> void:
	var b := Bake.new()
	_base_slab(b, p)
	b.box(p["hull"], Vector3(4.6, 3.2, 4.6), Vector3(0, 1.9, 0), Vector3.ZERO, 0.2, Vector2(0.9, 0.9))
	b.box(p["paint"], Vector3(3.0, 0.4, 3.0), Vector3(0, 3.7, 0), Vector3.ZERO, 0.1)
	b.commit(root, "Body")


# ----------------------------------------------------------------------------------- CET

static func _cet_building(root: Node3D, p: Dictionary, id: String) -> bool:
	var b := Bake.new()
	_base_slab(b, p)
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var glass: Material = p["glass"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glow: Material = p["glow"]
	match id:
		"supply":
			# depósito: três silos + galpão + guindaste
			for i in 3:
				var x: float = -1.9 + float(i) * 1.9
				b.cylb(hull, 0.85, 3.6, 0.1, Vector3(x, 2.1, -0.9), Vector3.ZERO, 14)
				b.dome(metal, 0.85, 0.5, Vector3(x, 3.9, -0.9), Vector3.ZERO, 12)
				b.cyl(paint, 0.88, 0.88, 0.3, Vector3(x, 3.2, -0.9), Vector3.ZERO, 14)
				b.cyl(acc, 0.89, 0.89, 0.1, Vector3(x, 1.0, -0.9), Vector3.ZERO, 14)
			b.box(dark, Vector3(5.4, 1.4, 2.2), Vector3(0, 1.0, 1.6), Vector3.ZERO, 0.15, Vector2(0.95, 0.9))
			b.box(acc, Vector3(5.5, 0.1, 0.5), Vector3(0, 0.6, 2.7), Vector3.ZERO, 0.0)
			b.box(glass, Vector3(1.4, 0.7, 0.1), Vector3(-1.3, 1.1, 2.7), Vector3.ZERO, 0.0)
			b.box(tg, Vector3(5.0, 0.07, 0.05), Vector3(0, 1.9, 2.72), Vector3.ZERO, 0.0)
			b.box(metal, Vector3(0.18, 3.2, 0.18), Vector3(2.8, 1.9, 1.7), Vector3.ZERO, 0.03)
			b.box(metal, Vector3(0.14, 0.14, 2.6), Vector3(2.8, 3.4, 0.5), Vector3.ZERO, 0.02)
			b.box(acc, Vector3(0.4, 0.3, 0.4), Vector3(2.8, 3.1, -0.7), Vector3.ZERO, 0.04)
			b.commit(root, "Body")
			var t := Bake.new()
			t.cylb(paint, 0.6, 0.4, 0.08, Vector3.ZERO, Vector3.ZERO, 12)
			t.cyl(metal, 0.1, 0.1, 1.2, Vector3(0, 0.8, 0), Vector3.ZERO, 8)
			t.torus(tg, 0.6, 0.05, Vector3(0, 0.22, 0), Vector3.ZERO, 16, 4)
			_part(root, "T2_Beacon", Vector3(0, 4.7, -0.9), t)
		"power":
			# reator: tambor com núcleo visível, chaminés de resfriamento
			b.cylb(hull, 2.2, 2.4, 0.2, Vector3(0, 1.5, 0), Vector3.ZERO, 16)
			b.cyl(dark, 1.8, 2.2, 0.6, Vector3(0, 3.0, 0), Vector3.ZERO, 16)
			b.cyl(glass, 1.5, 1.5, 0.15, Vector3(0, 3.35, 0), Vector3.ZERO, 16)
			b.torus(tg, 2.22, 0.07, Vector3(0, 1.0, 0), Vector3.ZERO, 28, 5)
			b.torus(tg, 2.0, 0.06, Vector3(0, 2.4, 0), Vector3.ZERO, 28, 5)
			b.box(paint, Vector3(0.9, 1.4, 0.5), Vector3(0, 1.6, 2.2), Vector3.ZERO, 0.1)
			for sx in [-1.0, 1.0]:
				b.cylb(metal, 0.5, 3.4, 0.08, Vector3(sx * 2.3, 2.0, -1.2), Vector3.ZERO, 10)
				b.cyl(acc, 0.52, 0.52, 0.2, Vector3(sx * 2.3, 3.5, -1.2), Vector3.ZERO, 10)
			b.commit(root, "Body")
			var core := Bake.new()
			core.ell(glow, 0.8, 0.9, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 12)
			core.gem(tg, 0.25, 1.0, Vector3(0, 0.3, 0), Vector3.ZERO, 6)
			_part(root, "Bob_Core", Vector3(0, 4.0, 0), core)
			var ring := Bake.new()
			ring.torus(tg, 1.3, 0.07, Vector3.ZERO, Vector3.ZERO, 24, 5)
			ring.box(acc, Vector3(0.3, 0.12, 0.3), Vector3(1.3, 0, 0), Vector3.ZERO, 0.02)
			_part(root, "Spin_Ring", Vector3(0, 4.1, 0), ring)
			var t2 := Bake.new()
			t2.cylb(metal, 0.45, 1.6, 0.06, Vector3(0, 0.8, 0), Vector3.ZERO, 10)
			t2.cyl(acc, 0.47, 0.47, 0.15, Vector3(0, 1.6, 0), Vector3.ZERO, 10)
			_part(root, "T2_Stack", Vector3(0, 3.4, 1.6), t2)
		"barracks":
			# bunker alongado com teto inclinado, sacos de areia (blocos), portas e bandeira
			b.box(hull, Vector3(5.8, 2.2, 4.0), Vector3(0, 1.4, 0), Vector3.ZERO, 0.22, Vector2(0.85, 0.8))
			b.box(dark, Vector3(6.1, 0.35, 4.3), Vector3(0, 0.45, 0), Vector3.ZERO, 0.08)
			b.box(paint, Vector3(4.4, 0.5, 3.2), Vector3(0, 2.7, 0), Vector3.ZERO, 0.15, Vector2(0.8, 0.7))
			b.box(dark, Vector3(1.8, 1.5, 0.3), Vector3(0, 1.15, 2.05), Vector3.ZERO, 0.08)
			b.box(acc, Vector3(1.9, 0.12, 0.34), Vector3(0, 1.95, 2.08), Vector3.ZERO, 0.0)
			b.box(glass, Vector3(0.8, 0.3, 0.1), Vector3(-2.0, 1.9, 2.05), Vector3.ZERO, 0.0)
			b.box(glass, Vector3(0.8, 0.3, 0.1), Vector3(2.0, 1.9, 2.05), Vector3.ZERO, 0.0)
			for sx in [-1.0, 1.0]:
				b.box(metal, Vector3(1.4, 0.5, 0.5), Vector3(sx * 1.7, 0.7, 2.5), Vector3.ZERO, 0.15)
			b.box(tg, Vector3(5.2, 0.07, 0.05), Vector3(0, 2.3, 2.03), Vector3.ZERO, 0.0)
			b.cyl(metal, 0.05, 0.05, 2.6, Vector3(-2.5, 3.9, -1.5), Vector3.ZERO, 6)
			b.box(paint, Vector3(0.9, 0.55, 0.04), Vector3(-2.1, 4.8, -1.5), Vector3.ZERO, 0.0)
			b.commit(root, "Body")
			var t3 := Bake.new()
			t3.box(hull, Vector3(2.2, 0.9, 2.0), Vector3(0, 0.45, 0), Vector3.ZERO, 0.12, Vector2(0.85, 0.85))
			t3.box(acc, Vector3(2.3, 0.08, 0.2), Vector3(0, 0.9, 1.0), Vector3.ZERO, 0.0)
			t3.cyl(metal, 0.04, 0.04, 1.2, Vector3(0.8, 1.5, 0), Vector3.ZERO, 5)
			_part(root, "T2_Annex", Vector3(0, 3.0, -0.4), t3)
		"garage":
			# oficina de veículos: galpão com portão grande, chaminés e guindaste
			b.box(hull, Vector3(5.8, 2.6, 4.6), Vector3(0, 1.6, 0), Vector3.ZERO, 0.2, Vector2(0.92, 0.92))
			b.box(dark, Vector3(6.1, 0.35, 4.9), Vector3(0, 0.45, 0), Vector3.ZERO, 0.08)
			b.box(paint, Vector3(5.2, 0.35, 4.0), Vector3(0, 3.05, 0), Vector3.ZERO, 0.1)
			b.box(dark, Vector3(3.4, 2.0, 0.3), Vector3(0, 1.45, 2.35), Vector3.ZERO, 0.06)
			for i in 4:
				b.box(metal, Vector3(3.3, 0.1, 0.34), Vector3(0, 0.7 + float(i) * 0.45, 2.38), Vector3.ZERO, 0.0)
			b.box(acc, Vector3(3.6, 0.14, 0.4), Vector3(0, 2.55, 2.4), Vector3.ZERO, 0.0)
			b.box(tg, Vector3(5.4, 0.07, 0.05), Vector3(0, 2.8, 2.33), Vector3.ZERO, 0.0)
			for sx in [-1.0, 1.0]:
				b.cylb(metal, 0.32, 2.2, 0.05, Vector3(sx * 2.2, 4.2, -1.4), Vector3.ZERO, 8)
				b.cyl(acc, 0.34, 0.34, 0.14, Vector3(sx * 2.2, 5.3, -1.4), Vector3.ZERO, 8)
			b.commit(root, "Body")
			var t4 := Bake.new()
			t4.box(metal, Vector3(0.2, 1.6, 0.2), Vector3(0, 0.8, 0), Vector3.ZERO, 0.02)
			t4.box(metal, Vector3(0.16, 0.16, 2.6), Vector3(0, 1.6, 1.0), Vector3.ZERO, 0.02)
			t4.box(acc, Vector3(0.5, 0.4, 0.5), Vector3(0, 1.3, 2.2), Vector3.ZERO, 0.05)
			_part(root, "T2_Crane", Vector3(2.2, 3.2, -0.5), t4)
		"hangar":
			# pista de pouso H + torre de controle + hangar em meia-lua
			b.cylb(dark, 3.1, 0.2, 0.05, Vector3(0, 0.4, 0.6), Vector3.ZERO, 20)
			b.box(acc, Vector3(0.18, 0.04, 1.8), Vector3(-0.8, 0.52, 0.6), Vector3.ZERO, 0.0)
			b.box(acc, Vector3(0.18, 0.04, 1.8), Vector3(0.8, 0.52, 0.6), Vector3.ZERO, 0.0)
			b.box(acc, Vector3(1.6, 0.04, 0.18), Vector3(0, 0.52, 0.6), Vector3.ZERO, 0.0)
			b.box(hull, Vector3(3.4, 2.4, 2.4), Vector3(-1.1, 1.5, -1.8), Vector3.ZERO, 0.2, Vector2(0.9, 0.85))
			b.dome(paint, 1.9, 1.0, Vector3(-1.1, 2.7, -1.8), Vector3.ZERO, 14)
			b.box(dark, Vector3(2.4, 1.6, 0.3), Vector3(-1.1, 1.1, -0.55), Vector3.ZERO, 0.06)
			b.box(hull, Vector3(1.1, 3.6, 1.1), Vector3(2.4, 2.2, -1.6), Vector3.ZERO, 0.12, Vector2(0.9, 0.9))
			b.box(glass, Vector3(1.3, 0.7, 1.3), Vector3(2.4, 4.3, -1.6), Vector3.ZERO, 0.1, Vector2(1.1, 1.1))
			b.box(paint, Vector3(1.5, 0.15, 1.5), Vector3(2.4, 4.75, -1.6), Vector3.ZERO, 0.04)
			b.box(tg, Vector3(2.6, 0.07, 0.05), Vector3(-1.1, 2.4, -0.58), Vector3.ZERO, 0.0)
			b.torus(tg, 3.0, 0.05, Vector3(0, 0.5, 0.6), Vector3.ZERO, 28, 4)
			b.commit(root, "Body")
			var rad := Bake.new()
			rad.box(metal, Vector3(1.4, 0.08, 0.3), Vector3(0, 0.25, 0), Vector3.ZERO, 0.02)
			rad.cyl(metal, 0.04, 0.04, 0.5, Vector3(0, 0.0, 0), Vector3.ZERO, 5)
			_part(root, "Spin_Radar", Vector3(2.4, 5.1, -1.6), rad)
			var t5 := Bake.new()
			t5.box(acc, Vector3(1.6, 0.3, 0.3), Vector3(0, 0.15, 0), Vector3.ZERO, 0.04)
			t5.box(hull, Vector3(0.3, 0.7, 0.3), Vector3(-0.7, 0.35, 0), Vector3.ZERO, 0.04)
			t5.box(hull, Vector3(0.3, 0.7, 0.3), Vector3(0.7, 0.35, 0), Vector3.ZERO, 0.04)
			_part(root, "T2_Gantry", Vector3(0.0, 0.6, 2.3), t5)
		"armory":
			# arsenal: cúpula de laboratório + antenas + radar
			b.box(hull, Vector3(5.0, 1.6, 4.4), Vector3(0, 1.1, 0), Vector3.ZERO, 0.2, Vector2(0.92, 0.92))
			b.dome(paint, 2.1, 1.7, Vector3(0, 1.9, 0), Vector3.ZERO, 16)
			b.cyl(dark, 2.15, 2.15, 0.2, Vector3(0, 1.9, 0), Vector3.ZERO, 16)
			b.cyl(glass, 0.9, 0.9, 0.06, Vector3(0, 3.55, 0), Vector3.ZERO, 12)
			b.torus(tg, 2.1, 0.06, Vector3(0, 2.05, 0), Vector3.ZERO, 28, 4)
			b.box(dark, Vector3(1.6, 1.2, 0.3), Vector3(0, 0.9, 2.25), Vector3.ZERO, 0.06)
			b.box(acc, Vector3(1.7, 0.1, 0.34), Vector3(0, 1.55, 2.28), Vector3.ZERO, 0.0)
			for sx in [-1.0, 1.0]:
				b.box(metal, Vector3(0.9, 1.2, 1.4), Vector3(sx * 2.7, 0.9, 0.2), Vector3.ZERO, 0.1)
				b.cyl(metal, 0.04, 0.04, 2.8, Vector3(sx * 2.7, 2.9, -0.4), Vector3.ZERO, 5)
			b.cyl(acc, 0.06, 0.06, 0.2, Vector3(2.7, 4.4, -0.4), Vector3.ZERO, 5)
			b.commit(root, "Body")
			var dish := Bake.new()
			dish.dome(metal, 0.8, 0.35, Vector3(0, 0.1, 0), Vector3(180, 0, 0), 12)
			dish.cyl(metal, 0.04, 0.04, 0.6, Vector3(0, 0.3, 0), Vector3.ZERO, 5)
			dish.box(acc, Vector3(0.1, 0.1, 0.5), Vector3(0, 0.55, 0.2), Vector3.ZERO, 0.0)
			_part(root, "Spin_Radar", Vector3(0, 3.7, 0), dish)
			var t6 := Bake.new()
			t6.box(hull, Vector3(1.2, 2.2, 1.2), Vector3(0, 1.1, 0), Vector3.ZERO, 0.1, Vector2(0.8, 0.8))
			t6.box(glass, Vector3(0.9, 0.3, 0.9), Vector3(0, 2.35, 0), Vector3.ZERO, 0.05)
			t6.box(tg, Vector3(1.0, 0.06, 0.06), Vector3(0, 1.6, 0.62), Vector3.ZERO, 0.0)
			_part(root, "T2_Tower", Vector3(-2.2, 1.9, -1.3), t6)
		_:
			return false
	return true


# ----------------------------------------------------------------------------------- CX

static func _cx_base_disc(b: Bake, p: Dictionary, r: float = 3.2) -> void:
	b.cylb(p["dark"], r, 0.3, 0.08, Vector3(0, 0.15, 0), Vector3.ZERO, 20)
	b.cylb(p["accent"], r - 0.25, 0.1, 0.03, Vector3(0, 0.34, 0), Vector3.ZERO, 20)
	b.torus(p["tglow"], r - 0.05, 0.05, Vector3(0, 0.36, 0), Vector3.ZERO, 28, 4)


static func _cx_building(root: Node3D, p: Dictionary, id: String) -> bool:
	var b := Bake.new()
	_cx_base_disc(b, p)
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glow: Material = p["glow"]
	var glass: Material = p["glass"]
	match id:
		"supply":
			# coletor de matéria: funil/vórtice sobre três pernas
			for i in 3:
				var a: float = TAU * float(i) / 3.0
				b.cyl(dark, 0.18, 0.28, 2.6, Vector3(cos(a) * 2.0, 1.6, sin(a) * 2.0), Vector3(sin(a) * 18.0, 0, -cos(a) * 18.0), 8)
				b.gem(acc, 0.35, 0.7, Vector3(cos(a) * 2.4, 0.35, sin(a) * 2.4), Vector3.ZERO, 5)
			b.cyl(hull, 2.6, 0.7, 2.0, Vector3(0, 3.4, 0), Vector3.ZERO, 14)
			b.cyl(paint, 2.7, 2.6, 0.2, Vector3(0, 4.45, 0), Vector3.ZERO, 14)
			b.cyl(dark, 2.0, 2.0, 0.1, Vector3(0, 4.45, 0), Vector3.ZERO, 14)
			b.cyl(glow, 0.2, 0.2, 1.4, Vector3(0, 1.4, 0), Vector3.ZERO, 8)
			b.torus(tg, 1.7, 0.06, Vector3(0, 3.5, 0), Vector3.ZERO, 24, 4)
			b.commit(root, "Body")
			var cr := Bake.new()
			cr.gem(glow, 0.5, 1.6, Vector3(0, -0.6, 0), Vector3.ZERO, 6)
			cr.gem(acc, 0.25, 1.0, Vector3(0.5, -0.6, 0.2), Vector3(0, 0, -20), 5)
			_part(root, "Bob_Vortex", Vector3(0, 5.4, 0), cr)
			var rg := Bake.new()
			rg.torus(glow, 1.6, 0.06, Vector3.ZERO, Vector3.ZERO, 24, 4)
			_part(root, "Spin_Ring", Vector3(0, 5.0, 0), rg)
			var t := Bake.new()
			t.gem(glow, 0.3, 1.4, Vector3.ZERO, Vector3(0, 0, 0), 5)
			t.gem(acc, 0.2, 1.0, Vector3(0.5, 0, 0.3), Vector3(0, 0, -15), 5)
			_part(root, "T2_Crystals", Vector3(-2.0, 0.4, 1.2), t)
		"power":
			# pilar de energia zero: obelisco de cristal flutuando num anel
			b.cyl(hull, 1.5, 1.9, 1.4, Vector3(0, 1.0, 0), Vector3.ZERO, 10)
			b.cyl(dark, 1.2, 1.5, 0.5, Vector3(0, 1.9, 0), Vector3.ZERO, 10)
			b.torus(tg, 1.55, 0.07, Vector3(0, 2.2, 0), Vector3.ZERO, 24, 5)
			for i in 4:
				var a2: float = TAU * float(i) / 4.0 + 0.4
				b.gem(acc, 0.28, 1.6, Vector3(cos(a2) * 1.8, 0.35, sin(a2) * 1.8), Vector3(sin(a2) * 14.0, 0, -cos(a2) * 14.0), 5)
			b.commit(root, "Body")
			var pil := Bake.new()
			pil.gem(glow, 0.9, 5.2, Vector3(0, -2.6, 0), Vector3.ZERO, 6, 0.0)
			pil.gem(glass, 0.5, 3.4, Vector3(0.9, -2.0, 0.4), Vector3(0, 0, -10), 5)
			pil.gem(glass, 0.4, 2.8, Vector3(-0.8, -1.9, -0.5), Vector3(0, 0, 12), 5)
			_part(root, "Bob_Pillar", Vector3(0, 5.6, 0), pil)
			var rg2 := Bake.new()
			rg2.torus(glow, 1.5, 0.07, Vector3.ZERO, Vector3(8, 0, 0), 26, 5)
			_part(root, "Spin_RingA", Vector3(0, 4.4, 0), rg2)
			var rg3 := Bake.new()
			rg3.torus(acc, 1.1, 0.06, Vector3.ZERO, Vector3(-10, 0, 0), 24, 5)
			_part(root, "Spin_RingRevB", Vector3(0, 5.6, 0), rg3)
			var t2 := Bake.new()
			t2.gem(glow, 0.3, 2.4, Vector3(0, 0, 0), Vector3.ZERO, 5)
			t2.gem(glow, 0.22, 1.7, Vector3(0.45, 0, 0.2), Vector3(0, 0, -14), 5)
			_part(root, "T2_Shard", Vector3(2.5, 0.3, 0), t2)
		"barracks":
			# santuário: domo orgânico com 4 contrafortes de cristal e portal luminoso
			b.dome(hull, 2.8, 2.8, Vector3(0, 0.3, 0), Vector3.ZERO, 16)
			b.dome(paint, 2.2, 2.4, Vector3(0, 0.9, 0), Vector3.ZERO, 12)
			b.cyl(dark, 1.0, 1.4, 1.8, Vector3(0, 1.0, 2.2), Vector3(90, 0, 0), 12)
			b.ell(glow, 0.8, 0.9, Vector3(0, 1.0, 2.7), Vector3.ZERO, Vector3(1, 1, 0.3), 10)
			for i in 4:
				var a3: float = TAU * float(i) / 4.0 + PI * 0.25
				b.gem(acc, 0.3, 3.2, Vector3(cos(a3) * 2.7, 0.3, sin(a3) * 2.7), Vector3(sin(a3) * 22.0, 0, -cos(a3) * 22.0), 5)
			b.torus(tg, 2.55, 0.06, Vector3(0, 0.9, 0), Vector3.ZERO, 26, 4)
			b.gem(glow, 0.45, 1.6, Vector3(0, 3.0, 0), Vector3.ZERO, 6)
			b.commit(root, "Body")
			var t3 := Bake.new()
			t3.gem(acc, 0.3, 2.2, Vector3.ZERO, Vector3(0, 0, 18), 5)
			t3.gem(glow, 0.2, 1.4, Vector3(0.2, 0, 0.4), Vector3(0, 0, -10), 5)
			_part(root, "T2_Spire", Vector3(-0.2, 3.5, -1.0), t3)
		"garage":
			# forja gravitacional: arco-anel vertical com núcleo luminoso
			b.box(hull, Vector3(5.6, 1.0, 4.2), Vector3(0, 0.8, 0), Vector3.ZERO, 0.2, Vector2(0.9, 0.9))
			b.box(paint, Vector3(4.6, 0.2, 3.4), Vector3(0, 1.4, 0), Vector3.ZERO, 0.08)
			b.torus(metal, 2.4, 0.35, Vector3(0, 3.6, -0.2), Vector3(90, 0, 0), 28, 7)
			b.torus(tg, 2.4, 0.08, Vector3(0, 3.6, 0.2), Vector3(90, 0, 0), 28, 5)
			for sx in [-1.0, 1.0]:
				b.box(dark, Vector3(0.9, 2.4, 0.9), Vector3(sx * 2.4, 2.4, -0.2), Vector3.ZERO, 0.12, Vector2(0.8, 0.8))
				b.gem(acc, 0.28, 1.2, Vector3(sx * 2.4, 3.6, -0.2), Vector3.ZERO, 5)
			b.commit(root, "Body")
			var core := Bake.new()
			core.ell(glow, 1.2, 1.2, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 14)
			core.torus(acc, 1.5, 0.05, Vector3.ZERO, Vector3(60, 0, 0), 22, 4)
			_part(root, "Bob_Core", Vector3(0, 3.6, -0.2), core)
			var rg := Bake.new()
			rg.torus(glow, 1.9, 0.07, Vector3.ZERO, Vector3(90, 0, 0), 26, 5)
			_part(root, "Spin_Gravity", Vector3(0, 3.6, -0.2), rg)
			var t4 := Bake.new()
			t4.box(hull, Vector3(1.0, 1.6, 1.0), Vector3(0, 0.8, 0), Vector3.ZERO, 0.1, Vector2(0.8, 0.8))
			t4.gem(glow, 0.3, 1.4, Vector3(0, 1.6, 0), Vector3.ZERO, 5)
			_part(root, "T2_Pylon", Vector3(0, 1.3, 2.0), t4)
		"hangar":
			# ninho orbital: plataforma de pouso entre três garras curvas
			b.cylb(hull, 3.0, 0.5, 0.1, Vector3(0, 0.55, 0), Vector3.ZERO, 20)
			b.cylb(dark, 2.4, 0.1, 0.03, Vector3(0, 0.84, 0), Vector3.ZERO, 20)
			b.torus(glow, 1.6, 0.05, Vector3(0, 0.9, 0), Vector3.ZERO, 26, 4)
			b.torus(tg, 2.2, 0.05, Vector3(0, 0.9, 0), Vector3.ZERO, 26, 4)
			for i in 3:
				var a4: float = TAU * float(i) / 3.0 + 0.5
				var cx: float = cos(a4) * 2.7
				var cz: float = sin(a4) * 2.7
				b.cyl(hull, 0.28, 0.6, 3.4, Vector3(cx, 2.2, cz), Vector3(sin(a4) * -14.0, 0, cos(a4) * 14.0), 8)
				b.gem(acc, 0.4, 1.8, Vector3(cx * 0.8, 3.7, cz * 0.8), Vector3(sin(a4) * -35.0, 0, cos(a4) * 35.0), 5)
				b.ell(glow, 0.22, 0.22, Vector3(cx * 0.6, 4.0, cz * 0.6), Vector3.ZERO, Vector3.ONE, 8)
			b.commit(root, "Body")
			var ring := Bake.new()
			ring.torus(acc, 2.6, 0.08, Vector3.ZERO, Vector3.ZERO, 30, 5)
			ring.gem(glow, 0.12, 0.5, Vector3(2.6, 0.2, 0), Vector3.ZERO, 4)
			ring.gem(glow, 0.12, 0.5, Vector3(-2.6, 0.2, 0), Vector3.ZERO, 4)
			_part(root, "Spin_Halo", Vector3(0, 4.6, 0), ring)
			var t5 := Bake.new()
			t5.gem(glow, 0.3, 1.6, Vector3.ZERO, Vector3.ZERO, 5)
			t5.gem(acc, 0.22, 1.1, Vector3(0.4, 0, 0.2), Vector3(0, 0, -12), 5)
			_part(root, "T2_Beacon", Vector3(0, 0.9, 0), t5)
		"armory":
			# câmara de ascensão: torre em espiral com orbes flutuantes
			b.cyl(hull, 1.3, 2.2, 1.6, Vector3(0, 1.1, 0), Vector3.ZERO, 8)
			b.cyl(dark, 0.9, 1.3, 2.6, Vector3(0, 3.1, 0), Vector3.ZERO, 8)
			b.cyl(hull, 0.5, 0.9, 2.2, Vector3(0, 5.5, 0), Vector3.ZERO, 8)
			b.torus(tg, 1.9, 0.07, Vector3(0, 1.9, 0), Vector3.ZERO, 24, 5)
			b.torus(acc, 1.15, 0.06, Vector3(0, 4.2, 0), Vector3.ZERO, 20, 4)
			for i in 3:
				var a5: float = TAU * float(i) / 3.0
				b.gem(glow, 0.22, 2.2 - float(i) * 0.3, Vector3(cos(a5) * 1.7, 0.4, sin(a5) * 1.7), Vector3(sin(a5) * 10.0, 0, -cos(a5) * 10.0), 5)
			b.commit(root, "Body")
			var orb := Bake.new()
			orb.ell(glow, 0.55, 0.55, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 12)
			orb.torus(acc, 0.8, 0.04, Vector3.ZERO, Vector3(70, 0, 0), 20, 4)
			_part(root, "Bob_Orb", Vector3(0, 7.2, 0), orb)
			var rg4 := Bake.new()
			rg4.torus(glow, 1.4, 0.06, Vector3.ZERO, Vector3(14, 0, 0), 24, 5)
			_part(root, "Spin_Ring", Vector3(0, 6.2, 0), rg4)
			var t6 := Bake.new()
			t6.cyl(dark, 0.4, 0.6, 1.4, Vector3(0, 0.7, 0), Vector3.ZERO, 8)
			t6.gem(glow, 0.3, 1.8, Vector3(0, 1.4, 0), Vector3.ZERO, 5)
			_part(root, "T2_Obelisk", Vector3(2.4, 0.4, 0.8), t6)
		_:
			return false
	return true


# ----------------------------------------------------------------------------------- VS

static func _vs_building(root: Node3D, p: Dictionary, id: String) -> bool:
	var b := Bake.new()
	b.cylb(p["dark"], 3.2, 0.3, 0.08, Vector3(0, 0.15, 0), Vector3.ZERO, 6)
	b.cylb(p["hull"], 3.0, 0.1, 0.03, Vector3(0, 0.34, 0), Vector3.ZERO, 6)
	b.torus(p["tglow"], 3.05, 0.05, Vector3(0, 0.38, 0), Vector3.ZERO, 6, 4)
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glow: Material = p["glow"]
	var glass: Material = p["glass"]
	match id:
		"supply":
			# extrator autônomo: torre central com broca, braços articulados e tanques-cápsula
			b.cylb(hull, 1.3, 1.2, 0.2, Vector3(0, 1.0, 0), Vector3.ZERO, 14)
			b.cyl(metal, 0.5, 0.8, 3.4, Vector3(0, 3.0, 0), Vector3.ZERO, 10)
			b.torus(acc, 0.8, 0.09, Vector3(0, 2.0, 0), Vector3.ZERO, 16, 5)
			b.torus(tg, 0.6, 0.08, Vector3(0, 3.6, 0), Vector3.ZERO, 16, 5)
			for i in 3:
				var a: float = TAU * float(i) / 3.0 + 0.3
				var cx: float = cos(a) * 2.2
				var cz: float = sin(a) * 2.2
				b.ell(hull, 0.75, 1.1, Vector3(cx, 1.3, cz), Vector3.ZERO, Vector3.ONE, 12)
				b.torus(acc, 0.74, 0.05, Vector3(cx, 1.3, cz), Vector3.ZERO, 14, 4)
				b.cyl(dark, 0.07, 0.07, 2.0, Vector3(cx * 0.5, 2.2, cz * 0.5), Vector3(sin(a) * -45.0, 0, cos(a) * 45.0), 6)
			b.commit(root, "Body")
			var dr := Bake.new()
			dr.cyl(metal, 0.02, 0.4, 1.8, Vector3(0, -0.9, 0), Vector3.ZERO, 8)
			dr.torus(acc, 0.28, 0.05, Vector3(0, -0.4, 0), Vector3.ZERO, 12, 4)
			dr.torus(acc, 0.2, 0.05, Vector3(0, -0.9, 0), Vector3.ZERO, 12, 4)
			_part(root, "Spin_FastDrill", Vector3(0, 5.6, 0), dr)
			var t := Bake.new()
			t.ell(hull, 0.5, 0.7, Vector3(0, 0.7, 0), Vector3.ZERO, Vector3.ONE, 10)
			t.torus(glow, 0.5, 0.05, Vector3(0, 0.7, 0), Vector3.ZERO, 12, 4)
			_part(root, "T2_Tank", Vector3(0, 0.4, 0.0), t)
			root.get_node("T2_Tank").position = Vector3(1.3, 0.4, -2.6)
		"power":
			# célula de fusão: esfera num suporte de anéis giroscópicos
			b.cyl(hull, 0.9, 1.5, 1.2, Vector3(0, 0.95, 0), Vector3.ZERO, 12)
			b.cyl(dark, 0.7, 0.9, 0.4, Vector3(0, 1.75, 0), Vector3.ZERO, 12)
			b.torus(tg, 1.5, 0.06, Vector3(0, 0.55, 0), Vector3.ZERO, 22, 4)
			for i in 3:
				var a2: float = TAU * float(i) / 3.0
				b.cyl(metal, 0.12, 0.16, 3.2, Vector3(cos(a2) * 1.8, 2.0, sin(a2) * 1.8), Vector3(sin(a2) * 10.0, 0, -cos(a2) * 10.0), 8)
				b.ell(glow, 0.2, 0.2, Vector3(cos(a2) * 2.0, 3.8, sin(a2) * 2.0), Vector3.ZERO, Vector3.ONE, 8)
			b.commit(root, "Body")
			var core := Bake.new()
			core.ell(glow, 1.1, 1.1, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 16)
			core.ell(hull, 1.3, 1.3, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.1, 1), 16)
			_part(root, "Bob_Core", Vector3(0, 3.6, 0), core)
			var r1 := Bake.new()
			r1.torus(acc, 1.7, 0.08, Vector3.ZERO, Vector3(0, 0, 0), 28, 5)
			_part(root, "Spin_RingA", Vector3(0, 3.6, 0), r1)
			var r2 := Bake.new()
			r2.torus(tg, 1.45, 0.07, Vector3.ZERO, Vector3(90, 0, 0), 28, 5)
			_part(root, "Spin_RingFastB", Vector3(0, 3.6, 0), r2)
			var t2 := Bake.new()
			t2.cylb(hull, 0.5, 1.8, 0.05, Vector3(0, 0.9, 0), Vector3.ZERO, 10)
			t2.ell(glow, 0.3, 0.3, Vector3(0, 2.0, 0), Vector3.ZERO, Vector3.ONE, 8)
			_part(root, "T2_Pylon", Vector3(2.4, 0.4, 1.8), t2)
		"barracks":
			# matriz de montagem: galpão branco com pórtico robótico
			b.box(hull, Vector3(5.6, 2.3, 4.0), Vector3(0, 1.5, 0), Vector3.ZERO, 0.25, Vector2(0.9, 0.85))
			b.box(paint, Vector3(4.6, 0.4, 3.0), Vector3(0, 2.8, 0), Vector3.ZERO, 0.12)
			b.box(dark, Vector3(2.2, 1.7, 0.3), Vector3(0, 1.2, 2.05), Vector3.ZERO, 0.06)
			b.box(glow, Vector3(1.8, 0.06, 0.06), Vector3(0, 2.1, 2.08), Vector3.ZERO, 0.0)
			b.box(tg, Vector3(5.0, 0.07, 0.05), Vector3(0, 2.45, 2.03), Vector3.ZERO, 0.0)
			b.box(acc, Vector3(0.2, 3.3, 0.2), Vector3(-2.6, 2.0, 1.4), Vector3.ZERO, 0.04)
			b.box(acc, Vector3(0.2, 3.3, 0.2), Vector3(2.6, 2.0, 1.4), Vector3.ZERO, 0.04)
			b.box(metal, Vector3(5.5, 0.22, 0.3), Vector3(0, 3.7, 1.4), Vector3.ZERO, 0.04)
			b.cyl(dark, 0.06, 0.06, 1.0, Vector3(-1.0, 3.2, 1.4), Vector3.ZERO, 6)
			b.cyl(dark, 0.06, 0.06, 1.0, Vector3(1.0, 3.2, 1.4), Vector3.ZERO, 6)
			b.commit(root, "Body")
			var arm := Bake.new()
			arm.ell(acc, 0.22, 0.22, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 8)
			arm.cyl(metal, 0.06, 0.08, 1.0, Vector3(0.0, -0.5, 0), Vector3.ZERO, 6)
			arm.ell(glow, 0.1, 0.1, Vector3(0, -1.0, 0), Vector3.ZERO, Vector3.ONE, 6)
			_part(root, "Bob_Arm", Vector3(0, 2.4, 1.4), arm)
			var t3 := Bake.new()
			t3.box(hull, Vector3(1.8, 1.1, 1.8), Vector3(0, 0.55, 0), Vector3.ZERO, 0.12, Vector2(0.85, 0.85))
			t3.box(glow, Vector3(1.4, 0.05, 0.05), Vector3(0, 0.9, 0.92), Vector3.ZERO, 0.0)
			_part(root, "T2_Module", Vector3(0, 3.05, -0.6), t3)
		"garage":
			# fundição robótica: nave baixa com cadinho e braços de pórtico
			b.box(hull, Vector3(5.8, 2.0, 4.6), Vector3(0, 1.3, 0), Vector3.ZERO, 0.25, Vector2(0.88, 0.9))
			b.box(dark, Vector3(3.6, 1.8, 0.3), Vector3(0, 1.2, 2.35), Vector3.ZERO, 0.08)
			b.box(acc, Vector3(3.8, 0.1, 0.34), Vector3(0, 2.15, 2.38), Vector3.ZERO, 0.0)
			b.box(tg, Vector3(5.2, 0.07, 0.05), Vector3(0, 2.5, 2.3), Vector3.ZERO, 0.0)
			b.cyl(dark, 1.6, 1.0, 1.0, Vector3(0, 3.3, -0.6), Vector3.ZERO, 12)
			b.cyl(glow, 1.3, 1.3, 0.06, Vector3(0, 3.8, -0.6), Vector3.ZERO, 12)
			b.torus(acc, 1.6, 0.1, Vector3(0, 3.8, -0.6), Vector3.ZERO, 20, 5)
			for sx in [-1.0, 1.0]:
				b.box(metal, Vector3(0.26, 2.0, 0.26), Vector3(sx * 2.6, 3.0, 1.2), Vector3.ZERO, 0.04)
			b.box(metal, Vector3(5.4, 0.22, 0.26), Vector3(0, 4.0, 1.2), Vector3.ZERO, 0.04)
			b.commit(root, "Body")
			var arm2 := Bake.new()
			arm2.cyl(metal, 0.07, 0.09, 1.3, Vector3(0, -0.65, 0), Vector3.ZERO, 6)
			arm2.ell(acc, 0.18, 0.18, Vector3(0, 0.0, 0), Vector3.ZERO, Vector3.ONE, 8)
			arm2.box(glow, Vector3(0.3, 0.1, 0.1), Vector3(0, -1.35, 0), Vector3.ZERO, 0.0)
			_part(root, "Bob_ArmBig", Vector3(0, 3.8, 1.2), arm2)
			var t4 := Bake.new()
			t4.cylb(metal, 0.4, 2.0, 0.05, Vector3(0, 1.0, 0), Vector3.ZERO, 10)
			t4.cyl(acc, 0.42, 0.42, 0.15, Vector3(0, 2.0, 0), Vector3.ZERO, 10)
			_part(root, "T2_Stack", Vector3(-2.2, 2.3, -1.6), t4)
		"hangar":
			# plataforma de lançamento: disco com três trilhos e anel pórtico
			b.cylb(hull, 3.0, 0.5, 0.1, Vector3(0, 0.55, 0), Vector3.ZERO, 6)
			b.cylb(dark, 2.3, 0.1, 0.03, Vector3(0, 0.84, 0), Vector3.ZERO, 6)
			b.torus(glow, 1.5, 0.05, Vector3(0, 0.9, 0), Vector3.ZERO, 6, 4)
			b.torus(tg, 2.2, 0.05, Vector3(0, 0.9, 0), Vector3.ZERO, 6, 4)
			for i in 3:
				var a3: float = TAU * float(i) / 3.0 + 0.5
				b.box(metal, Vector3(0.3, 4.2, 0.3), Vector3(cos(a3) * 2.8, 2.7, sin(a3) * 2.8), Vector3.ZERO, 0.05)
				b.box(acc, Vector3(0.36, 0.3, 0.36), Vector3(cos(a3) * 2.8, 4.8, sin(a3) * 2.8), Vector3.ZERO, 0.04)
				b.box(dark, Vector3(0.5, 0.5, 0.5), Vector3(cos(a3) * 2.8, 0.9, sin(a3) * 2.8), Vector3.ZERO, 0.06)
			b.commit(root, "Body")
			var ring := Bake.new()
			ring.torus(acc, 2.8, 0.1, Vector3.ZERO, Vector3.ZERO, 6, 5)
			ring.torus(glow, 2.6, 0.04, Vector3.ZERO, Vector3.ZERO, 6, 4)
			_part(root, "Spin_SlowGantry", Vector3(0, 3.6, 0), ring)
			var t5 := Bake.new()
			t5.box(hull, Vector3(1.4, 0.6, 1.4), Vector3(0, 0.3, 0), Vector3.ZERO, 0.1)
			t5.cyl(metal, 0.05, 0.05, 1.8, Vector3(0, 1.4, 0), Vector3.ZERO, 6)
			t5.ell(glow, 0.14, 0.14, Vector3(0, 2.4, 0), Vector3.ZERO, Vector3.ONE, 6)
			_part(root, "T2_Beacon", Vector3(0, 0.9, -0.2), t5)
		"armory":
			# núcleo de pesquisa: esfera-lab flutuando sobre pedestal com anéis
			b.cylb(hull, 1.6, 1.4, 0.15, Vector3(0, 1.0, 0), Vector3.ZERO, 12)
			b.cyl(dark, 1.0, 1.3, 0.5, Vector3(0, 1.95, 0), Vector3.ZERO, 12)
			b.torus(tg, 1.62, 0.06, Vector3(0, 0.8, 0), Vector3.ZERO, 22, 4)
			for i in 4:
				var a4: float = TAU * float(i) / 4.0 + 0.4
				b.box(hull, Vector3(0.7, 1.6, 0.7), Vector3(cos(a4) * 2.4, 1.1, sin(a4) * 2.4), Vector3.ZERO, 0.1, Vector2(0.8, 0.8))
				b.box(glass, Vector3(0.5, 0.2, 0.5), Vector3(cos(a4) * 2.4, 2.0, sin(a4) * 2.4), Vector3.ZERO, 0.04)
			b.commit(root, "Body")
			var sp := Bake.new()
			sp.ell(hull, 1.3, 1.3, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 16)
			sp.ell(glass, 0.8, 0.8, Vector3(0, 0, 0.55), Vector3.ZERO, Vector3(1, 1, 0.6), 12)
			sp.ell(glow, 0.4, 0.4, Vector3(0, 0, 0.9), Vector3.ZERO, Vector3.ONE, 8)
			sp.torus(acc, 1.45, 0.06, Vector3.ZERO, Vector3(0, 0, 0), 24, 5)
			_part(root, "Bob_Lab", Vector3(0, 4.0, 0), sp)
			var r1 := Bake.new()
			r1.torus(glow, 1.9, 0.05, Vector3.ZERO, Vector3(35, 0, 20), 28, 4)
			_part(root, "Spin_RingA", Vector3(0, 4.0, 0), r1)
			var r2 := Bake.new()
			r2.torus(acc, 2.1, 0.05, Vector3.ZERO, Vector3(-30, 0, -25), 28, 4)
			_part(root, "Spin_RingRevB", Vector3(0, 4.0, 0), r2)
			var t6 := Bake.new()
			t6.box(hull, Vector3(1.0, 2.6, 1.0), Vector3(0, 1.3, 0), Vector3.ZERO, 0.1, Vector2(0.7, 0.7))
			t6.ell(glow, 0.25, 0.25, Vector3(0, 2.8, 0), Vector3.ZERO, Vector3.ONE, 8)
			_part(root, "T2_Spire", Vector3(0, 0.4, 2.2), t6)
		_:
			return false
	return true


# =================================================================================== base (hub)

static func build_hub(faction: String) -> Node3D:
	var root := Node3D.new()
	root.name = "%s_hub" % faction
	var p: Dictionary = Kit.palette(faction)
	match faction:
		"cx":
			_cx_hub(root, p)
		"vs":
			_vs_hub(root, p)
		_:
			_cet_hub(root, p)
	return root


static func _cet_hub(root: Node3D, p: Dictionary) -> void:
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glass: Material = p["glass"]
	var b := Bake.new()
	# plataforma octogonal e muro baixo com quatro bastiões
	b.cylb(dark, 7.0, 0.5, 0.1, Vector3(0, 0.25, 0), Vector3.ZERO, 8)
	b.cylb(hull, 6.4, 0.2, 0.05, Vector3(0, 0.6, 0), Vector3.ZERO, 8)
	b.torus(tg, 6.7, 0.08, Vector3(0, 0.62, 0), Vector3.ZERO, 8, 4)
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		var cx: float = cos(a) * 5.2
		var cz: float = sin(a) * 5.2
		b.cylb(hull, 1.1, 1.6, 0.12, Vector3(cx, 1.4, cz), Vector3.ZERO, 8)
		b.cyl(paint, 1.15, 1.15, 0.25, Vector3(cx, 2.1, cz), Vector3.ZERO, 8)
		b.cyl(dark, 0.5, 0.7, 0.4, Vector3(cx, 2.4, cz), Vector3.ZERO, 8)
	# painéis de muro entre bastiões
	for i in 4:
		var a2: float = TAU * float(i) / 4.0
		b.box(hull, Vector3(4.2, 0.9, 0.5), Vector3(cos(a2) * 5.6, 1.0, sin(a2) * 5.6), Vector3(0, -rad_to_deg(a2) + 90.0, 0), 0.1)
		b.box(acc, Vector3(4.3, 0.07, 0.55), Vector3(cos(a2) * 5.6, 1.5, sin(a2) * 5.6), Vector3(0, -rad_to_deg(a2) + 90.0, 0), 0.0)
	# bloco de comando central
	b.cylb(hull, 3.6, 2.0, 0.2, Vector3(0, 1.7, 0), Vector3.ZERO, 8)
	b.box(dark, Vector3(5.2, 0.6, 5.2), Vector3(0, 2.9, 0), Vector3(0, 22.5, 0), 0.15, Vector2(0.9, 0.9))
	b.box(hull, Vector3(4.4, 1.6, 4.4), Vector3(0, 3.9, 0), Vector3(0, 22.5, 0), 0.2, Vector2(0.75, 0.75))
	b.box(paint, Vector3(2.8, 0.4, 2.8), Vector3(0, 4.9, 0), Vector3(0, 22.5, 0), 0.12)
	b.box(glass, Vector3(3.2, 0.3, 0.1), Vector3(0, 4.0, 2.2), Vector3.ZERO, 0.0)
	b.box(acc, Vector3(5.4, 0.1, 0.1), Vector3(0, 3.25, 2.6), Vector3.ZERO, 0.0)
	b.box(tg, Vector3(4.0, 0.08, 0.06), Vector3(0, 2.2, 3.6), Vector3.ZERO, 0.0)
	b.cyl(metal, 0.06, 0.06, 3.0, Vector3(-1.6, 6.6, -1.4), Vector3.ZERO, 6)
	b.cyl(acc, 0.1, 0.1, 0.25, Vector3(-1.6, 8.2, -1.4), Vector3.ZERO, 6)
	# rampa de entrada
	b.box(dark, Vector3(2.6, 0.3, 2.6), Vector3(0, 0.75, 4.2), Vector3(-10, 0, 0), 0.06)
	b.commit(root, "Body")
	var rad := Bake.new()
	rad.box(metal, Vector3(2.4, 0.12, 0.5), Vector3(0, 0.3, 0), Vector3.ZERO, 0.03)
	rad.cyl(metal, 0.08, 0.1, 0.6, Vector3(0, 0.0, 0), Vector3.ZERO, 6)
	rad.box(acc, Vector3(0.3, 0.3, 0.3), Vector3(1.2, 0.4, 0), Vector3.ZERO, 0.03)
	_part(root, "Spin_Radar", Vector3(0, 5.4, 0), rad)
	# T2: segundo anel de blindagem + torres laterais
	var t2 := Bake.new()
	for sx in [-1.0, 1.0]:
		t2.box(hull, Vector3(1.6, 3.4, 1.6), Vector3(sx * 3.6, 1.7, -0.6), Vector3.ZERO, 0.15, Vector2(0.8, 0.8))
		t2.box(paint, Vector3(1.8, 0.3, 1.8), Vector3(sx * 3.6, 3.5, -0.6), Vector3.ZERO, 0.08)
		t2.box(tg, Vector3(1.3, 0.06, 0.05), Vector3(sx * 3.6, 2.6, 0.22), Vector3.ZERO, 0.0)
	_part(root, "T2_Towers", Vector3(0, 0.6, 0), t2)
	# T3: antena grande + lançadores de míssil
	var t3 := Bake.new()
	t3.cyl(metal, 0.12, 0.2, 5.0, Vector3(1.6, 2.5, -1.4), Vector3.ZERO, 8)
	t3.box(acc, Vector3(1.0, 0.1, 0.1), Vector3(1.6, 4.4, -1.4), Vector3.ZERO, 0.0)
	t3.box(acc, Vector3(0.1, 0.1, 1.0), Vector3(1.6, 3.8, -1.4), Vector3.ZERO, 0.0)
	for sz in [-1.0, 1.0]:
		t3.box(dark, Vector3(1.2, 0.5, 0.8), Vector3(-1.8, 0.25, sz * 1.0), Vector3(0, 0, 0), 0.08)
		for k in 3:
			t3.cyl(metal, 0.1, 0.1, 0.9, Vector3(-1.8 + (float(k) - 1.0) * 0.35, 0.65, sz * 1.0), Vector3(55, 0, 0), 6)
	_part(root, "T3_Arsenal", Vector3(0, 5.2, 0), t3)


static func _cx_hub(root: Node3D, p: Dictionary) -> void:
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glow: Material = p["glow"]
	var glass: Material = p["glass"]
	var b := Bake.new()
	b.cylb(dark, 7.0, 0.5, 0.1, Vector3(0, 0.25, 0), Vector3.ZERO, 24)
	b.cylb(acc, 6.3, 0.12, 0.04, Vector3(0, 0.55, 0), Vector3.ZERO, 24)
	b.torus(tg, 6.75, 0.08, Vector3(0, 0.6, 0), Vector3.ZERO, 36, 4)
	b.torus(glow, 4.4, 0.05, Vector3(0, 0.62, 0), Vector3.ZERO, 32, 4)
	# 4 espiras de cristal em volta
	for i in 4:
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		b.cyl(hull, 0.3, 0.9, 4.4, Vector3(cos(a) * 5.2, 2.7, sin(a) * 5.2), Vector3(sin(a) * 9.0, 0, -cos(a) * 9.0), 8)
		b.gem(glow, 0.5, 2.6, Vector3(cos(a) * 4.6, 4.5, sin(a) * 4.6), Vector3(sin(a) * 16.0, 0, -cos(a) * 16.0), 5)
		b.cylb(paint, 1.1, 0.5, 0.1, Vector3(cos(a) * 5.2, 0.8, sin(a) * 5.2), Vector3.ZERO, 8)
	# corpo central em casca
	b.cyl(hull, 3.0, 4.0, 2.0, Vector3(0, 1.6, 0), Vector3.ZERO, 14)
	b.dome(paint, 3.0, 2.6, Vector3(0, 2.6, 0), Vector3.ZERO, 14)
	b.dome(dark, 2.2, 2.2, Vector3(0, 3.0, 0), Vector3.ZERO, 12)
	b.torus(tg, 3.1, 0.08, Vector3(0, 2.6, 0), Vector3.ZERO, 30, 4)
	b.cyl(dark, 1.3, 1.6, 1.6, Vector3(0, 1.0, 3.8), Vector3(90, 0, 0), 12)
	b.ell(glow, 1.0, 1.0, Vector3(0, 1.1, 4.5), Vector3.ZERO, Vector3(1, 1, 0.3), 10)
	b.commit(root, "Body")
	var core := Bake.new()
	core.gem(glow, 1.2, 4.4, Vector3(0, -2.2, 0), Vector3.ZERO, 6)
	core.gem(glass, 0.7, 3.0, Vector3(1.2, -1.6, 0.4), Vector3(0, 0, -12), 5)
	core.gem(glass, 0.6, 2.4, Vector3(-1.1, -1.4, -0.6), Vector3(0, 0, 14), 5)
	_part(root, "Bob_BigCore", Vector3(0, 7.4, 0), core)
	var r1 := Bake.new()
	r1.torus(glow, 2.4, 0.09, Vector3.ZERO, Vector3(10, 0, 0), 32, 5)
	r1.gem(acc, 0.16, 0.7, Vector3(2.4, 0, 0), Vector3(0, 0, -90), 5)
	r1.gem(acc, 0.16, 0.7, Vector3(-2.4, 0, 0), Vector3(0, 0, 90), 5)
	_part(root, "Spin_Ring", Vector3(0, 6.3, 0), r1)
	var t2 := Bake.new()
	for i in 3:
		var a2: float = TAU * float(i) / 3.0 + 0.3
		t2.gem(acc, 0.45, 3.0, Vector3(cos(a2) * 2.8, 0, sin(a2) * 2.8), Vector3(sin(a2) * 14.0, 0, -cos(a2) * 14.0), 5)
		t2.gem(glow, 0.25, 1.6, Vector3(cos(a2) * 3.4, 0, sin(a2) * 3.4), Vector3(sin(a2) * 25.0, 0, -cos(a2) * 25.0), 5)
	_part(root, "T2_Crystals", Vector3(0, 3.6, 0), t2)
	var t3 := Bake.new()
	t3.torus(acc, 5.4, 0.18, Vector3.ZERO, Vector3(0, 0, 0), 36, 6)
	t3.torus(glow, 5.4, 0.06, Vector3(0, 0.12, 0), Vector3.ZERO, 36, 4)
	for i in 6:
		var a3: float = TAU * float(i) / 6.0
		t3.gem(glow, 0.2, 1.0, Vector3(cos(a3) * 5.4, 0.1, sin(a3) * 5.4), Vector3.ZERO, 4)
	_part(root, "T3_Halo", Vector3(0, 7.6, 0), t3)


static func _vs_hub(root: Node3D, p: Dictionary) -> void:
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glow: Material = p["glow"]
	var glass: Material = p["glass"]
	var b := Bake.new()
	b.cylb(dark, 7.0, 0.5, 0.1, Vector3(0, 0.25, 0), Vector3.ZERO, 6)
	b.cylb(hull, 6.4, 0.2, 0.05, Vector3(0, 0.6, 0), Vector3.ZERO, 6)
	b.torus(tg, 6.7, 0.08, Vector3(0, 0.64, 0), Vector3.ZERO, 6, 4)
	b.torus(acc, 4.6, 0.05, Vector3(0, 0.66, 0), Vector3.ZERO, 6, 4)
	# 6 painéis-pétala em volta
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		b.box(hull, Vector3(2.0, 2.2, 0.5), Vector3(cos(a) * 5.0, 1.8, sin(a) * 5.0), Vector3(0, -rad_to_deg(a) + 90.0, 12), 0.14, Vector2(0.85, 0.7))
		b.box(glow, Vector3(1.4, 0.06, 0.06), Vector3(cos(a) * 4.7, 2.5, sin(a) * 4.7), Vector3(0, -rad_to_deg(a) + 90.0, 0), 0.0)
		b.cyl(dark, 0.15, 0.2, 0.8, Vector3(cos(a) * 5.0, 0.9, sin(a) * 5.0), Vector3.ZERO, 8)
	# torre central: pedestal + fuste branco + cápsula
	b.cylb(hull, 3.2, 1.6, 0.2, Vector3(0, 1.4, 0), Vector3.ZERO, 12)
	b.cyl(dark, 2.2, 2.8, 0.5, Vector3(0, 2.4, 0), Vector3.ZERO, 12)
	b.cyl(hull, 1.4, 2.0, 3.6, Vector3(0, 4.4, 0), Vector3.ZERO, 12)
	b.torus(tg, 1.9, 0.09, Vector3(0, 3.2, 0), Vector3.ZERO, 22, 5)
	b.torus(acc, 1.6, 0.08, Vector3(0, 5.0, 0), Vector3.ZERO, 22, 5)
	b.cyl(dark, 1.0, 1.4, 0.4, Vector3(0, 6.4, 0), Vector3.ZERO, 12)
	b.box(dark, Vector3(2.4, 1.8, 0.4), Vector3(0, 1.3, 3.0), Vector3.ZERO, 0.06)
	b.box(glow, Vector3(2.0, 0.06, 0.06), Vector3(0, 2.2, 3.22), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	var core := Bake.new()
	core.ell(hull, 1.3, 1.3, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 16)
	core.ell(glow, 0.7, 0.7, Vector3(0, 0, 0.7), Vector3.ZERO, Vector3(1, 1, 0.5), 12)
	core.ell(glass, 0.5, 0.5, Vector3(0, 0.5, -0.8), Vector3.ZERO, Vector3(1, 1, 0.4), 10)
	_part(root, "Bob_Core", Vector3(0, 8.0, 0), core)
	var r1 := Bake.new()
	r1.torus(acc, 2.2, 0.1, Vector3.ZERO, Vector3(0, 0, 0), 32, 5)
	r1.torus(glow, 2.0, 0.04, Vector3.ZERO, Vector3.ZERO, 32, 4)
	_part(root, "Spin_RingA", Vector3(0, 8.0, 0), r1)
	var r2 := Bake.new()
	r2.torus(tg, 1.8, 0.07, Vector3.ZERO, Vector3(90, 0, 0), 28, 5)
	_part(root, "Spin_RingFastB", Vector3(0, 8.0, 0), r2)
	var t2 := Bake.new()
	for i in 3:
		var a2: float = TAU * float(i) / 3.0 + 0.5
		t2.box(hull, Vector3(0.9, 3.0, 0.9), Vector3(cos(a2) * 3.4, 1.5, sin(a2) * 3.4), Vector3.ZERO, 0.12, Vector2(0.7, 0.7))
		t2.ell(glow, 0.3, 0.3, Vector3(cos(a2) * 3.4, 3.3, sin(a2) * 3.4), Vector3.ZERO, Vector3.ONE, 8)
	_part(root, "T2_Pylons", Vector3(0, 0.6, 0), t2)
	var t3 := Bake.new()
	t3.torus(acc, 4.4, 0.16, Vector3.ZERO, Vector3.ZERO, 36, 6)
	t3.torus(glow, 4.4, 0.05, Vector3(0, 0.1, 0), Vector3.ZERO, 36, 4)
	for i in 4:
		var a3: float = TAU * float(i) / 4.0
		t3.box(metal, Vector3(0.3, 1.8, 0.3), Vector3(cos(a3) * 4.4, -0.9, sin(a3) * 4.4), Vector3.ZERO, 0.05)
	_part(root, "T3_Halo", Vector3(0, 6.6, 0), t3)


# =================================================================================== torreta

static func build_turret(faction: String) -> Node3D:
	var root := Node3D.new()
	root.name = "%s_turret" % faction
	var p: Dictionary = Kit.palette(faction)
	var hull: Material = p["hull"]
	var dark: Material = p["dark"]
	var metal: Material = p["metal"]
	var acc: Material = p["accent"]
	var paint: Material = p["paint"]
	var tg: Material = p["tglow"]
	var glow: Material = p["glow"]
	var b := Bake.new()
	var h := Bake.new()
	var head_y: float = 1.5
	match faction:
		"cx":
			b.cylb(dark, 1.4, 0.3, 0.06, Vector3(0, 0.15, 0), Vector3.ZERO, 10)
			b.cyl(hull, 0.5, 0.9, 1.4, Vector3(0, 1.0, 0), Vector3.ZERO, 8)
			b.torus(tg, 0.85, 0.05, Vector3(0, 0.45, 0), Vector3.ZERO, 16, 4)
			for i in 3:
				var a: float = TAU * float(i) / 3.0
				b.gem(acc, 0.2, 1.4, Vector3(cos(a) * 1.0, 0.3, sin(a) * 1.0), Vector3(sin(a) * 12.0, 0, -cos(a) * 12.0), 5)
			head_y = 1.9
			h.ell(paint, 0.5, 0.4, Vector3(0, 0.1, 0), Vector3.ZERO, Vector3.ONE, 10)
			h.gem(glow, 0.22, 1.3, Vector3(0, 0.2, 0.6), Vector3(90, 0, 0), 6)
			h.gem(acc, 0.12, 0.8, Vector3(0.4, 0.3, 0.2), Vector3(70, 0, -10), 5, 0.0, true)
			h.torus(glow, 0.3, 0.04, Vector3(0, 0.2, 0.4), Vector3(90, 0, 0), 14, 4)
		"vs":
			b.cylb(dark, 1.4, 0.3, 0.06, Vector3(0, 0.15, 0), Vector3.ZERO, 6)
			b.cylb(hull, 1.0, 1.3, 0.12, Vector3(0, 0.95, 0), Vector3.ZERO, 6)
			b.torus(tg, 1.05, 0.05, Vector3(0, 0.45, 0), Vector3.ZERO, 6, 4)
			b.torus(acc, 0.8, 0.04, Vector3(0, 1.3, 0), Vector3.ZERO, 12, 4)
			head_y = 1.9
			h.cyl(metal, 0.3, 0.5, 0.5, Vector3(0, 0.0, 0), Vector3.ZERO, 8)
			h.cyl(paint, 0.05, 0.3, 1.4, Vector3(0, 0.1, 0.5), Vector3(90, 0, 0), 4, false)
			h.ell(glow, 0.14, 0.14, Vector3(0, 0.1, 1.2), Vector3.ZERO, Vector3.ONE, 8)
			h.torus(acc, 0.42, 0.04, Vector3(0, 0.0, 0.2), Vector3(90, 0, 0), 14, 4)
		_:
			b.cylb(dark, 1.5, 0.3, 0.06, Vector3(0, 0.15, 0), Vector3.ZERO, 8)
			b.cylb(hull, 1.0, 1.0, 0.1, Vector3(0, 0.8, 0), Vector3.ZERO, 8)
			b.cyl(paint, 1.05, 1.05, 0.2, Vector3(0, 1.25, 0), Vector3.ZERO, 8)
			b.torus(tg, 1.45, 0.05, Vector3(0, 0.33, 0), Vector3.ZERO, 8, 4)
			b.box(acc, Vector3(0.5, 0.1, 0.1), Vector3(0, 0.7, 1.02), Vector3.ZERO, 0.0)
			head_y = 1.5
			h.box(hull, Vector3(1.1, 0.7, 1.2), Vector3(0, 0.35, 0), Vector3.ZERO, 0.12, Vector2(0.85, 0.8))
			h.box(paint, Vector3(0.8, 0.25, 0.7), Vector3(0, 0.8, -0.1), Vector3.ZERO, 0.06)
			for sx in [-1.0, 1.0]:
				h.cyl(metal, 0.07, 0.07, 1.4, Vector3(sx * 0.3, 0.45, 1.0), Vector3(90, 0, 0), 8)
				h.cyl(acc, 0.1, 0.1, 0.18, Vector3(sx * 0.3, 0.45, 1.65), Vector3(90, 0, 0), 8)
			h.box(tg, Vector3(0.6, 0.05, 0.04), Vector3(0, 0.55, 0.62), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	var head: Node3D = _pivot(root, "Head", Vector3(0, head_y, 0))
	h.commit(head, "HeadMesh")
	return root


# =================================================================================== plataforma de slot (8 m)

static func build_pad(faction: String) -> Node3D:
	var root := Node3D.new()
	root.name = "%s_pad" % faction
	var p: Dictionary = Kit.palette(faction)
	var b := Bake.new()
	var dark: Material = p["dark"]
	var hull: Material = p["hull"]
	var acc: Material = p["accent"]
	var tg: Material = p["tglow"]
	var metal: Material = p["metal"]
	var glow: Material = p["glow"]
	match faction:
		"cx":
			b.cylb(dark, 4.0, 0.22, 0.05, Vector3(0, 0.11, 0), Vector3.ZERO, 28)
			b.cylb(hull, 3.5, 0.08, 0.02, Vector3(0, 0.24, 0), Vector3.ZERO, 28)
			b.torus(tg, 3.8, 0.06, Vector3(0, 0.26, 0), Vector3.ZERO, 36, 4)
			b.torus(acc, 3.1, 0.04, Vector3(0, 0.3, 0), Vector3.ZERO, 32, 4)
			for i in 6:
				var a: float = TAU * float(i) / 6.0
				b.gem(glow, 0.14, 0.5, Vector3(cos(a) * 3.85, 0.2, sin(a) * 3.85), Vector3.ZERO, 5)
		"vs":
			b.cylb(dark, 4.0, 0.22, 0.05, Vector3(0, 0.11, 0), Vector3.ZERO, 6)
			b.cylb(hull, 3.5, 0.08, 0.02, Vector3(0, 0.24, 0), Vector3.ZERO, 6)
			b.torus(tg, 3.8, 0.06, Vector3(0, 0.27, 0), Vector3.ZERO, 6, 4)
			b.torus(acc, 2.0, 0.04, Vector3(0, 0.3, 0), Vector3.ZERO, 6, 4)
			for i in 6:
				var a2: float = TAU * float(i) / 6.0
				b.box(metal, Vector3(0.5, 0.2, 0.5), Vector3(cos(a2) * 3.7, 0.2, sin(a2) * 3.7), Vector3(0, -rad_to_deg(a2), 0), 0.04)
		_:
			b.cylb(dark, 4.0, 0.22, 0.05, Vector3(0, 0.11, 0), Vector3.ZERO, 8)
			b.cylb(hull, 3.5, 0.08, 0.02, Vector3(0, 0.24, 0), Vector3.ZERO, 8)
			b.torus(tg, 3.8, 0.06, Vector3(0, 0.27, 0), Vector3.ZERO, 8, 4)
			for i in 4:
				var a3: float = TAU * float(i) / 4.0 + PI * 0.25
				b.box(acc, Vector3(1.0, 0.06, 0.25), Vector3(cos(a3) * 3.2, 0.3, sin(a3) * 3.2), Vector3(0, -rad_to_deg(a3) + 90.0, 0), 0.0)
			b.box(acc, Vector3(0.9, 0.04, 0.12), Vector3(0, 0.29, 0), Vector3.ZERO, 0.0)
			b.box(acc, Vector3(0.12, 0.04, 0.9), Vector3(0, 0.29, 0), Vector3.ZERO, 0.0)
	b.commit(root, "Body", Vector3.ZERO, false)
	return root
