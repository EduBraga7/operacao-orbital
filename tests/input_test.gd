extends Node
## Testes do módulo input (RTSCamera + PlayerController) dentro de Game.tscn.
## Rodar: godot --headless --path . --quit-after 2400 res://tests/input_test.tscn

var _fails: int = 0
var _checks: int = 0
var g: Game = null
var pc: PlayerController = null
var cam: RTSCamera = null


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _eq(a: Variant, b: Variant, what: String) -> void:
	_checks += 1
	if a != b:
		_fails += 1
		printerr("FALHOU: %s (obtido=%s esperado=%s)" % [what, str(a), str(b)])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.is_test = true
	MatchConfig.match_seed = 3
	MatchConfig.add_player("Humano", "cet", "", 0, 0, false, "normal", 0)
	MatchConfig.add_player("IA", "cx", "", 1, 1, true, "passivo", 1)
	MatchConfig.local_player_id = 0
	var scene: PackedScene = load("res://scenes/core/Game.tscn")
	g = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 200:
		await get_tree().physics_frame
		guard += 1
	_ok(g.is_setup_done, "setup concluiu")
	pc = g.controller
	cam = g.camera_rig
	_ok(pc != null and cam != null, "controller e câmera existem")
	if pc == null or cam == null:
		get_tree().quit(1)
		return
	pc.allow_in_test = true
	await _frames(5)
	_test_camera()
	_test_selection()
	_test_orders()
	_test_groups()
	_test_modes()
	_test_death()
	_test_speed()
	await _test_camera_motion()
	print("input_test: %d verificações, %d falhas" % [_checks, _fails])
	g.queue_free()
	await get_tree().process_frame
	get_tree().quit(1 if _fails > 0 else 0)


# ------------------------------------------------------------------ helpers

func _screen_of(e: Entity) -> Vector2:
	return cam.camera.unproject_position(e.global_position + Vector3.UP * e.height * 0.5)


func _mb(pos: Vector2, btn: int, pressed: bool, shift: bool = false, ctrl: bool = false) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.position = pos
	ev.global_position = pos
	ev.button_index = btn
	ev.pressed = pressed
	ev.shift_pressed = shift
	ev.ctrl_pressed = ctrl
	return ev


func _key(kc: int, ctrl: bool = false, shift: bool = false) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = kc as Key
	ev.pressed = true
	ev.ctrl_pressed = ctrl
	ev.shift_pressed = shift
	return ev


func _click(pos: Vector2, shift: bool = false, ctrl: bool = false) -> void:
	pc.set_virtual_mouse(pos)
	pc.handle_event(_mb(pos, MOUSE_BUTTON_LEFT, true, shift, ctrl))
	pc.handle_event(_mb(pos, MOUSE_BUTTON_LEFT, false, shift, ctrl))


func _rclick(pos: Vector2, shift: bool = false, ctrl: bool = false) -> void:
	pc.set_virtual_mouse(pos)
	pc.handle_event(_mb(pos, MOUSE_BUTTON_RIGHT, true, shift, ctrl))


func _own_units() -> Array[Unit]:
	return g.get_units(0)


# -------------------------------------------------------------------- câmera

func _test_camera() -> void:
	var hub := g.get_main_hub(0)
	cam.focus_on(hub.global_position, true)
	var f := cam.get_focus()
	_ok(C.dist2d(f, hub.global_position) < 0.5, "focus_on instantâneo")
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var gp := cam.screen_to_ground(vs * 0.5)
	_ok(gp != Vector3.INF and C.dist2d(gp, f) < 1.5, "centro da tela = foco (%s vs %s)" % [str(gp), str(f)])
	var poly := cam.get_ground_view_polygon()
	_eq(poly.size(), 4, "polígono tem 4 cantos")
	_ok(Geometry2D.is_point_in_polygon(Vector2(f.x, f.z), poly), "foco dentro do polígono")
	cam.set_zoom(0.0)
	var near_h := cam.camera.global_position.y
	cam.set_zoom(1.0)
	var far_h := cam.camera.global_position.y
	_ok(absf(near_h - 18.0) < 0.5 and absf(far_h - 80.0) < 0.5, "alturas 18..80 (%.1f, %.1f)" % [near_h, far_h])
	cam.set_zoom(0.45)
	cam.set_bounds(Rect2(-50, -50, 100, 100))
	cam.focus_on(Vector3(500, 0, -500), true)
	var f2 := cam.get_focus()
	_ok(f2.x <= 50.0 and f2.z >= -50.0, "bounds limitam o foco")
	cam.set_bounds(g.map.bounds)
	cam.focus_on(hub.global_position, true)
	var sky := cam.screen_to_ground(Vector2(vs.x * 0.5, -100000.0))
	_ok(sky == Vector3.INF or is_finite(sky.x), "raio para o céu não quebra")
	cam.shake(0.5, 0.3)


func _test_camera_motion() -> void:
	var hub := g.get_main_hub(0)
	cam.focus_on(hub.global_position, true)
	var before := cam.get_focus()
	cam.focus_on(before + Vector3(20, 0, 0))
	await get_tree().create_timer(0.8).timeout
	_ok(C.dist2d(cam.get_focus(), before + Vector3(20, 0, 0)) < 1.0, "foco suave converge")
	var p0 := cam.get_focus()
	Input.action_press("cam_right")
	await get_tree().create_timer(0.6).timeout
	Input.action_release("cam_right")
	_ok(cam.get_focus().x > p0.x + 5.0, "WASD/setas movem a câmera (dx=%.1f)" % (cam.get_focus().x - p0.x))
	var y0 := cam.get_yaw()
	Input.action_press("cam_rotate_right")
	await get_tree().create_timer(0.4).timeout
	Input.action_release("cam_rotate_right")
	_ok(cam.get_yaw() > y0 + 0.2, "Q/E giram a câmera")
	cam.set_yaw(0.0)
	cam.zoom_step(1.0)
	await get_tree().create_timer(0.5).timeout
	_ok(cam.get_zoom() > 0.45, "zoom suave afasta")


# ------------------------------------------------------------------- seleção

func _test_selection() -> void:
	var hub := g.get_main_hub(0)
	cam.focus_on(hub.global_position + Vector3(0, 0, 0), true)
	var units := _own_units()
	_ok(units.size() >= 2, "humano tem unidades")
	if units.size() < 2:
		return
	var u0: Unit = units[0]
	pc.clear_selection()
	_click(_screen_of(u0))
	_eq(pc.selected.size(), 1, "clique seleciona 1 unidade")
	_ok(not pc.selected.is_empty() and pc.selected[0] == u0 and u0.selected, "unidade clicada selecionada")
	# clique no vazio limpa
	_click(Vector2(5, 5))
	_eq(pc.selected.size(), 0, "clique vazio limpa seleção")
	# caixa
	pc.box_select(Rect2(Vector2(0, 0), get_viewport().get_visible_rect().size), false)
	_eq(pc.get_selected_units().size(), units.size(), "caixa seleciona todas as unidades próprias")
	pc.clear_selection()
	# Ctrl+A
	pc.handle_event(_key(KEY_A, true))
	_eq(pc.get_selected_units().size(), units.size(), "Ctrl+A seleciona exército")
	# shift toggle
	pc.clear_selection()
	_click(_screen_of(u0))
	var u1: Unit = units[1]
	pc.set_fake_time(499.0)
	_click(_screen_of(u1), true)
	_eq(pc.selected.size(), 2, "shift adiciona")
	pc.set_fake_time(500.0)
	_click(_screen_of(u1), true)
	_eq(pc.selected.size(), 1, "shift remove (toggle)")
	# arrasto simulado por eventos
	pc.clear_selection()
	var a := Vector2(2, 2)
	var b := get_viewport().get_visible_rect().size - Vector2(2, 2)
	pc.set_virtual_mouse(a)
	pc.handle_event(_mb(a, MOUSE_BUTTON_LEFT, true))
	var mm := InputEventMouseMotion.new()
	mm.position = b
	pc.handle_event(mm)
	_ok(pc.drag_active and pc.drag_rect.size.x > 100.0, "arrasto ativa caixa")
	pc.handle_event(_mb(b, MOUSE_BUTTON_LEFT, false))
	_ok(not pc.drag_active, "caixa encerra")
	_eq(pc.get_selected_units().size(), units.size(), "arrasto seleciona")
	# base própria: seleciona e é estrutura
	pc.clear_selection()
	var hs := _screen_of(hub)
	_click(hs)
	_ok(pc.get_selected_structure() == hub, "clique na base seleciona estrutura")
	_ok(pc.get_selected_units().is_empty(), "sem unidades quando base selecionada")
	# inimigo: seleciona para informação
	var eh := g.get_main_hub(1)
	cam.focus_on(eh.global_position, true)
	pc.clear_selection()
	_ok(pc.pick_entity(_screen_of(eh)) == null or not eh.seen_by_local, "estrutura inimiga não vista (névoa) não é clicável")
	eh.seen_by_local = true
	_click(_screen_of(eh))
	_ok(pc.selected.size() == 1 and pc.selected[0] == eh, "estrutura inimiga selecionável (info)")
	cam.focus_on(hub.global_position, true)
	pc.clear_selection()


# -------------------------------------------------------------------- ordens

func _test_orders() -> void:
	var hub := g.get_main_hub(0)
	cam.focus_on(hub.global_position, true)
	var units := _own_units()
	pc.handle_event(_key(KEY_A, true))
	var vs: Vector2 = get_viewport().get_visible_rect().size
	var target_screen := vs * 0.5 + Vector2(80, -40)
	var target_ground := cam.screen_to_ground(target_screen)
	_ok(target_ground != Vector3.INF, "alvo no chão")
	_rclick(target_screen)
	var moving := 0
	var goals: Array[Vector3] = []
	for u in units:
		if u.order == Unit.Order.MOVE:
			moving += 1
			goals.append(u._goal)
	_eq(moving, units.size(), "clique dir move todas")
	for i in goals.size():
		for j in range(i + 1, goals.size()):
			_ok(C.dist2d(goals[i], goals[j]) >= 1.5, "formação: destinos separados")
	# parar / manter
	pc.handle_event(_key(KEY_X))
	for u in units:
		_eq(u.order, Unit.Order.IDLE, "X para")
	pc.handle_event(_key(KEY_H))
	for u in units:
		_eq(u.order, Unit.Order.HOLD, "H mantém posição")
	# ataque em marcha (F + clique)
	pc.handle_event(_key(KEY_F))
	_eq(pc.mode, PlayerController.Mode.ATTACK_MOVE, "F entra em ataque em marcha")
	_ok(pc.get_mode_hint() != "", "dica de ataque em marcha")
	pc.set_virtual_mouse(target_screen)
	pc.handle_event(_mb(target_screen, MOUSE_BUTTON_LEFT, true))
	_eq(pc.mode, PlayerController.Mode.NORMAL, "volta ao normal após confirmar")
	var am := 0
	for u in units:
		if u.order == Unit.Order.MOVE or u.order == Unit.Order.ATTACK_MOVE if "ATTACK_MOVE" in Unit.Order else u.order == Unit.Order.MOVE:
			am += 1
	_ok(am > 0, "ataque em marcha emitiu ordens")
	# Ctrl + dir = ataque em marcha também
	pc.handle_event(_key(KEY_X))
	_rclick(target_screen, false, true)
	var any_move := false
	for u in units:
		any_move = any_move or u.order != Unit.Order.IDLE
	_ok(any_move, "Ctrl+clique dir emite ordem")
	# atacar inimigo (estrutura)
	var eh := g.get_main_hub(1)
	cam.focus_on(eh.global_position, true)
	pc.handle_event(_key(KEY_X))
	_rclick(_screen_of(eh))
	var atk := 0
	for u in units:
		if u.order == Unit.Order.ATTACK or u.order == Unit.Order.MOVE:
			atk += 1
	_ok(atk > 0, "clique dir em inimigo ataca/aproxima")
	# sem ordens se não pode ordenar
	pc.handle_event(_key(KEY_X))
	pc.allow_in_test = false
	_rclick(vs * 0.5)
	var idle_all := true
	for u in units:
		idle_all = idle_all and u.order == Unit.Order.IDLE
	_ok(idle_all, "modo teste/espectador não emite ordens")
	pc.allow_in_test = true
	# ponto de reunião
	cam.focus_on(hub.global_position, true)
	pc.clear_selection()
	pc.select_entities([hub])
	_ok(pc.get_selected_structure() == hub, "base selecionada")
	var rp := cam.screen_to_ground(vs * 0.5 + Vector2(0, 120))
	_rclick(vs * 0.5 + Vector2(0, 120))
	_ok(C.dist2d(hub.rally_point, rp) < 6.0, "clique dir com base define reunião (%s vs %s)" % [str(hub.rally_point), str(rp)])
	pc.clear_selection()


# ------------------------------------------------------------------- grupos

func _test_groups() -> void:
	var hub := g.get_main_hub(0)
	cam.focus_on(hub.global_position, true)
	var units := _own_units()
	pc.handle_event(_key(KEY_A, true))
	pc.handle_event(_key(KEY_1, true))
	_eq((pc.control_groups.get(1, []) as Array).size(), units.size(), "Ctrl+1 salva grupo")
	pc.clear_selection()
	pc.set_fake_time(100.0)
	pc.handle_event(_key(KEY_1))
	_eq(pc.get_selected_units().size(), units.size(), "1 seleciona grupo")
	# toque duplo centraliza
	cam.focus_on(Vector3(60, 0, 60), true)
	pc.set_fake_time(100.2)
	pc.handle_event(_key(KEY_1))
	var cen := Vector3.ZERO
	for u in units:
		cen += u.global_position
	cen /= float(units.size())
	# o foco anima; checa o alvo via instant após ajuste
	var tgt := cam._target_focus
	_ok(C.dist2d(tgt, cen) < 3.0, "toque duplo centraliza câmera")
	# espaço: último alerta
	pc.last_alert_pos = Vector3(-30, 0, 20)
	pc.handle_event(_key(KEY_SPACE))
	_ok(C.dist2d(cam._target_focus, Vector3(-30, 0, 20)) < 1.0, "Espaço vai ao alerta")
	pc.handle_event(_key(KEY_HOME))
	_ok(C.dist2d(cam._target_focus, hub.global_position) < 1.0, "Home vai à base")
	cam.focus_on(hub.global_position, true)
	# Tab
	pc.clear_selection()
	pc.handle_event(_key(KEY_A, true))
	var ids := pc.get_subgroup_ids()
	if ids.size() > 1:
		var before := pc.active_unit_id
		pc.handle_event(_key(KEY_TAB))
		_ok(pc.active_unit_id != before, "Tab alterna subgrupo")
	pc.clear_selection()


# --------------------------------------------------------------------- modos

func _test_modes() -> void:
	var hub := g.get_main_hub(0)
	cam.focus_on(hub.global_position, true)
	var vs: Vector2 = get_viewport().get_visible_rect().size
	# máquina de estados de poder (independe da implementação dos poderes)
	pc.mode = PlayerController.Mode.POWER_TARGET
	pc.pending_power = "poder_x"
	_ok(pc.get_mode_hint().contains("Botão direito cancela"), "dica de poder em pt-BR")
	pc.set_virtual_mouse(vs * 0.5)
	var pv := pc.get_targeting_preview()
	_ok(bool(pv.get("active", false)) and pv.has("radius") and pv.has("color"), "prévia de poder ativa")
	pc.handle_event(_key(KEY_ESCAPE))
	_eq(pc.mode, PlayerController.Mode.NORMAL, "Esc cancela mira")
	pc.mode = PlayerController.Mode.POWER_TARGET
	pc.pending_power = "poder_x"
	_rclick(vs * 0.5)
	_eq(pc.mode, PlayerController.Mode.NORMAL, "clique dir cancela mira")
	pc.mode = PlayerController.Mode.POWER_TARGET
	pc.pending_power = "poder_x"
	pc.handle_event(_mb(vs * 0.5, MOUSE_BUTTON_LEFT, true))
	_eq(pc.mode, PlayerController.Mode.NORMAL, "clique esq confirma e sai da mira (falha vira toast)")
	_ok(not bool(pc.get_targeting_preview().get("active", true)), "sem prévia fora de mira")
	# poderes reais (se implementados)
	if g.powers != null:
		var ids: Array[String] = g.powers.get_player_powers(0)
		if not ids.is_empty():
			var st: Dictionary = g.powers.get_power_state(0, ids[0])
			_ok(not st.is_empty(), "estado do poder existe")
			pc.press_power_key(0)
			_ok(true, "F1 não quebra")
			pc.cancel_targeting()
	# habilidade
	pc.clear_selection()
	pc.handle_event(_key(KEY_A, true))
	var withab: Unit = null
	for u in pc.get_selected_units():
		if u.has_ability() and u.ability_target_type() == "point":
			withab = u
			break
	if withab != null:
		pc.active_unit_id = withab.unit_id
		pc.handle_event(_key(KEY_R))
		_eq(pc.mode, PlayerController.Mode.ABILITY_TARGET, "R entra em mira de habilidade (ponto)")
		_ok(pc.get_mode_hint().contains(str(withab.ability.get("name", ""))), "dica de habilidade")
		var pv2 := pc.get_targeting_preview()
		_ok(bool(pv2.get("active", false)) and float(pv2["radius"]) > 0.0, "prévia de habilidade")
		_rclick(vs * 0.5)
		_eq(pc.mode, PlayerController.Mode.NORMAL, "dir cancela habilidade")
	pc.clear_selection()
	# R sem seleção não entra em modo
	pc.handle_event(_key(KEY_R))
	_eq(pc.mode, PlayerController.Mode.NORMAL, "R sem unidades ignora")


func _test_death() -> void:
	var units := _own_units()
	pc.clear_selection()
	pc.select_entities(units)
	var n := pc.selected.size()
	var victim: Unit = units[0]
	victim.die(null)
	_eq(pc.selected.size(), n - 1, "morte remove da seleção")
	_ok(not pc.selected.has(victim), "morto fora da seleção")
	pc.clear_selection()


func _test_speed() -> void:
	pc.change_speed(1)
	_ok(is_equal_approx(Engine.time_scale, 1.5), "+ aumenta velocidade (%s)" % str(Engine.time_scale))
	pc.change_speed(-1)
	pc.change_speed(-1)
	_ok(is_equal_approx(Engine.time_scale, 0.5), "- reduz velocidade")
	g.set_game_speed(1.0)
