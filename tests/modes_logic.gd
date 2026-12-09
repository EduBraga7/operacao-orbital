extends Node
## Testes de lógica do ModeController (aniquilação, dominação, resistência, tutorial, caixas).
## Rodar: godot --headless --path . --quit-after 6000 res://tests/modes_logic.tscn

const SCENE := "res://scenes/core/Game.tscn"

var _fails: int = 0
var _checks: int = 0
var _ended_team: int = -2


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


func _ready() -> void:
	await _t_annihilation()
	await _t_domination()
	await _t_survival()
	await _t_survival_defeat()
	await _t_compose()
	await _t_tutorial()
	print("modes_logic: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _config(fids: Array, teams: Array, mode: String, map: String = "cratera_kepler", humans: int = 0) -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = map
	MatchConfig.mode_id = mode
	MatchConfig.is_test = true
	MatchConfig.spectator = humans == 0
	MatchConfig.match_seed = 11
	for i in fids.size():
		MatchConfig.add_player("P%d" % i, str(fids[i]), "", int(teams[i]), i, i >= humans, "normal", i)
	MatchConfig.local_player_id = 0


func _start() -> Game:
	var scene: PackedScene = load(SCENE)
	var g: Game = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 200:
		await get_tree().physics_frame
		guard += 1
	_ended_team = -2
	g.match_over.connect(func(t: int) -> void: _ended_team = t)
	return g


func _stop(g: Game) -> void:
	g.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _t_annihilation() -> void:
	_config(["cet", "cx"], [0, 1], "annihilation")
	var g := await _start()
	var info := g.mode.get_hud_info()
	_eq(info.get("mode"), "annihilation", "hud mode")
	_ok(str(info.get("objective", "")) != "", "hud objective")
	await _frames(90)
	_ok(not g.is_over, "partida não termina sozinha")
	for h in g.get_hubs(1):
		h.die(null)
	await _frames(80)
	_ok(g.is_over, "aniquilação: fim ao perder todas as bases")
	_eq(_ended_team, 0, "aniquilação: equipe 0 vence")
	_ok(not g.players[1].alive, "jogador derrotado")
	await _stop(g)


func _t_domination() -> void:
	_config(["cet", "cx"], [0, 1], "domination")
	var g := await _start()
	var mc := g.mode
	_eq(mc.mode_id, "domination", "modo domination")
	_ok(mc.scores.has(0) and mc.scores.has(1), "placares por equipe")
	var ctrl: Array[CapturePoint] = []
	for cp in g.get_capture_points():
		if cp.point_type == "control":
			ctrl.append(cp)
	_ok(ctrl.size() >= 1, "pontos de controle existem (%d)" % ctrl.size())
	for cp in ctrl:
		cp.owner_id = 0
		cp.team = 0
	await _frames(120)
	_ok(float(mc.scores[0]) > 0.5, "placar da equipe 0 sobe (%.2f)" % float(mc.scores[0]))
	_ok(float(mc.scores[1]) == 0.0, "equipe 1 sem pontos")
	var hud := mc.get_hud_info()
	_eq(float(hud.get("score_target", 0.0)), Balance.DOMINATION_SCORE, "score_target")
	mc.scores[0] = Balance.DOMINATION_SCORE * 0.96
	await _frames(10)
	_ok(int(mc._milestone_idx[0]) >= 3, "marcos 50/75/90 disparados")
	mc.scores[0] = Balance.DOMINATION_SCORE - 0.01
	await _frames(30)
	_ok(g.is_over and _ended_team == 0, "dominação: vitória ao atingir a meta")
	await _stop(g)


func _horde_count(g: Game) -> int:
	return g.get_units(g.mode.horde_pid).size()


func _t_survival() -> void:
	_config(["cet", "cx"], [0, 0], "survival", "cratera_kepler", 1)
	MatchConfig.survival_waves = 3
	var g := await _start()
	var mc := g.mode
	_eq(mc.waves_total, 3, "waves_total da config")
	_ok(mc.horde_pid >= 0, "horde_pid detectado")
	_eq(mc.next_wave_in, Balance.SURVIVAL_FIRST_WAVE, "primeira onda no tempo")
	var hud := mc.get_hud_info()
	_ok(hud.has("wave") and hud.has("waves_total") and hud.has("next_wave_in"), "hud de resistência")
	var events: Array[String] = []
	EventBus.mode_event.connect(func(k: String, _d: Dictionary) -> void: events.append(k))
	var res_before := g.players[0].supplies
	mc.next_wave_in = 9.0
	await _frames(20)
	_ok(events.has("wave_incoming"), "aviso wave_incoming emitido")
	mc.next_wave_in = 0.05
	await _frames(10)
	_eq(mc.wave, 1, "onda 1 iniciou")
	var n1 := _horde_count(g)
	_ok(n1 >= 2, "onda 1 gerou unidades (%d)" % n1)
	await _frames(60)
	var moving := 0
	for u in g.get_units(mc.horde_pid):
		if not u.is_idle():
			moving += 1
	_ok(moving > 0, "horda recebeu ordens (%d/%d)" % [moving, n1])
	# limpa a onda
	for u in g.get_units(mc.horde_pid):
		u.die(null)
	await _frames(260)
	_ok(g.players[0].supplies >= res_before + float(Balance.SURVIVAL_BONUS_PER_WAVE["sup"]) - 1.0, "bônus de onda concedido")
	_ok(events.has("wave_cleared"), "wave_cleared emitido")
	_ok(mc.next_wave_in <= 30.5, "próxima onda adiantada")
	# onda 2 e 3 (final)
	mc.next_wave_in = 0.05
	await _frames(10)
	_eq(mc.wave, 2, "onda 2")
	var n2 := _horde_count(g)
	for u in g.get_units(mc.horde_pid):
		u.die(null)
	await _frames(260)
	mc.next_wave_in = 0.05
	await _frames(10)
	_eq(mc.wave, 3, "onda final")
	var n3 := _horde_count(g)
	_ok(n3 >= n2, "onda final maior que a anterior (%d >= %d)" % [n3, n2])
	_ok(not g.is_over, "ainda em jogo com a onda final viva")
	for u in g.get_units(mc.horde_pid):
		u.die(null)
	await _frames(260)
	_ok(g.is_over, "vitória ao limpar a onda final")
	_eq(_ended_team, 0, "equipe dos jogadores vence")
	MatchConfig.survival_waves = 0
	await _stop(g)


func _t_survival_defeat() -> void:
	_config(["cet", "cx"], [0, 0], "survival", "cratera_kepler", 1)
	MatchConfig.survival_waves = 3
	var g := await _start()
	for p in g.players:
		if p.team != C.HORDE_TEAM:
			for h in g.get_hubs(p.id):
				h.die(null)
	await _frames(80)
	_ok(g.is_over, "resistência: derrota ao perder todas as bases")
	_eq(_ended_team, C.HORDE_TEAM, "horda vence")
	MatchConfig.survival_waves = 0
	await _stop(g)


func _t_tutorial() -> void:
	_config(["cet", "cet"], [0, 1], "tutorial", "campo_treino", 1)
	MatchConfig.players[1]["ai_difficulty"] = "passivo"
	var g := await _start()
	var mc := g.mode
	var h := mc.get_hud_info()
	_eq(h.get("tutorial_step"), 1, "tutorial começa no passo 1")
	_ok(int(h.get("tutorial_steps", 0)) >= 9, "tutorial com 9+ passos")
	_ok(str(h.get("tutorial_title", "")) != "" and str(h.get("tutorial_text", "")) != "", "texto do passo")
	for i in 9:
		mc.advance_tutorial()
	h = mc.get_hud_info()
	_eq(h.get("tutorial_step"), 10, "passo final alcançado")
	await _frames(30)
	_ok(not g.is_over, "tutorial continua até destruir a base inimiga")
	for hub in g.get_hubs(1):
		hub.die(null)
	await _frames(80)
	_ok(g.is_over and _ended_team == 0, "tutorial: vitória ao destruir a base inimiga")
	await _stop(g)


func _t_compose() -> void:
	_config(["cet", "cx"], [0, 0], "survival", "cratera_kepler", 1)
	MatchConfig.survival_waves = 12
	var g := await _start()
	var sv: RefCounted = g.mode._survival
	for fid in GameDB.get_faction_ids():
		var prev := 0.0
		for w in range(1, 13):
			var list: Array[String] = sv.compose_wave(w, fid)
			_ok(not list.is_empty() and list.size() <= 48, "%s onda %d composta (%d)" % [fid, w, list.size()])
			var val := 0.0
			for id in list:
				_ok(id != "vs_drone" and id != "vs_ghost_tower", "sem temporárias")
				var d: Dictionary = GameDB.find_unit_any(id)
				val += float((d.get("cost", {}) as Dictionary).get("sup", 0)) + float((d.get("cost", {}) as Dictionary).get("ene", 0))
			_ok(val <= sv.wave_budget(w) + 0.5, "%s onda %d dentro do orçamento" % [fid, w])
			if w == 12 or w == 4:
				_ok(val > prev * 0.9, "%s onda %d não é menor" % [fid, w])
			prev = val
	MatchConfig.survival_waves = 0
	await _stop(g)
