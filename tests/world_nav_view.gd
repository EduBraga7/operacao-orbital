extends Node3D
## Captura de tela do terreno por bioma (REQUER renderização — NÃO use --headless).
## Uso: godot --path . res://tests/world_nav_view.tscn -- --biome=desert --out=docs/shots/wn_desert --fog=0 --cam=wide
## cam: wide | mid | close | edge. fog: 0 = sem névoa; 1 = névoa de teste (círculo visível + explorado).

var _args: Dictionary = {}
var _frames: int = 0
var _out: String = ""
var _fog_img: Image = null
var _fog_tex: ImageTexture = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var s: String = a.trim_prefix("--")
		var kv: PackedStringArray = s.split("=")
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var biome: String = str(_args.get("biome", "desert"))
	_out = str(_args.get("out", "docs/shots/wn_view"))
	var size := Vector2(240, 240)
	var game := Game.new()
	game.pathfinder = Pathfinder.new()
	game.pathfinder.setup(size)
	var def: Dictionary = {
		"id": "teste", "biome": biome, "size": size, "seed": int(_args.get("seed", "1234")), "decor_density": 1.0,
		"start_sites": [{"pos": Vector2(-85, 70)}, {"pos": Vector2(85, -70)}],
		"expansion_sites": [{"pos": Vector2(-60, -50)}],
		"resource_nodes": [{"pos": Vector2(-30, 30), "type": "supply"}, {"pos": Vector2(30, -30), "type": "energy"}],
		"control_points": [{"pos": Vector2(0, 0), "name": "Alfa"}],
		"crate_spawns": [Vector2(20, 20)],
		"obstacles": [
			{"type": "rock_large", "pos": Vector2(0, 20), "radius": 7.0},
			{"type": "rock_large", "pos": Vector2(15, -25), "radius": 5.0},
			{"type": "cliff", "pos": Vector2(-20, -10), "size": Vector2(34, 8), "rot": 0.5},
			{"type": "crystal", "pos": Vector2(40, 30), "radius": 4.0},
			{"type": "wreck", "pos": Vector2(-45, 5), "radius": 5.0},
			{"type": "spire", "pos": Vector2(50, -5), "radius": 4.0},
		],
	}
	if str(_args.get("map", "")) != "":
		def = GameDB.get_map(str(_args["map"]))
		biome = str(def.get("biome", biome))
		size = def.get("size", size)
		game.pathfinder.setup(size)
	var mb := MapBuilder.new()
	mb.name = "Map"
	add_child(mb)
	mb.build(game, def)
	var we := WorldEnvironment.new()
	add_child(we)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	mb.apply_environment(we, sun)
	# Entidades de vitrine (sem Game em execução): ponto, caixa, expansão
	var cp := CapturePoint.new()
	cp.setup_point(game, "supply", "Extrator de Suprimentos 1", Vector3(-30, 0, 30))
	add_child(cp)
	var cp2 := CapturePoint.new()
	cp2.setup_point(game, "energy", "Nó de Energia 1", Vector3(30, 0, -30))
	add_child(cp2)
	var cp3 := CapturePoint.new()
	cp3.setup_point(game, "control", "Alfa", Vector3(0, 0, 0))
	cp3.capture_progress = 0.6
	cp3.capturing_team = 0
	add_child(cp3)
	var cr := SupplyCrate.new()
	cr.setup_crate(game, Vector3(20, 0, 20), {"sup": 120, "ene": 30})
	add_child(cr)
	var ex := ExpansionSite.new()
	ex.setup_site(game, 0, Vector3(-60, 0, -50), 0.7)
	add_child(ex)
	# "Unidades" de teste: cápsulas com as cores dos jogadores
	var cols: Array[Color] = [C.PLAYER_COLORS[0], C.PLAYER_COLORS[1], C.PLAYER_COLORS[2], C.PLAYER_COLORS[3]]
	for i in 8:
		var mi := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.8
		cm.height = 2.4
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[i % 4]
		m.emission_enabled = true
		m.emission = cols[i % 4]
		m.emission_energy_multiplier = 0.6
		cm.material = m
		mi.mesh = cm
		mi.position = Vector3(-8 + (i % 4) * 4.0, 1.2, -4 + (i / 4) * 4.0)
		add_child(mi)
	# Câmera
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 500.0
	add_child(cam)
	var mode: String = str(_args.get("cam", "wide"))
	var target := Vector3.ZERO
	var dist: float = 90.0
	match mode:
		"mid":
			dist = 55.0
		"close":
			dist = 30.0
		"edge":
			target = Vector3(0, 0, 100)
			dist = 70.0
		"full":
			dist = 260.0
		"base":
			target = Vector3(-84, 0, 62)
			dist = 70.0
	var pitch: float = deg_to_rad(-58.0)
	cam.position = target + Vector3(0, -sin(pitch), cos(pitch)) * dist
	cam.look_at(target, Vector3.UP)
	# Névoa de teste
	if str(_args.get("fog", "0")) == "1":
		var w: int = 60
		_fog_img = Image.create(w, w, false, Image.FORMAT_L8)
		for y in w:
			for x in w:
				var wx: float = -120.0 + (x + 0.5) * 4.0
				var wz: float = -120.0 + (y + 0.5) * 4.0
				var d: float = Vector2(wx, wz).length()
				var v: float = 0.0
				if d < 28.0:
					v = 1.0
				elif d < 60.0:
					v = 0.5
				_fog_img.set_pixel(x, y, Color(v, v, v))
		_fog_tex = ImageTexture.create_from_image(_fog_img)
		var gm: ShaderMaterial = mb.get_ground_material()
		gm.set_shader_parameter("fog_texture", _fog_tex)
		gm.set_shader_parameter("fog_enabled", true)


func _process(_d: float) -> void:
	_frames += 1
	if _frames == 12:
		var img: Image = get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + _out.get_base_dir()))
		img.save_png(ProjectSettings.globalize_path("res://" + _out + ".png"))
		print("salvo: ", _out)
		get_tree().quit(0)
