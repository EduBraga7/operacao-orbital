extends Node
## Captura visual da base (REQUER renderização — NÃO use --headless).
## godot --path . res://tests/buildings_shots.tscn -- --faction=cet --out=C:/caminho/base.png [--level=2] [--pitch=55]
## Cria uma base com prédios instantâneos, torretas, um prédio quase destruído (fumaça/fogo) e um slot bloqueado.

var game: Game = null
var started: bool = false


func _ready() -> void:
	var args: Dictionary = {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1]
	var fid := str(args.get("faction", "cet"))
	var out := str(args.get("out", "user://buildings.png"))
	var pitch := float(args.get("pitch", 55.0))
	var zoom := float(args.get("zoom", 1.0))
	MatchConfig.reset_default()
	MatchConfig.map_id = "cratera_kepler"
	if GameDB.get_map("cratera_kepler").is_empty():
		GameDB._maps["buildings_test"] = {
			"id": "buildings_test", "name": "Teste", "desc": "", "biome": "desert", "size": Vector2(240, 240),
			"max_players": 2, "recommended": "1v1",
			"start_sites": [{"pos": Vector2(-85, 70)}, {"pos": Vector2(85, -70)}],
			"expansion_sites": [{"pos": Vector2(-40, 20)}],
			"resource_nodes": [], "control_points": [], "crate_spawns": [], "wave_spawns": [], "obstacles": [],
			"decor_density": 0.0, "seed": 1,
		}
		MatchConfig.map_id = "buildings_test"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.is_test = true
	MatchConfig.spectator = false
	MatchConfig.fog_enabled = false
	var enemy := "cx" if fid != "cx" else "vs"
	MatchConfig.add_player("Jogador", fid, "", 0, 0, false, "normal", 0)
	MatchConfig.add_player("Alvo", enemy, "", 1, 1, true, "passivo", 1)
	MatchConfig.local_player_id = 0
	game = Game.new()
	game.match_started.connect(func() -> void: started = true)
	add_child(game)
	for i in 30:
		await get_tree().process_frame
	if not started:
		printerr("partida não iniciou")
		get_tree().quit(3)
		return
	game.set_physics_process(false)
	var p: PlayerState = game.get_player(0)
	var hub: BaseHub = game.get_main_hub(0)
	var lvl := int(args.get("level", "1"))
	if lvl >= 2:
		hub.level = lvl
		hub._refresh_slot_visuals()
	var ids: Array = ["supply", "power", "barracks", "garage", "hangar", "armory"]
	var n := hub.get_unlocked_slot_count()
	var made: Array[Building] = []
	for i in n - 1:
		var b: Building = game.create_building(0, hub.slots[i], str(ids[i % ids.size()]), true)
		if b != null:
			made.append(b)
	for ts in hub.turret_slots:
		game.create_turret(0, ts, "turret", true)
	# um prédio em construção (último slot desbloqueado) e um quase destruído
	var cons: Building = game.create_building(0, hub.slots[n - 1], "garage", false)
	if cons != null:
		cons.build_progress = 0.5
		cons.hp = cons.max_hp * 0.55
		Models.set_construction_look(cons.model, 0.5)
	if made.size() > 1:
		made[1].hp = made[1].max_hp * 0.2
	for i in 4:
		game._physics_process(0.5)
	var cam := Camera3D.new()
	add_child(cam)
	var c := hub.global_position
	var f := hub.get_forward()
	var dist := 62.0 * zoom
	var pr := deg_to_rad(pitch)
	cam.global_position = c - f * (dist * cos(pr)) + Vector3(0, dist * sin(pr), 0) + f * 6.0
	cam.fov = 55.0
	cam.look_at(c + f * 4.0, Vector3.UP)
	cam.make_current()
	for i in 90:
		game._physics_process(0.016)
		await get_tree().process_frame
	var img: Image = get_viewport().get_texture().get_image()
	var path := out
	if out.begins_with("user://") or out.begins_with("res://"):
		path = ProjectSettings.globalize_path(out)
	img.save_png(path)
	print("captura salva: ", path)
	get_tree().quit(0)
