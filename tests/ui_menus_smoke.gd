extends Node
## Teste de fumaça dos menus (headless). Roda: godot --headless --path . --quit-after 900 res://tests/ui_menus_smoke.tscn

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FALHA: ", msg)


func _ready() -> void:
	await _run()
	print("ui_menus_smoke: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _run() -> void:
	var main: Control = (load("res://scenes/core/Main.tscn") as PackedScene).instantiate()
	main.set("change_scene_enabled", false)
	add_child(main)
	await get_tree().process_frame
	_check(str(main.get("current_screen")) == "main", "começa no menu principal")

	# --- telas
	for scr in ["skirmish", "survival", "codex", "settings", "credits", "main"]:
		main.call("show_screen", scr, true)
		await get_tree().process_frame
		await get_tree().process_frame
		_check(str(main.get("current_screen")) == scr, "tela %s aberta" % scr)
		if scr != "main":
			_check(is_instance_valid(main.get("screen_node")), "nó da tela %s" % scr)

	# --- escaramuça: todos os mapas e modos
	main.call("show_screen", "skirmish", true)
	await get_tree().process_frame
	var sk: MenuSkirmish = main.get("screen_node")
	_check(sk != null, "MenuSkirmish criado")
	for mid in MenuMatch.selectable_maps():
		sk.select_map(mid)
		await get_tree().process_frame
		var md: Dictionary = GameDB.get_map(mid)
		var cfg := sk.build_cfg()
		_check(MenuMatch.validate(cfg).is_empty(), "cfg padrão válida em %s: %s" % [mid, MenuMatch.validate(cfg)])
		var maxp: int = int(md.get("max_players", 2))
		sk.set_player_count(maxp)
		cfg = sk.build_cfg()
		_check(cfg["players"].size() == maxp, "%d jogadores em %s" % [maxp, mid])
		_check(MenuMatch.validate(cfg).is_empty(), "cfg cheia válida em %s: %s" % [mid, MenuMatch.validate(cfg)])
		for m in MenuMatch.skirmish_modes():
			sk.set_mode(str((m as Dictionary).get("id", "")))
			cfg = sk.build_cfg()
			var errs: Array[String] = main.call("build_match_config", "skirmish", cfg)
			_check(errs.is_empty(), "apply %s/%s: %s" % [mid, cfg["mode_id"], str(errs)])
			_check(MatchConfig.map_id == mid and MatchConfig.mode_id == cfg["mode_id"], "MatchConfig map/modo")
			_check(MatchConfig.players.size() == maxp, "MatchConfig jogadores")
			_check(MatchConfig.match_seed > 0, "seed")
			for p in MatchConfig.players:
				_check(GameDB.get_faction(p["faction"]).size() > 0, "facção do jogador existe")
				_check(not GameDB.get_commander(p["faction"], p["commander"]).is_empty(), "comandante existe")
			_check(not MatchConfig.players[MatchConfig.local_player_id]["is_ai"], "jogador local é humano")

	# validação: só uma equipe
	sk.select_map("cratera_kepler")
	sk.get_row(0).set_team(0)
	sk.get_row(1).set_team(0)
	_check(not MenuMatch.validate(sk.build_cfg()).is_empty(), "uma equipe só é inválido")
	sk.get_row(1).set_team(1)
	# jogadores demais
	var big := sk.build_cfg()
	big["players"] = (big["players"] as Array) + (big["players"] as Array) + (big["players"] as Array)
	_check(not MenuMatch.validate(big).is_empty(), "jogadores demais é inválido")
	# espectador
	var spec := sk.build_cfg()
	for p in spec["players"]:
		p["is_ai"] = true
	spec["spectator"] = true
	_check(MenuMatch.validate(spec).is_empty(), "espectador válido")
	var errs2 := MenuMatch.apply(spec)
	_check(errs2.is_empty() and MatchConfig.spectator, "espectador aplicado")
	spec["spectator"] = false
	_check(not MenuMatch.validate(spec).is_empty(), "sem humano e sem espectador é inválido")
	# facção aleatória
	var rnd := sk.build_cfg()
	rnd["players"][0]["faction"] = "random"
	rnd["players"][0]["commander"] = "random"
	_check(MenuMatch.apply(rnd).is_empty(), "facção aleatória aplicada")
	_check(not GameDB.get_commander(MatchConfig.players[0]["faction"], MatchConfig.players[0]["commander"]).is_empty(), "comandante aleatório válido")

	# --- resistência
	main.call("show_screen", "survival", true)
	await get_tree().process_frame
	var sv: MenuSkirmish = main.get("screen_node")
	sv.select_map("vale_thule")
	sv.set_player_count(3)
	var scfg := sv.build_cfg()
	_check(scfg["players"].size() == 3 and scfg["mode_id"] == "survival", "cfg de resistência")
	var serrs: Array[String] = main.call("build_match_config", "survival", scfg)
	_check(serrs.is_empty(), "resistência aplicada: %s" % [serrs])
	_check(MatchConfig.mode_id == "survival" and MatchConfig.survival_waves in [8, 12, 16], "ondas")
	var teams := {}
	for p in MatchConfig.players:
		teams[p["team"]] = true
	_check(teams.size() == 1, "aliados na mesma equipe")
	_check(not MatchConfig.players[0]["is_ai"] and MatchConfig.players[1]["is_ai"], "humano + IAs aliadas")
	scfg["horde"] = "vs"
	scfg["waves"] = 16
	MenuMatch.apply(scfg)
	_check(MatchConfig.survival_horde_faction == "vs" and MatchConfig.survival_waves == 16, "horda/ondas aplicadas")

	# --- tutorial
	var terrs: Array[String] = main.call("build_match_config", "tutorial")
	_check(terrs.is_empty(), "tutorial: %s" % [terrs])
	_check(MatchConfig.map_id == "campo_treino" and MatchConfig.mode_id == "tutorial", "tutorial map/modo")
	_check(MatchConfig.players.size() == 2 and MatchConfig.players[1]["ai_difficulty"] == "passivo", "tutorial IA passiva")
	_check(MatchConfig.players[0]["faction"] == "cet" and not MatchConfig.players[0]["is_ai"], "tutorial CET humano")

	# --- codex
	main.call("show_screen", "codex", true)
	await get_tree().process_frame
	var cx: MenuCodex = main.get("screen_node")
	for tab in ["factions", "units", "buildings", "commanders", "howto"]:
		for fid in GameDB.get_faction_ids():
			cx._fid = fid
			cx.show_tab(tab)
			await get_tree().process_frame
			if tab == "howto":
				continue
			_check(cx._list.item_count > 0, "codex %s/%s tem itens" % [tab, fid])
			for i in cx._list.item_count:
				cx._list.select(i)
				cx._on_list_selected(i)
				_check(cx._detail.text.length() > 40, "codex %s/%s item %d com texto" % [tab, fid, i])
			if tab == "factions":
				break

	# --- configurações
	var sp := SettingsPanel.new()
	add_child(sp)
	await get_tree().process_frame
	var got := [false]
	sp.closed.connect(func() -> void: got[0] = true)
	sp.request_back()
	_check(got[0], "SettingsPanel emite closed")
	sp.queue_free()

	main.queue_free()
	await get_tree().process_frame
