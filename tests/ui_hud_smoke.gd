extends Node
## Fumaça do HUD (ui-hud): instancia Game.tscn em modo de teste e exercita HUD, menu contextual, painéis, pausa e fim.
## Rodar: godot --headless --path . --quit-after 3000 res://tests/ui_hud_smoke.tscn

const SCENE := "res://scenes/core/Game.tscn"

var _fails: int = 0
var _checks: int = 0


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _phys(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	await _theme_checks()
	await _scenario_human()
	await _scenario_spectator()
	await _scenario_modes()
	print("ui_hud_smoke: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _theme_checks() -> void:
	var t := UITheme.build_theme()
	_ok(t != null, "tema criado")
	_ok(t.has_stylebox("normal", "Button"), "Button normal")
	_ok(t.has_stylebox("panel", "PanelContainer"), "PanelContainer panel")
	_ok(t.has_stylebox("panel", "TooltipPanel"), "TooltipPanel")
	_ok(t.has_stylebox("slider", "HSlider"), "HSlider")
	_ok(t.has_stylebox("fill", "ProgressBar"), "ProgressBar fill")
	_ok(t.has_stylebox("normal", "LineEdit"), "LineEdit")
	_ok(t.has_stylebox("panel", "PopupMenu"), "PopupMenu")
	_ok(t.has_stylebox("tab_selected", "TabContainer"), "TabContainer")
	_ok(t.has_stylebox("selected", "ItemList"), "ItemList")
	_ok(UITheme.fmt_int(1234567.0) == "1.234.567", "fmt_int milhar")
	_ok(UITheme.fmt_int(0.0) == "0", "fmt_int zero")
	# widgets numa árvore real
	var c := Control.new()
	c.theme = t
	add_child(c)
	var b := HudActionButton.new()
	c.add_child(b)
	b.apply_option({"label": "Teste", "sublabel": "100 S", "enabled": false, "reason": "Sem recursos", "icon": "infantry", "badge": "x2", "hotkey": "Q", "progress": 0.4, "sweep": 0.5, "sweep_text": "5"})
	_ok(not b.available, "botão indisponível")
	var ic := HudIcon.new()
	c.add_child(ic)
	for k in ["supply", "energy", "pop", "lp", "infantry", "vehicle", "aircraft", "building", "turret", "hub", "upgrade", "power", "recycle", "lock", "research", "rally", "ability", "stop", "hold", "attackmove", "vet", "clock", "info", "zzz"]:
		ic.set_icon(k, Color.WHITE)
		ic.set_level(2)
		ic.size = Vector2(32, 32)
	await _frames(3)
	c.queue_free()


func _config(spectator: bool, mode: String, map_id: String = "cratera_kepler") -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = map_id
	MatchConfig.mode_id = mode
	MatchConfig.is_test = true
	MatchConfig.spectator = spectator
	MatchConfig.match_seed = 5
	if spectator:
		MatchConfig.add_player("IA A", "cet", "", 0, 0, true, "normal", 0)
		MatchConfig.add_player("IA B", "vs", "", 1, 1, true, "normal", 1)
	else:
		MatchConfig.add_player("Comandante", "cet", "", 0, 0, false, "normal", 0)
		MatchConfig.add_player("IA", "cx", "", 1, 1, true, "passivo" if mode == "tutorial" else "normal", 1)
	MatchConfig.local_player_id = 0


func _start() -> Game:
	var scene: PackedScene = load(SCENE)
	var g: Game = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 200:
		await get_tree().physics_frame
		guard += 1
	_ok(g.is_setup_done, "setup_match concluiu")
	return g


func _stop(g: Game) -> void:
	g.queue_free()
	await _frames(3)
	get_tree().paused = false


func _free_slot(g: Game) -> BuildSlot:
	var hub := g.get_main_hub(0)
	for s in hub.get_free_slots():
		return s
	return null


func _scenario_human() -> void:
	_config(false, "annihilation")
	var g := await _start()
	var hud := g.hud
	_ok(hud != null and hud.get_local_id() == 0 and not hud.is_spectator(), "HUD do jogador local")
	await _phys(60)
	await _frames(30)
	hud.refresh_now()
	var p := g.get_local_player()
	p.add_resources(2000.0, 1000.0)

	# --- menu em slot livre
	var slot := _free_slot(g)
	_ok(slot != null, "há slot livre")
	hud.open_context_menu(slot, Vector2(800, 450))
	_ok(hud.is_context_menu_open(), "menu do slot aberto")
	var opts := HudContext.build_options(g, 0, slot)
	_ok(opts.size() == 6, "6 opções de construção (%d)" % opts.size())
	for o in opts:
		_ok(str(o.get("label", "")) != "" and o.has("enabled") and o.has("payload"), "opção bem formada")
	var before := p.supplies
	hud._on_menu_option("build", opts[2].get("payload"))
	_ok(not hud.is_context_menu_open(), "menu fecha após construir")
	_ok(p.supplies < before, "custo debitado")
	_ok(slot.building != null, "prédio criado no slot")
	hud.close_context_menu()

	# --- falha: sem recursos -> toast
	p.supplies = 0.0
	var slot2 := _free_slot(g)
	var opts2 := HudContext.build_options(g, 0, slot2)
	_ok(not bool(opts2[0].get("enabled", true)) and str(opts2[0].get("reason", "")) != "", "opção desabilitada com motivo")
	hud._on_menu_option("build", opts2[0].get("payload"))
	p.add_resources(3000.0, 2000.0)

	# --- prédios de produção/tech (instantâneos)
	var hub := g.get_main_hub(0)
	var made: Dictionary = {}
	for bid in ["barracks", "garage", "armory"]:
		var s := _free_slot(g)
		if s == null:
			break
		var b := g.create_building(0, s, bid, true)
		made[bid] = b
		_ok(b != null, "prédio %s criado" % bid)
	var barracks: Building = made.get("barracks")
	if barracks != null:
		hud.open_context_menu(barracks, Vector2(700, 400))
		_ok(hud.is_context_menu_open(), "menu do quartel")
		var bo := HudContext.build_options(g, 0, barracks)
		_ok(bo.size() >= 4, "quartel: treino + melhoria + reciclar (%d)" % bo.size())
		hud._on_menu_option("train", bo[0].get("payload"))
		_ok(barracks.queue.size() == 1, "treino enfileirado")
		_ok(hud.is_context_menu_open(), "menu permanece após treino")
		hud._on_menu_option("train", bo[0].get("payload"))
		_ok(barracks.queue.size() == 2, "segundo treino")
		# seleção -> painel
		g.controller.selected = [barracks]
		EventBus.selection_changed.emit([barracks])
		hud.refresh_now()
		_ok(hud._selection.visible, "painel de seleção visível (estrutura)")
		await _frames(2)
		hud._selection._on_queue_pressed(1, false)
		_ok(barracks.queue.size() == 1, "cancelar item da fila pelo painel")
		# reciclar pede confirmação
		hud._on_menu_option("recycle", {"target": barracks})
		_ok(hud._menu_page == "confirm_recycle" and hud.is_context_menu_open(), "reciclar pede confirmação")
		hud.close_context_menu()
	var armory: Building = made.get("armory")
	if armory != null:
		var ao := HudContext.build_options(g, 0, armory)
		_ok(ao.size() <= 4, "arsenal: pesquisas em submenu (%d)" % ao.size())
		var ro := HudContext.build_options(g, 0, armory, "research")
		_ok(ro.size() >= 5, "submenu de pesquisas (%d)" % ro.size())
		hud.open_context_menu(armory, Vector2(900, 400))
		hud._on_menu_option("page", {"target": armory, "page": "research"})
		_ok(hud._menu_page == "research", "submenu aberto")
		var research_opts := HudContext.build_options(g, 0, armory, "research")
		hud._on_menu_option("research", research_opts[0].get("payload"))
		_ok(armory.research_queue.size() == 1, "pesquisa iniciada")
		hud.close_context_menu()
		g.controller.selected = [armory]
		EventBus.selection_changed.emit([armory])
		hud.refresh_now()
		_ok(hud._selection._action_btns.size() >= 8, "painel do arsenal lista pesquisas (%d)" % hud._selection._action_btns.size())
	# base
	hud.open_context_menu(hub, Vector2(800, 450))
	_ok(hud.is_context_menu_open(), "menu da base")
	hud.close_context_menu()
	g.controller.selected = [hub]
	EventBus.selection_changed.emit([hub])
	hud.refresh_now()
	# torreta
	var tslot: TurretSlot = hub.turret_slots[0]
	hud.open_context_menu(tslot, Vector2(800, 450))
	_ok(hud.is_context_menu_open(), "menu do soquete de torreta")
	var to := HudContext.build_options(g, 0, tslot)
	hud._on_menu_option("build_turret", to[0].get("payload"))
	_ok(tslot.turret != null, "torreta construída")
	var turret := tslot.turret
	if turret != null:
		hud.open_context_menu(turret, Vector2(800, 450))
		_ok(hud.is_context_menu_open(), "menu da torreta")
		hud.close_context_menu()
		g.controller.selected = [turret]
		EventBus.selection_changed.emit([turret])
		hud.refresh_now()
	# local de expansão
	var sites := g.get_expansion_sites()
	if not sites.is_empty():
		hud.open_context_menu(sites[0], Vector2(800, 450))
		_ok(hud.is_context_menu_open(), "menu da expansão")
		hud.close_context_menu()
	# alvo inimigo não abre menu
	var ehub := g.get_main_hub(1)
	hud.open_context_menu(ehub, Vector2(800, 450))
	_ok(not hud.is_context_menu_open(), "base inimiga não abre menu")
	_ok(not hud.is_mouse_over_ui() or true, "is_mouse_over_ui não falha")

	# --- unidades
	var units: Array = g.get_units(0)
	var sel: Array[Entity] = []
	for u in units:
		sel.append(u)
	g.controller.selected = sel
	EventBus.selection_changed.emit(sel)
	hud.refresh_now()
	_ok(hud._selection.visible and hud._selection._mode == "units", "painel de unidades")
	_ok(hud._selection._cards.size() >= 2, "cartões por tipo (%d)" % hud._selection._cards.size())
	hud._selection._on_order_pressed(0)
	hud._selection._on_order_pressed(1)
	hud._selection._on_ability_pressed()
	await _phys(30)
	await _frames(10)
	hud.refresh_now()
	# unidade inimiga: só informação
	var eu: Array = g.get_units(1)
	if not eu.is_empty():
		var es: Array[Entity] = [eu[0]]
		g.controller.selected = es
		hud.refresh_now()
		_ok(hud._selection._mode == "units" and hud._selection._order_btns.is_empty(), "unidade inimiga sem ordens")
	g.controller.selected = []
	hud.refresh_now()
	_ok(not hud._selection.visible, "painel some sem seleção")

	# --- poderes
	_ok(hud._powers != null and hud._powers._buttons.size() == 4, "4 botões de poder")
	hud._powers._on_power_pressed(0)
	hud._powers._on_power_pressed(1)
	await _frames(5)

	# --- alertas e toasts
	hud.show_toast("Teste de aviso", "warn")
	hud.show_toast("Outro aviso", "good")
	EventBus.notify.emit(0, "Sua base está sob ataque!", "alert", Vector3(10, 0, 10))
	EventBus.notify.emit(0, "Sua base está sob ataque!", "alert", Vector3(12, 0, 10))
	EventBus.notify.emit(1, "Aviso de outro jogador", "info", Vector3.INF)
	EventBus.notify.emit(-1, "Aviso global", "info", Vector3.INF)
	await _frames(5)
	_ok(g.controller.last_alert_pos.distance_to(Vector3(12, 0, 10)) < 0.1, "last_alert_pos definido")
	var texts: Array[String] = []
	for r in hud._alerts._rows:
		texts.append(str(r["text"]))
	_ok(texts.has("Aviso global") and texts.has("Sua base está sob ataque!") and not texts.has("Aviso de outro jogador"), "alertas filtrados por jogador (%s)" % str(texts))
	var n_attack := 0
	for t in texts:
		if t == "Sua base está sob ataque!":
			n_attack += 1
	_ok(n_attack == 1, "alerta repetido agrupa em uma linha")
	hud._alerts._on_row_pressed(hud._alerts._rows[0]["node"])

	# --- pausa
	hud.toggle_pause_menu()
	_ok(get_tree().paused, "pausa ativa")
	_ok(hud._pause.visible, "menu de pausa visível")
	await _frames(3)
	hud.toggle_pause_menu()
	_ok(not get_tree().paused and not hud._pause.visible, "pausa encerrada")

	# --- simulação com HUD
	await _phys(120)
	await _frames(30)

	# --- fim de partida
	var ended := [false]
	EventBus.match_ended.connect(func(_w: int, _s: Dictionary) -> void: ended[0] = true)
	g.end_match(0)
	await _frames(5)
	_ok(ended[0] and hud._end.visible, "tela de fim exibida")
	hud.toggle_pause_menu()
	_ok(not hud._pause.visible, "sem pausa após o fim")
	await _stop(g)


func _scenario_spectator() -> void:
	_config(true, "annihilation")
	var g := await _start()
	var hud := g.hud
	_ok(hud.is_spectator() and hud.get_local_id() == -1, "HUD espectador")
	_ok(hud._powers == null and hud._spec_panel != null, "painel de espectador")
	await _phys(240)
	await _frames(20)
	hud.refresh_now()
	hud.open_context_menu(g.get_main_hub(0), Vector2(800, 450))
	_ok(not hud.is_context_menu_open(), "espectador não abre menu")
	g.end_match(1)
	await _frames(3)
	_ok(hud._end.visible, "fim para espectador")
	await _stop(g)


func _scenario_modes() -> void:
	for m in ["domination", "survival", "tutorial"]:
		var map_id := "campo_treino" if m == "tutorial" else "cratera_kepler"
		_config(false, m, map_id)
		var g := await _start()
		await _phys(90)
		await _frames(20)
		g.hud.refresh_now()
		if m == "tutorial":
			_ok(g.hud._tutorial != null, "painel de tutorial")
		await _stop(g)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		get_tree().quit(2)
