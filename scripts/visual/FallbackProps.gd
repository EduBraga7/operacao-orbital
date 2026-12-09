extends RefCounted
## Fallbacks procedurais de PROPS (rochas, penhasco, cristais, destroços, plantas, espiras), pontos de captura,
## caixa de suprimentos e plataforma de expansão. Nomes de material seguem o GLB do Blender
## ("Rock", "RockTop", "RockVein", "Crystal", "Plant", "PlantGlow", "Metal", "MetalDark", "TeamGlow"...) para que
## Models faça o tingimento por bioma. OWNER: models-lib.

const Kit = preload("res://scripts/visual/ModelKit.gd")
const Bake = preload("res://scripts/visual/ModelBake.gd")


static func _pivot(parent: Node3D, nm: String, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n


static func _rock() -> StandardMaterial3D:
	return Kit.mat(Color(0.45, 0.36, 0.30), 0.0, 0.92, Color(0, 0, 0, 0), 0.0, "Rock")


static func _rock_top() -> StandardMaterial3D:
	return Kit.mat(Color(0.58, 0.50, 0.42), 0.0, 0.95, Color(0, 0, 0, 0), 0.0, "RockTop")


static func _vein() -> StandardMaterial3D:
	return Kit.mat(Color(0.30, 0.22, 0.20), 0.0, 0.8, Color(0, 0, 0, 0), 0.0, "RockVein")


static func _crystal() -> StandardMaterial3D:
	return Kit.mat(Color(0.35, 0.8, 1.0), 0.1, 0.12, Color(0.35, 0.8, 1.0), 1.4, "Crystal")


static func _plant() -> StandardMaterial3D:
	return Kit.mat(Color(0.25, 0.55, 0.35), 0.0, 0.7, Color(0, 0, 0, 0), 0.0, "Plant")


static func _plant_glow() -> StandardMaterial3D:
	return Kit.mat(Color(0.6, 1.0, 0.7), 0.0, 0.4, Color(0.6, 1.0, 0.7), 2.2, "PlantGlow")


static func _metal() -> StandardMaterial3D:
	return Kit.mat(Color(0.42, 0.43, 0.45), 0.7, 0.45, Color(0, 0, 0, 0), 0.0, "Metal")


static func _metal_dark() -> StandardMaterial3D:
	return Kit.mat(Color(0.16, 0.16, 0.18), 0.6, 0.55, Color(0, 0, 0, 0), 0.0, "MetalDark")


static func _hazard() -> StandardMaterial3D:
	return Kit.mat(Color(0.8, 0.5, 0.12), 0.3, 0.6, Color(0, 0, 0, 0), 0.0, "Hazard")


# =================================================================================== props

static func build_prop(model_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = model_id
	var b := Bake.new()
	var rock: Material = _rock()
	var top: Material = _rock_top()
	var vein: Material = _vein()
	var cry: Material = _crystal()
	var mt: Material = _metal()
	var md: Material = _metal_dark()
	var pl: Material = _plant()
	var pg: Material = _plant_glow()
	match model_id:
		"rock_small_a":
			b.add(rock, Kit.rock(1, 1.4, 1.1, 1.2), Vector3.ZERO, Vector3(0, 20, 0))
			b.add(top, Kit.rock(2, 0.8, 0.35, 0.8, 0.2), Vector3(0.1, 1.0, 0.0), Vector3(0, 70, 0))
			b.add(rock, Kit.rock(3, 0.6, 0.5, 0.6), Vector3(1.4, 0.0, 0.6), Vector3(0, 10, 0))
			b.add(vein, Kit.rock(4, 0.3, 0.2, 0.3), Vector3(-1.1, 0.0, 0.9))
		"rock_small_b":
			b.add(rock, Kit.rock(5, 1.1, 1.5, 1.0), Vector3.ZERO, Vector3(0, -30, 0))
			b.add(top, Kit.rock(6, 0.6, 0.35, 0.6, 0.2), Vector3(0.0, 1.55, 0.0))
			b.add(rock, Kit.rock(7, 0.7, 0.6, 0.8), Vector3(-1.3, 0.0, -0.4), Vector3(0, 50, 0))
			b.add(vein, Kit.rock(8, 0.3, 0.25, 0.3), Vector3(0.9, 0.0, 1.0))
		"rock_large_a":
			b.add(rock, Kit.rock(11, 3.2, 2.8, 2.9), Vector3.ZERO, Vector3(0, 15, 0))
			b.add(top, Kit.rock(12, 2.0, 0.9, 1.8, 0.2), Vector3(0.2, 2.4, 0.0), Vector3(0, 60, 0))
			b.add(rock, Kit.rock(13, 1.6, 1.8, 1.5), Vector3(2.9, 0.0, 1.4), Vector3(0, 20, 0))
			b.add(rock, Kit.rock(14, 1.3, 1.2, 1.2), Vector3(-2.6, 0.0, -1.6))
			b.add(vein, Kit.rock(15, 0.8, 0.5, 0.8), Vector3(-1.0, 0.0, 2.7))
		"rock_large_b":
			b.add(rock, Kit.rock(16, 2.7, 3.6, 2.5), Vector3.ZERO, Vector3(0, -25, 0))
			b.add(top, Kit.rock(17, 1.5, 0.9, 1.4, 0.2), Vector3(0.0, 3.4, 0.0), Vector3(0, 40, 0))
			b.add(rock, Kit.rock(18, 1.8, 1.4, 1.7), Vector3(-2.7, 0.0, 1.0), Vector3(0, 35, 0))
			b.add(rock, Kit.rock(19, 1.2, 1.0, 1.4), Vector3(2.4, 0.0, -1.8))
			b.add(vein, Kit.rock(20, 0.9, 0.5, 0.9), Vector3(1.8, 0.0, 2.3))
		"cliff_a":
			# parede longa em X (~30 x 8 m), modular
			for i in 7:
				var x: float = -13.0 + float(i) * 4.4
				var h: float = 3.2 + 1.2 * sin(float(i) * 1.9) + (1.3 if i % 3 == 1 else 0.0)
				b.add(rock, Kit.rock(30 + i, 3.0, h, 2.6, 0.22), Vector3(x, 0.0, sin(float(i) * 2.3) * 0.6), Vector3(0, float(i) * 37.0, 0))
				b.add(top, Kit.rock(40 + i, 1.8, 0.7, 1.6, 0.2), Vector3(x, h * 1.55, sin(float(i) * 2.3) * 0.6), Vector3(0, float(i) * 53.0, 0))
			for j in 5:
				b.add(rock, Kit.rock(50 + j, 1.8, 2.4 + float(j % 2) * 1.2, 1.5), Vector3(-10.0 + float(j) * 5.0, 0.0, 1.8 if j % 2 == 0 else -1.6), Vector3(0, float(j) * 71.0, 0))
			b.add(vein, Kit.rock(60, 0.9, 0.5, 0.9), Vector3(4.0, 0.0, 2.6))
		"crystal_a":
			b.add(rock, Kit.rock(61, 1.6, 0.7, 1.5), Vector3.ZERO)
			b.add(cry, Kit.gem(0.7, 4.4, 6), Vector3(0, 0.2, 0), Vector3(4, 0, -6))
			b.add(cry, Kit.gem(0.45, 3.0, 5), Vector3(1.0, 0.1, 0.5), Vector3(-6, 0, -22))
			b.add(cry, Kit.gem(0.4, 2.6, 5), Vector3(-0.9, 0.1, 0.4), Vector3(8, 0, 20))
			b.add(cry, Kit.gem(0.3, 1.6, 5), Vector3(0.3, 0.1, -1.0), Vector3(-30, 0, 5))
		"crystal_b":
			b.add(rock, Kit.rock(62, 1.4, 0.6, 1.3), Vector3.ZERO)
			b.add(cry, Kit.gem(0.55, 3.2, 6), Vector3(-0.4, 0.2, 0), Vector3(0, 0, 18))
			b.add(cry, Kit.gem(0.5, 2.4, 6), Vector3(0.7, 0.1, 0.3), Vector3(10, 0, -25))
			b.add(cry, Kit.gem(0.3, 1.5, 5), Vector3(0.1, 0.1, -0.8), Vector3(-35, 0, -8))
			b.add(cry, Kit.gem(0.25, 1.2, 5), Vector3(1.1, 0.1, -0.5), Vector3(-10, 0, -40))
		"wreck_a":
			# casco de veículo destruído, inclinado
			b.box(md, Vector3(3.0, 1.1, 5.2), Vector3(0, 0.9, 0), Vector3(6, 14, 12), 0.2, Vector2(0.85, 0.85))
			b.box(mt, Vector3(2.2, 0.5, 2.4), Vector3(0.4, 1.7, -0.6), Vector3(-8, 24, 18), 0.1)
			b.box(md, Vector3(0.9, 0.7, 4.8), Vector3(-1.9, 0.4, 0.3), Vector3(0, 10, -10), 0.15)
			b.cyl(mt, 0.16, 0.16, 3.4, Vector3(0.5, 1.9, 2.4), Vector3(78, 20, 0), 8)
			b.add(rock, Kit.rock(70, 0.7, 0.4, 0.7), Vector3(1.8, 0.0, 2.2))
			b.box(_hazard(), Vector3(1.0, 0.1, 0.8), Vector3(-0.6, 1.5, 1.4), Vector3(8, 14, 12), 0.02)
		"wreck_b":
			# fuselagem de aeronave caída
			b.ell(md, 0.9, 3.0, Vector3(0, 0.9, 0), Vector3(84, 22, 8), Vector3(1, 1, 0.9), 10)
			b.prism(mt, PackedVector2Array([Vector2(0.5, 0.5), Vector2(3.4, -1.0), Vector2(0.5, -1.4)]), -0.08, 0.1, Vector3(0.4, 0.8, 0.0), Vector3(0, 22, 10))
			b.box(md, Vector3(1.4, 0.2, 1.2), Vector3(-2.2, 0.5, 1.0), Vector3(5, 70, 14), 0.04)
			b.cyl(mt, 0.5, 0.6, 1.3, Vector3(1.6, 0.8, -2.3), Vector3(88, 20, 0), 10)
			b.add(rock, Kit.rock(71, 0.8, 0.5, 0.8), Vector3(-1.6, 0.0, -1.6))
			b.box(_hazard(), Vector3(0.8, 0.1, 0.8), Vector3(-0.2, 1.1, 0.9), Vector3(10, 22, 8), 0.02)
		"plant_a":
			# bulbos em haste
			for i in 5:
				var a: float = TAU * float(i) / 5.0 + 0.4
				var hh: float = 2.0 + float(i % 3) * 0.7
				b.cyl(pl, 0.05, 0.16, hh, Vector3(cos(a) * 0.5, hh * 0.5, sin(a) * 0.5), Vector3(sin(a) * 10.0, 0, -cos(a) * 10.0), 6)
				b.ell(pg, 0.28, 0.28, Vector3(cos(a) * (0.5 + hh * 0.1), hh, sin(a) * (0.5 + hh * 0.1)), Vector3.ZERO, Vector3.ONE, 8)
			b.add(pl, Kit.dome(0.8, 0.3, 10), Vector3.ZERO)
		"plant_b":
			# cogumelo/anêmona alienígena
			b.cyl(pl, 0.2, 0.4, 2.4, Vector3(0, 1.2, 0), Vector3(4, 0, -3), 7)
			b.add(pl, Kit.dome(1.3, 0.8, 12), Vector3(0.1, 2.3, 0.0), Vector3(4, 0, -3))
			b.torus(pg, 1.1, 0.06, Vector3(0.1, 2.35, 0.0), Vector3(4, 0, -3), 16, 4)
			for i in 6:
				var a2: float = TAU * float(i) / 6.0
				b.cyl(pl, 0.03, 0.08, 1.3, Vector3(cos(a2) * 0.9, 0.7, sin(a2) * 0.9), Vector3(sin(a2) * 40.0, 0, -cos(a2) * 40.0), 5)
				b.ell(pg, 0.12, 0.12, Vector3(cos(a2) * 1.3, 0.2, sin(a2) * 1.3), Vector3.ZERO, Vector3.ONE, 6)
		"spire_a":
			# espira de rocha alta (~12 m)
			b.add(rock, Kit.rock(80, 2.3, 2.6, 2.2), Vector3.ZERO)
			b.add(rock, Kit.gem(1.7, 7.0, 6, 0.0), Vector3(0, 1.4, 0), Vector3(0, 20, 0))
			b.add(top, Kit.gem(0.9, 4.5, 6, 0.0), Vector3(0.2, 7.5, 0.1), Vector3(2, 0, -3))
			b.add(rock, Kit.gem(0.9, 4.2, 5, 0.0), Vector3(1.7, 0.3, 0.9), Vector3(0, 0, -14))
			b.add(vein, Kit.gem(0.5, 2.0, 5, 0.0), Vector3(-1.5, 0.3, 1.0), Vector3(8, 0, 10))
		"debris_a":
			for i in 7:
				var a3: float = float(i) * 2.399
				var rr: float = 0.8 + float(i) * 0.38
				var mm: Material = mt if i % 2 == 0 else md
				b.box(mm, Vector3(1.4 + float(i % 3) * 0.5, 0.12, 0.9 + float(i % 2) * 0.6), Vector3(cos(a3) * rr, 0.12 + float(i % 3) * 0.12, sin(a3) * rr), Vector3(float(i * 13 % 25) - 10.0, float(i) * 47.0, float(i * 7 % 20) - 8.0), 0.03)
			b.cyl(md, 0.35, 0.35, 1.2, Vector3(0.6, 0.35, -0.5), Vector3(80, 30, 0), 8)
			b.add(rock, Kit.rock(81, 0.5, 0.3, 0.5), Vector3(-1.0, 0.0, 0.7))
		_:
			b.add(rock, Kit.rock(1, 1.3, 1.0, 1.2), Vector3.ZERO)
	b.commit(root, "Body")
	return root


# =================================================================================== captura / caixa / expansão

static func build_capture(point_type: String) -> Node3D:
	var root := Node3D.new()
	root.name = "capture_%s" % point_type
	var mt: Material = _metal()
	var md: Material = _metal_dark()
	var hz: Material = _hazard()
	var tg: Material = Kit.team_glow()
	var tp: Material = Kit.team_paint()
	var b := Bake.new()
	b.cylb(md, 4.0, 0.4, 0.08, Vector3(0, 0.2, 0), Vector3.ZERO, 20)
	b.cylb(mt, 3.4, 0.12, 0.03, Vector3(0, 0.44, 0), Vector3.ZERO, 20)
	b.torus(tg, 3.6, 0.09, Vector3(0, 0.5, 0), Vector3.ZERO, 36, 5)
	match point_type:
		"energy":
			# nó de energia: bobina empilhada com esfera e arcos
			for i in 5:
				var r: float = 1.5 - float(i) * 0.22
				b.cylb(md, r, 0.45, 0.06, Vector3(0, 0.9 + float(i) * 0.55, 0), Vector3.ZERO, 14)
				b.torus(tg, r + 0.02, 0.05, Vector3(0, 1.08 + float(i) * 0.55, 0), Vector3.ZERO, 20, 4)
			b.cyl(mt, 0.3, 0.45, 1.6, Vector3(0, 4.3, 0), Vector3.ZERO, 10)
			for i in 3:
				var a: float = TAU * float(i) / 3.0
				b.cyl(md, 0.12, 0.22, 3.4, Vector3(cos(a) * 2.5, 2.1, sin(a) * 2.5), Vector3(sin(a) * 14.0, 0, -cos(a) * 14.0), 8)
				b.cyl(tp, 0.2, 0.2, 0.5, Vector3(cos(a) * 2.5, 0.8, sin(a) * 2.5), Vector3.ZERO, 8)
				b.ell(tg, 0.2, 0.2, Vector3(cos(a) * 2.9, 3.9, sin(a) * 2.9), Vector3.ZERO, Vector3.ONE, 8)
			b.commit(root, "Body")
			var orb := Bake.new()
			orb.ell(tg, 0.7, 0.7, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 12)
			orb.torus(mt, 1.0, 0.05, Vector3.ZERO, Vector3(70, 0, 0), 20, 4)
			var o: Node3D = _pivot(root, "Bob_Orb", Vector3(0, 5.6, 0))
			orb.commit(o, "Mesh")
			var rg := Bake.new()
			rg.torus(tg, 1.4, 0.06, Vector3.ZERO, Vector3(14, 0, 0), 24, 4)
			var s: Node3D = _pivot(root, "Spin_Ring", Vector3(0, 4.6, 0))
			rg.commit(s, "Mesh")
		"control":
			# torre-farol: haste alta com coroa giratória e bandeirola
			b.cyl(mt, 0.5, 1.3, 1.2, Vector3(0, 1.1, 0), Vector3.ZERO, 8)
			b.cyl(md, 0.3, 0.5, 6.0, Vector3(0, 4.7, 0), Vector3.ZERO, 8)
			for i in 3:
				var a2: float = TAU * float(i) / 3.0 + 0.5
				b.box(md, Vector3(0.25, 3.2, 0.25), Vector3(cos(a2) * 1.0, 1.8, sin(a2) * 1.0), Vector3(sin(a2) * -12.0, 0, cos(a2) * 12.0), 0.04)
				b.box(hz, Vector3(0.9, 0.3, 0.9), Vector3(cos(a2) * 2.6, 0.6, sin(a2) * 2.6), Vector3(0, -rad_to_deg(a2), 0), 0.05)
			b.torus(tg, 0.9, 0.08, Vector3(0, 2.2, 0), Vector3.ZERO, 20, 4)
			b.torus(tg, 0.6, 0.07, Vector3(0, 4.2, 0), Vector3.ZERO, 20, 4)
			b.box(tp, Vector3(1.4, 0.9, 0.06), Vector3(0.8, 7.0, 0), Vector3.ZERO, 0.0)
			b.commit(root, "Body")
			var crown := Bake.new()
			crown.torus(mt, 0.9, 0.07, Vector3.ZERO, Vector3.ZERO, 22, 5)
			for i in 4:
				var a3: float = TAU * float(i) / 4.0
				crown.box(tg, Vector3(0.2, 0.5, 0.2), Vector3(cos(a3) * 0.9, 0.3, sin(a3) * 0.9), Vector3(0, -rad_to_deg(a3), 0), 0.02)
			var c: Node3D = _pivot(root, "Spin_Crown", Vector3(0, 7.8, 0))
			crown.commit(c, "Mesh")
			var orb2 := Bake.new()
			orb2.ell(tg, 0.5, 0.5, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 12)
			var o2: Node3D = _pivot(root, "Bob_Beacon", Vector3(0, 8.9, 0))
			orb2.commit(o2, "Mesh")
		_:
			# extrator de suprimentos: torre de sondagem com tubos e tanques
			b.cylb(mt, 1.5, 1.0, 0.1, Vector3(0, 1.0, 0), Vector3.ZERO, 12)
			b.box(md, Vector3(0.28, 5.0, 0.28), Vector3(1.0, 3.0, 1.0), Vector3(0, 0, 4), 0.04)
			b.box(md, Vector3(0.28, 5.0, 0.28), Vector3(-1.0, 3.0, 1.0), Vector3(0, 0, -4), 0.04)
			b.box(md, Vector3(0.28, 5.0, 0.28), Vector3(0.0, 3.0, -1.2), Vector3(4, 0, 0), 0.04)
			b.box(mt, Vector3(2.4, 0.3, 2.4), Vector3(0, 5.4, 0), Vector3.ZERO, 0.06, Vector2(0.8, 0.8))
			b.cyl(md, 0.12, 0.12, 3.2, Vector3(0, 3.6, 0), Vector3.ZERO, 8)
			for sx in [-1.0, 1.0]:
				b.ell(tp, 0.8, 0.9, Vector3(sx * 2.5, 1.3, 0.4), Vector3.ZERO, Vector3.ONE, 10)
				b.cyl(md, 0.12, 0.12, 2.6, Vector3(sx * 1.6, 0.9, 0.4), Vector3(0, 0, 90), 8)
			b.torus(tg, 1.4, 0.07, Vector3(0, 2.1, 0), Vector3.ZERO, 20, 4)
			b.box(hz, Vector3(0.8, 0.12, 0.3), Vector3(0, 0.5, 3.0), Vector3.ZERO, 0.0)
			b.commit(root, "Body")
			var dr := Bake.new()
			dr.cyl(mt, 0.02, 0.35, 1.8, Vector3(0, -0.9, 0), Vector3.ZERO, 8)
			dr.torus(md, 0.3, 0.05, Vector3(0, -0.4, 0), Vector3.ZERO, 12, 4)
			var d: Node3D = _pivot(root, "Spin_FastDrill", Vector3(0, 5.0, 0))
			dr.commit(d, "Mesh")
			var lamp := Bake.new()
			lamp.ell(tg, 0.2, 0.2, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, 8)
			var l: Node3D = _pivot(root, "Bob_Lamp", Vector3(0, 6.3, 0))
			lamp.commit(l, "Mesh")
	return root


static func build_crate() -> Node3D:
	var root := Node3D.new()
	root.name = "supply_crate"
	var b := Bake.new()
	var md: Material = _metal_dark()
	var mt: Material = _metal()
	var tg: Material = Kit.team_glow()
	var hz: Material = _hazard()
	b.box(mt, Vector3(1.5, 1.2, 1.5), Vector3(0, 0.6, 0), Vector3.ZERO, 0.1)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			b.box(md, Vector3(0.22, 1.28, 0.22), Vector3(sx * 0.7, 0.6, sz * 0.7), Vector3.ZERO, 0.04)
	b.box(md, Vector3(1.62, 0.18, 1.62), Vector3(0, 1.2, 0), Vector3.ZERO, 0.05)
	b.box(md, Vector3(1.62, 0.18, 1.62), Vector3(0, 0.1, 0), Vector3.ZERO, 0.05)
	b.box(tg, Vector3(1.0, 0.1, 0.06), Vector3(0, 0.75, 0.77), Vector3.ZERO, 0.0)
	b.box(tg, Vector3(1.0, 0.1, 0.06), Vector3(0, 0.75, -0.77), Vector3.ZERO, 0.0)
	b.box(tg, Vector3(0.06, 0.1, 1.0), Vector3(0.77, 0.75, 0), Vector3.ZERO, 0.0)
	b.box(tg, Vector3(0.06, 0.1, 1.0), Vector3(-0.77, 0.75, 0), Vector3.ZERO, 0.0)
	b.box(hz, Vector3(0.5, 0.05, 0.5), Vector3(0, 1.31, 0), Vector3.ZERO, 0.01)
	b.box(tg, Vector3(0.3, 0.06, 0.06), Vector3(0, 1.36, 0), Vector3.ZERO, 0.0)
	b.commit(root, "Body")
	return root


static func build_expansion_pad() -> Node3D:
	var root := Node3D.new()
	root.name = "expansion_pad"
	var b := Bake.new()
	var md: Material = _metal_dark()
	var mt: Material = _metal()
	var hz: Material = _hazard()
	var tg: Material = Kit.team_glow()
	b.cylb(md, 7.0, 0.3, 0.06, Vector3(0, 0.15, 0), Vector3.ZERO, 32)
	b.cylb(mt, 6.2, 0.1, 0.02, Vector3(0, 0.32, 0), Vector3.ZERO, 32)
	b.torus(tg, 6.6, 0.1, Vector3(0, 0.36, 0), Vector3.ZERO, 48, 4)
	b.torus(mt, 4.2, 0.05, Vector3(0, 0.38, 0), Vector3.ZERO, 40, 4)
	b.torus(tg, 1.6, 0.06, Vector3(0, 0.38, 0), Vector3.ZERO, 28, 4)
	for i in 8:
		var a: float = TAU * float(i) / 8.0
		b.box(hz, Vector3(1.6, 0.06, 0.4), Vector3(cos(a) * 5.4, 0.38, sin(a) * 5.4), Vector3(0, -rad_to_deg(a) + 90.0, 0), 0.01)
	for i in 4:
		var a2: float = TAU * float(i) / 4.0 + PI * 0.25
		b.box(md, Vector3(0.9, 0.2, 0.9), Vector3(cos(a2) * 7.0, 0.25, sin(a2) * 7.0), Vector3(0, -rad_to_deg(a2), 0), 0.05)
	b.box(mt, Vector3(0.18, 0.05, 2.4), Vector3(0, 0.38, 0), Vector3.ZERO, 0.0)
	b.box(mt, Vector3(2.4, 0.05, 0.18), Vector3(0, 0.38, 0), Vector3.ZERO, 0.0)
	b.commit(root, "Body", Vector3.ZERO, false)
	return root
