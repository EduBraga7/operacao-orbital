extends Node
## Capturas de tela do HUD (REQUER renderização — NÃO use --headless).
## godot --path . --resolution 1600x900 res://tests/ui_hud_shots.tscn -- --out=C:/pasta/prefixo [--mode=tutorial]
## Salva: <out>_1_estrutura.png, _2_unidades.png, _3_radial.png, _4_pausa.png, _5_fim.png

const SCENE := "res://scenes/core/Game.tscn"
var out_prefix := "ui_hud"
var mode := "annihilation"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_prefix = a.substr(6)
		elif a.begins_with("--mode="):
			mode = a.substr(7)
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "campo_treino" if mode == "tutorial" else "cratera_kepler"
	MatchConfig.mode_id = mode
	MatchConfig.is_test = true
	MatchConfig.spectator = false
	MatchConfig.match_seed = 5
	MatchConfig.fog_enabled = false
	MatchConfig.add_player("Comandante", "cet", "", 0, 0, false, "normal", 0)
	MatchConfig.add_player("IA", "cx", "", 1, 1, true, "passivo" if mode == "tutorial" else "normal", 1)
	MatchConfig.local_player_id = 0
	var g: Game = (load(SCENE) as PackedScene).instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 300:
		await get_tree().process_frame
		guard += 1
	for i in 90:
		await get_tree().physics_frame
	var hud := g.hud
	var p := g.get_local_player()
	p.add_resources(1500.0, 700.0)
	p.add_leader_points(2)
	var hub := g.get_main_hub(0)
	var made: Dictionary = {}
	for bid in ["barracks", "armory", "garage", "supply"]:
		var free := hub.get_free_slots()
		if free.is_empty():
			break
		made[bid] = g.create_building(0, free[0], bid, true)
	var b: Building = made.get("barracks")
	if b != null:
		Commands.train(g, 0, b, "cet_riflemen")
		Commands.train(g, 0, b, "cet_engineers")
		Commands.train(g, 0, b, "cet_riflemen")
	var arm: Building = made.get("armory")
	if arm != null:
		Commands.research(g, 0, arm, "cet_up_inf_armor")
	Commands.unlock_power(g, 0, "cet_recon")
	Commands.unlock_power(g, 0, "cet_droppods")
	Commands.use_power(g, 0, "cet_recon", hub.global_position + Vector3(20, 0, 0))
	if g.camera_rig != null:
		g.camera_rig.focus_on(hub.global_position, true)
	g.notify(0, "Sua base está sob ataque!", "alert", hub.global_position)
	g.notify(0, "Quartel concluído", "good", hub.global_position)
	hud.show_toast("Suprimentos insuficientes", "warn")
	for i in 40:
		await get_tree().physics_frame
	# 1) estrutura selecionada
	g.controller.selected = [b]
	EventBus.selection_changed.emit([b])
	hud.refresh_now()
	await _shot("_1_estrutura")
	# 2) unidades
	var sel: Array[Entity] = []
	for u in g.get_units(0):
		sel.append(u)
	g.controller.selected = sel
	EventBus.selection_changed.emit(sel)
	hud.refresh_now()
	await _shot("_2_unidades")
	# 3) radial
	g.controller.selected = [arm]
	EventBus.selection_changed.emit([arm])
	hud.open_context_menu(b, Vector2(800, 380))
	await get_tree().create_timer(0.5).timeout
	await _shot("_3_radial")
	hud.close_context_menu()
	hud.open_context_menu(arm, Vector2(800, 380))
	await get_tree().create_timer(0.5).timeout
	await _shot("_3b_arsenal")
	hud._on_menu_option("page", {"target": arm, "page": "research"})
	await get_tree().create_timer(0.5).timeout
	await _shot("_3d_pesquisas")
	g.controller.selected = [arm]
	EventBus.selection_changed.emit([arm])
	hud.close_context_menu()
	hud.refresh_now()
	await _shot("_3e_arsenal_painel")
	g.controller.selected = [hub]
	EventBus.selection_changed.emit([hub])
	hud.refresh_now()
	await _shot("_3f_base_painel")
	hud.close_context_menu()
	var slot := hub.get_free_slots()
	if not slot.is_empty():
		hud.open_context_menu(slot[0], Vector2(800, 380))
		await get_tree().create_timer(0.5).timeout
		await _shot("_3c_slot")
		hud.close_context_menu()
	# 4) pausa
	hud.toggle_pause_menu()
	await get_tree().create_timer(0.3).timeout
	await _shot("_4_pausa")
	hud.toggle_pause_menu()
	# 5) fim
	g.end_match(0)
	await get_tree().create_timer(1.2).timeout
	await _shot("_5_fim")
	get_tree().quit(0)


func _shot(suffix: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_prefix + suffix + ".png")
