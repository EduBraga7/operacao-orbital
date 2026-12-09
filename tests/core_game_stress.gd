extends Node
## Estresse do Game: ~200 unidades em combate; mede tempo de física por frame e checa consistência do registro.
## Rodar: godot --headless --path . --fixed-fps 30 --quit-after 6000 res://tests/core_game_stress.tscn

var _fails: int = 0


func _ready() -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	MatchConfig.add_player("A", "cet", "", 0, 0, true, "normal", 0)
	MatchConfig.add_player("B", "cx", "", 1, 1, true, "normal", 1)
	var g: Game = (load("res://scenes/core/Game.tscn") as PackedScene).instantiate()
	add_child(g)
	while not g.is_setup_done:
		await get_tree().physics_frame
	for u in g.get_units(-2):
		u.die(null)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var ids_a := ["cet_riflemen", "cet_falcon", "cet_wasp", "cet_titan"]
	var ids_b := ["cx_stingers", "cx_specter", "cx_manta", "cx_colossus"]
	for i in 100:
		var y := rng.randf_range(-40.0, 40.0)
		g.spawn_unit(0, ids_a[i % 4], Vector3(rng.randf_range(-30, -8), 0, y), PI * 0.5, false)
		g.spawn_unit(1, ids_b[i % 4], Vector3(rng.randf_range(8, 30), 0, y), -PI * 0.5, false)
	await get_tree().physics_frame
	var t0 := Time.get_ticks_usec()
	var frames := 600
	var peak := 0.0
	for i in frames:
		await get_tree().physics_frame
		var pm := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		peak = maxf(peak, pm)
		if pm > 25.0:
			print("  pico frame %d: %.1f ms (entidades %d)" % [i, pm, g.entities.size()])
	var avg_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	print("core_game_stress: entidades=%d unidades A=%d B=%d, %.2f ms/frame (pico física %.2f ms)" % [
		g.entities.size(), g.get_units(0).size(), g.get_units(1).size(), avg_ms, peak])
	# consistência do registro
	var units := 0
	for e in g.entities:
		if not is_instance_valid(e) or not e.alive:
			_fails += 1
			printerr("FALHOU: entidade inválida/morta no registro")
		if e is Unit:
			units += 1
	if units != g.get_units(-2).size():
		_fails += 1
		printerr("FALHOU: índice de unidades inconsistente %d != %d" % [units, g.get_units(-2).size()])
	print("core_game_stress: %d falhas" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
