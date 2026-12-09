extends Node3D
## Renderiza uma "vitrine" dos visuais (REQUER renderização — NÃO use --headless) e salva um PNG.
## godot --path . res://tests/models_preview.tscn -- --set=units_cet --out=docs/art/prev_units_cet.png [--glb=0] [--biome=desert]
## sets: units_<f> | buildings_<f> | misc | props | props_<biome> | one:<kind>:<arg>

const Roster = preload("res://tests/models_roster.gd")

var _items: Array[Node3D] = []
var _spacing: float = 8.0
var _cols: int = 6
var _out: String = "docs/art/preview.png"
var _pitch: float = 52.0
var _zoom: float = 1.0
var _from: int = 0
var _count: int = 99


func _ready() -> void:
	var args: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	_out = str(args.get("out", _out))
	_pitch = float(args.get("pitch", _pitch))
	_zoom = float(args.get("zoom", 1.0))
	_from = int(args.get("from", 0))
	_count = int(args.get("count", 99))
	Models.use_glb = str(args.get("glb", "1")) == "1"
	var set_name: String = str(args.get("set", "units_cet"))
	var biome: String = str(args.get("biome", "desert"))
	_build_set(set_name, biome)
	_layout()
	_setup_scene(biome)
	for i in 6:
		await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out.get_base_dir()))
	img.save_png(ProjectSettings.globalize_path("res://" + _out))
	print("preview salvo: ", _out)
	get_tree().quit(0)


func _color(i: int) -> Color:
	return C.player_color(i)


func _build_set(set_name: String, biome: String) -> void:
	if set_name.begins_with("units_"):
		var f: String = set_name.substr(6)
		var rows: Array = Roster.UNITS[f]
		_spacing = 8.5
		_cols = 5
		for i in range(_from, mini(rows.size(), _from + _count)):
			var d: Dictionary = Roster.unit_def(rows[i])
			var n: Node3D = Models.create_unit_visual(f, d, _color(i))
			if str(d["class"]) == "aircraft":
				n.position.y = 3.0
			_items.append(n)
	elif set_name.begins_with("buildings_"):
		var f2: String = set_name.substr(10)
		_spacing = 12.5
		_cols = 4
		var hub: Node3D = Models.create_hub_visual(f2, {}, _color(0), true)
		Models.set_visual_tier(hub, 3)
		_items.append(hub)
		for i in Roster.BUILDINGS.size():
			var b: Node3D = Models.create_building_visual(f2, Roster.BUILDINGS[i], {}, _color(i + 1))
			_items.append(b)
		_items.append(Models.create_turret_visual(f2, {}, _color(2)))
		_items.append(Models.create_slot_pad_visual(f2))
		var hub2: Node3D = Models.create_hub_visual(f2, {}, _color(1), false)
		_items.append(hub2)
		var cons: Node3D = Models.create_building_visual(f2, "barracks", {}, _color(3))
		Models.set_construction_look(cons, 0.5)
		_items.append(cons)
	elif set_name == "misc":
		_spacing = 12.0
		_cols = 4
		for t in ["supply", "energy", "control"]:
			_items.append(Models.create_capture_visual(t))
		var cv: Node3D = Models.create_capture_visual("energy")
		Models.apply_team_color(cv, _color(1))
		_items.append(cv)
		_items.append(Models.create_crate_visual())
		_items.append(Models.create_expansion_pad_visual())
	elif set_name.begins_with("props"):
		if set_name.begins_with("props_"):
			biome = set_name.substr(6)
		_spacing = 12.0
		_cols = 6
		var kinds: Array[String] = ["rock_small", "rock_small", "rock_large", "rock_large", "cliff", "crystal", "crystal", "wreck", "wreck", "plant", "plant", "spire", "debris"]
		for i in kinds.size():
			_items.append(Models.create_prop(kinds[i], i + 3, biome))


func _layout() -> void:
	_cols = mini(_cols, _items.size())
	for i in _items.size():
		var cx: float = float(i % _cols) - float(_cols - 1) * 0.5
		var rz: float = float(i / _cols)
		_items[i].position.x = cx * _spacing
		_items[i].position.z = rz * _spacing * 0.9
		add_child(_items[i])


func _setup_scene(biome: String) -> void:
	var rows: int = int(ceil(float(_items.size()) / float(_cols)))
	var cols: int = mini(_cols, _items.size())
	var cen := Vector3(0, 0, float(rows - 1) * _spacing * 0.45)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.23, 0.28)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.60, 0.68)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.light_energy = 1.35
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	var gcols := {"desert": Color(0.55, 0.40, 0.28), "ice": Color(0.80, 0.88, 0.95), "volcanic": Color(0.14, 0.13, 0.14), "jungle": Color(0.16, 0.30, 0.24), "lunar": Color(0.52, 0.52, 0.54)}
	gm.albedo_color = gcols.get(biome, Color(0.42, 0.40, 0.36))
	gm.roughness = 0.95
	ground.mesh.surface_set_material(0, gm)
	ground.position.y = -0.02
	add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 38.0
	var width: float = float(cols) * _spacing
	var depth: float = float(rows) * _spacing * 0.9
	var span: float = maxf(width * 0.36, depth * 0.75 + 3.0) * _zoom
	var dist: float = span / tan(deg_to_rad(cam.fov * 0.5))
	var pr: float = deg_to_rad(_pitch)
	add_child(cam)
	cam.position = cen + Vector3(0, sin(pr), cos(pr)) * dist
	cam.look_at(cen + Vector3(0, 1.0, 0), Vector3.UP)
	cam.current = true
