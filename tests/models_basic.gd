extends Node
## Teste headless do autoload Models: cria todos os visuais (com e sem GLB), aplica cor/tier/construção/flash
## e verifica as convenções de nós. Uso: godot --headless --path . --quit-after 600 res://tests/models_basic.tscn

const Roster = preload("res://tests/models_roster.gd")
const FUnits = preload("res://scripts/visual/FallbackUnits.gd")
const FBuildings = preload("res://scripts/visual/FallbackBuildings.gd")
const FProps = preload("res://scripts/visual/FallbackProps.gd")

const TURRET_UNITS: Array[String] = ["cet_titan", "cet_bastion", "cx_colossus", "vs_monolith"]
const PLAYER := Color(0.2, 0.6, 1.0)

var _fails: int = 0
var _checks: int = 0
var _created: int = 0


func _ready() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for glb in [false, true]:
		Models.use_glb = glb
		_test_units(glb)
		_test_buildings(glb)
		_test_misc(glb)
		_test_props(glb)
	Models.use_glb = false
	_test_fallback_builders()
	_test_squad_offsets()
	_test_construction_and_flash()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans_after - orphans_before <= 0, "vazamento de nós órfãos: %d -> %d" % [orphans_before, orphans_after])
	print("models_basic: %d visuais, %d verificações, %d falhas" % [_created, _checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHA: ", msg)


func _mount(n: Node3D) -> void:
	_created += 1
	add_child(n)


## Aplica cor, tier, construção e flash; verifica efeitos básicos; libera o nó.
func _exercise(n: Node3D, label: String, expect_team: bool = true) -> void:
	_check(n != null, label + ": nulo")
	if n == null:
		return
	_mount(n)
	Models.apply_team_color(n, PLAYER)
	Models.set_visual_tier(n, 2)
	Models.set_visual_tier(n, 3)
	Models.set_visual_tier(n, 1)
	if expect_team and Models.model_source(n) == "fallback":
		_check(_has_team_override(n, PLAYER), label + ": sem material de time tingido")
	Models.set_construction_look(n, 0.4)
	Models.set_construction_look(n, 0.4)
	_check(_any_override(n), label + ": construção sem material_override")
	Models.set_construction_look(n, 1.0)
	_check(not _any_override(n), label + ": material_override não restaurado")
	Models.apply_team_color(n, Color(1, 0.3, 0.2))
	Models.flash(n, Color(1, 1, 1), 0.05)
	Models.flash(n, Color(1, 0.5, 0.1), 0.1)
	Models.attach_animator(n, true)
	Models.attach_animator(n, true)
	n.queue_free()


func _test_units(glb: bool) -> void:
	for f in Roster.UNITS:
		for row in Roster.UNITS[f]:
			var d: Dictionary = Roster.unit_def(row)
			var uid: String = d["id"]
			var n: Node3D = Models.create_unit_visual(f, d, PLAYER)
			var label: String = "unidade %s (glb=%s)" % [uid, glb]
			if not glb:
				_check(Models.model_source(n) == "fallback", label + ": deveria ser fallback")
			if str(d["class"]) == "infantry":
				var members: Array = n.get_meta("members", [])
				_check(members.size() == int(d["squad_size"]), label + ": membros=%d esperado=%d" % [members.size(), int(d["squad_size"])])
				for i in members.size():
					_check(n.get_node_or_null("Member%d" % i) == members[i], label + ": Member%d ausente" % i)
				# formação dentro do raio da unidade
				for m in members:
					var p: Vector3 = (m as Node3D).position
					_check(Vector2(p.x, p.z).length() <= float(d["radius"]) * 1.6, label + ": membro fora do raio")
			elif not glb and uid in TURRET_UNITS:
				_check(n.find_child("Turret", true, false) != null, label + ": sem nó Turret")
			_check(_count_meshes(n) > 0, label + ": sem malhas")
			_exercise(n, label)


func _test_buildings(glb: bool) -> void:
	for f in Roster.UNITS:
		for b in Roster.BUILDINGS:
			var n: Node3D = Models.create_building_visual(f, b, {"model": "%s_%s" % [f, b]}, PLAYER)
			_check(_count_meshes(n) > 0, "prédio %s_%s: sem malhas" % [f, b])
			_exercise(n, "prédio %s_%s (glb=%s)" % [f, b, glb])
		for main in [true, false]:
			var h: Node3D = Models.create_hub_visual(f, {"model": "%s_hub" % f}, PLAYER, main)
			Models.set_visual_tier(h, 3)
			if not glb:
				_check(h.find_child("T2_*", true, false) != null, "base %s: sem peças T2_" % f)
				_check(h.find_child("T3_*", true, false) != null, "base %s: sem peças T3_" % f)
				Models.set_visual_tier(h, 1)
				var t2: Node = h.find_child("T2_*", true, false)
				if t2 is Node3D:
					_check(not (t2 as Node3D).visible, "base %s: T2_ visível no tier 1" % f)
			_exercise(h, "base %s main=%s (glb=%s)" % [f, main, glb])
		var t: Node3D = Models.create_turret_visual(f, {"model": "%s_turret" % f}, PLAYER)
		if not glb:
			_check(t.find_child("Head", true, false) != null, "torreta %s: sem nó Head" % f)
		_exercise(t, "torreta %s (glb=%s)" % [f, glb])
		_exercise(Models.create_slot_pad_visual(f), "plataforma %s (glb=%s)" % [f, glb])


func _test_misc(glb: bool) -> void:
	for pt in ["supply", "energy", "control", "invalido"]:
		var n: Node3D = Models.create_capture_visual(pt)
		_exercise(n, "captura %s (glb=%s)" % [pt, glb])
	_exercise(Models.create_crate_visual(), "caixa (glb=%s)" % glb)
	_exercise(Models.create_expansion_pad_visual(), "expansão (glb=%s)" % glb)


func _test_props(glb: bool) -> void:
	for kind in ["rock_small", "rock_large", "cliff", "crystal", "wreck", "plant", "spire", "debris", "desconhecido"]:
		for biome in Roster.BIOMES:
			for s in [1, 2, 7, -3]:
				var n: Node3D = Models.create_prop(kind, s, biome)
				_check(n.get_child_count() == 1, "prop %s: invólucro sem filho" % kind)
				_check(_count_meshes(n) > 0, "prop %s/%s: sem malhas" % [kind, biome])
				_mount(n)
				n.queue_free()
	# determinismo pela seed
	var a: Node3D = Models.create_prop("rock_large", 42, "ice")
	var b: Node3D = Models.create_prop("rock_large", 42, "ice")
	_check(is_equal_approx(a.get_child(0).rotation.y, b.get_child(0).rotation.y), "prop não determinístico (giro)")
	_check(a.get_child(0).scale.is_equal_approx(b.get_child(0).scale), "prop não determinístico (escala)")
	a.free()
	b.free()
	# tintura por bioma muda a cor da rocha
	var d: Node3D = Models.create_prop("rock_large", 5, "desert")
	var v: Node3D = Models.create_prop("rock_large", 5, "volcanic")
	_check(_first_color(d, "Rock") != _first_color(v, "Rock"), "biomas não alteram a cor da rocha (glb=%s)" % glb)
	d.free()
	v.free()


## Chama os construtores de fallback diretamente (independe de GLBs existirem).
func _test_fallback_builders() -> void:
	for f in Roster.UNITS:
		for row in Roster.UNITS[f]:
			var d: Dictionary = Roster.unit_def(row)
			var n: Node3D = FUnits.build(f, d["id"], d)
			_check(n != null and _count_meshes(n) > 0, "FUnits.build %s" % d["id"])
			n.free()
		for b in Roster.BUILDINGS:
			var n2: Node3D = FBuildings.build_building(f, b, {})
			_check(_count_meshes(n2) > 0, "FBuildings.build_building %s_%s" % [f, b])
			n2.free()
		for fn in [FBuildings.build_hub, FBuildings.build_turret, FBuildings.build_pad]:
			var n3: Node3D = (fn as Callable).call(f)
			_check(_count_meshes(n3) > 0, "FBuildings %s" % f)
			n3.free()
	for pid in Roster.PROP_IDS:
		if pid.begins_with("capture_") or pid == "supply_crate" or pid == "expansion_pad":
			continue
		var n4: Node3D = FProps.build_prop(pid)
		_check(_count_meshes(n4) > 0, "FProps.build_prop %s" % pid)
		n4.free()
	for pt in ["supply", "energy", "control"]:
		var c: Node3D = FProps.build_capture(pt)
		_check(c.find_child("Spin_*", true, false) != null or c.find_child("Bob_*", true, false) != null, "captura %s sem Spin/Bob" % pt)
		c.free()
	FProps.build_crate().free()
	FProps.build_expansion_pad().free()
	# fábricas desconhecidas não podem quebrar
	var u: Node3D = FUnits.build("cet", "id_inexistente", {"class": "vehicle", "radius": 2.0, "height": 2.0})
	_check(u != null, "FUnits.build desconhecido")
	u.free()
	var bb: Node3D = FBuildings.build_building("zz", "supply", {})
	_check(bb != null, "FBuildings.build_building facção desconhecida")
	bb.free()


func _test_squad_offsets() -> void:
	for n in range(1, 8):
		var offs: Array[Vector2] = Models._squad_offsets(n, 1.6)
		_check(offs.size() == n, "formação n=%d retornou %d" % [n, offs.size()])
		for i in offs.size():
			for j in range(i + 1, offs.size()):
				_check(offs[i].distance_to(offs[j]) > 0.5, "membros sobrepostos n=%d" % n)


func _test_construction_and_flash() -> void:
	var n: Node3D = Models.create_building_visual("cet", "barracks", {}, PLAYER)
	_mount(n)
	for p in [0.0, 0.1, 0.5, 0.9, 1.0]:
		Models.set_construction_look(n, p)
	_check(not _any_override(n), "construção 1.0 deveria restaurar")
	Models.set_construction_look(n, 0.3)
	Models.apply_team_color(n, Color.RED)  # recolorir durante a construção não pode quebrar
	Models.set_construction_look(n, 1.0)
	_check(_has_team_override(n, Color.RED), "cor após construção")
	Models.flash(n, Color.WHITE, 0.03)
	Models._process(0.5)
	_check(not Models._flashes.has(n.get_instance_id()), "flash não terminou")
	# nulos e nós liberados não devem dar erro
	Models.apply_team_color(null, Color.RED)
	Models.set_visual_tier(null, 2)
	Models.set_construction_look(null, 0.5)
	Models.flash(null)
	n.free()
	Models.flash(null, Color.WHITE, 0.1)


# --------------------------------------------------------------------- utilidades

func _count_meshes(n: Node) -> int:
	var c: int = 1 if (n is MeshInstance3D and (n as MeshInstance3D).mesh != null) else 0
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


func _any_override(n: Node) -> bool:
	if n is MeshInstance3D and (n as MeshInstance3D).material_override != null:
		return true
	for ch in n.get_children():
		if _any_override(ch):
			return true
	return false


func _has_team_override(n: Node, color: Color) -> bool:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.get_surface_override_material(s)
				if m is BaseMaterial3D and String(m.resource_name).begins_with("Team"):
					var bm := m as BaseMaterial3D
					if String(m.resource_name).begins_with("TeamGlow"):
						if bm.emission_enabled and bm.emission.is_equal_approx(color):
							return true
					elif bm.albedo_color.is_equal_approx(color):
						return true
	for ch in n.get_children():
		if _has_team_override(ch, color):
			return true
	return false


func _first_color(n: Node, base: String) -> Color:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m: Material = mi.get_surface_override_material(s)
				if m == null:
					m = mi.mesh.surface_get_material(s)
				if m is BaseMaterial3D and String(m.resource_name).get_slice(".", 0) == base:
					return (m as BaseMaterial3D).albedo_color
	for ch in n.get_children():
		var c: Color = _first_color(ch, base)
		if c != Color(-1, -1, -1):
			return c
	return Color(-1, -1, -1)
