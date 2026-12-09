extends RefCounted
## Lógica do Tutorial guiado. Helper de ModeController (sem class_name).
## Os passos verificam o estado do jogo / EventBus; recursos e LP são concedidos para o jogador nunca travar.

const MIN_STEP_TIME := 1.5
const CHECK_INTERVAL := 0.25
const GRANT_INTERVAL := 2.0
const STEP_COUNT := 10

var mc: ModeController = null
var game: Game = null
var pid: int = 0
var step: int = 0

var _step_time: float = 0.0
var _check_t: float = 0.0
var _grant_t: float = 0.0
var _focus_start: Vector3 = Vector3.INF
var _rot_start: float = 0.0
var _unit_snapshot: Dictionary = {}
var _sel_flag: bool = false
var _produced_flag: bool = false
var _captured_flag: bool = false
var _power_flag: bool = false
var _finished: bool = false


func setup(p_mc: ModeController) -> void:
	mc = p_mc
	game = p_mc.game
	var lp := game.get_local_player()
	pid = lp.id if lp != null else 0
	step = 0
	_finished = false
	EventBus.selection_changed.connect(_on_selection)
	EventBus.unit_produced.connect(_on_produced)
	EventBus.capture_changed.connect(_on_capture)
	EventBus.power_used.connect(_on_power)
	_enter_step(0)


# ----------------------------------------------------------------- textos

func _bname(building_id: String, fallback: String) -> String:
	var p := game.get_player(pid)
	if p == null:
		return fallback
	var b: Dictionary = p.faction.get("buildings", {}).get(building_id, {})
	return str(b.get("full_name", b.get("name", fallback)))


func _power_unlocked() -> bool:
	var p := game.get_player(pid)
	return p != null and not p.unlocked_powers.is_empty()


func _step_info(i: int) -> Dictionary:
	match i:
		0:
			return {"title": "Mova a câmera",
				"text": "Use W A S D (ou encoste o mouse na borda da tela) para mover a câmera.\nGire com Q e E e aproxime ou afaste com a roda do mouse.",
				"objective": "Mova a câmera pelo mapa"}
		1:
			return {"title": "Selecione suas tropas",
				"text": "Clique numa unidade ou arraste um retângulo com o botão esquerdo para selecionar várias.\nCtrl+A seleciona todo o exército.",
				"objective": "Selecione suas unidades"}
		2:
			return {"title": "Mova as unidades",
				"text": "Com as unidades selecionadas, clique com o botão direito no chão para enviá-las até lá.",
				"objective": "Mova suas unidades"}
		3:
			return {"title": "Construa um Quartel",
				"text": "Clique com o botão esquerdo na sua base para abrir o menu radial.\nEscolha um slot livre e construa: %s." % _bname("barracks", "Quartel"),
				"objective": "Construa um Quartel"}
		4:
			return {"title": "Treine infantaria",
				"text": "Quando o Quartel ficar pronto, clique nele e treine um esquadrão.\nUnidades custam Suprimentos (S) e ocupam população.",
				"objective": "Treine uma unidade de infantaria"}
		5:
			return {"title": "Capture um ponto",
				"text": "Só a infantaria captura. Leve-a até um ponto de recurso (anel no chão) e clique nele com o botão direito.\nPontos capturados geram renda.",
				"objective": "Capture um ponto de recurso"}
		6:
			return {"title": "Fortaleça a economia",
				"text": "Construa %s em outro slot da base.\nMais renda por segundo significa um exército maior." % _bname("supply", "um Depósito de Suprimentos"),
				"objective": "Construa um prédio de economia"}
		7:
			return {"title": "Pedra, papel e tesoura",
				"text": "Infantaria vence aeronaves, veículos vencem infantaria e aeronaves vencem veículos.\nMonte um exército misto para vencer qualquer inimigo.",
				"objective": "Aprenda os counters"}
		8:
			if _power_unlocked():
				return {"title": "Use o Poder de Líder",
					"text": "Poder liberado! Pressione F1 (ou clique no painel à esquerda) e escolha o alvo no mapa.\nPoderes têm custo e tempo de recarga.",
					"objective": "Use seu Poder de Líder"}
			return {"title": "Desbloqueie um Poder de Líder",
				"text": "Você tem Pontos de Líder (LP). No painel à esquerda, clique no primeiro poder para desbloqueá-lo.\nDepois use-o com F1.",
				"objective": "Desbloqueie e use um Poder de Líder"}
		9:
			return {"title": "Destrua o posto inimigo",
				"text": "Use ataque em marcha (F + clique esquerdo) para levar o exército até a base inimiga, a leste.\nDestrua todas as bases para vencer!",
				"objective": "Destrua todas as bases inimigas"}
	return {"title": "", "text": "", "objective": "Destrua todas as bases inimigas"}


func hud_info() -> Dictionary:
	var d := _step_info(step)
	d["step"] = step + 1
	d["steps"] = STEP_COUNT
	return d


# ----------------------------------------------------------------- eventos

func _on_selection(selected: Array) -> void:
	if not selected.is_empty():
		_sel_flag = true


func _on_produced(building: Entity, unit: Entity) -> void:
	if is_instance_valid(building) and building.owner_id == pid and is_instance_valid(unit):
		_produced_flag = true


func _on_capture(_point: Entity, _old_owner: int, new_owner: int) -> void:
	if new_owner == pid:
		_captured_flag = true


func _on_power(player_id: int, _power_id: String, _pos: Vector3) -> void:
	if player_id == pid:
		_power_flag = true


# ----------------------------------------------------------------- passos

func advance() -> void:
	if _finished:
		return
	_complete_step(true)


func _enter_step(i: int) -> void:
	step = i
	mc.tutorial_step = i
	_step_time = 0.0
	_grant_t = 0.0
	if game.camera_rig != null and is_instance_valid(game.camera_rig):
		_focus_start = game.camera_rig.get_focus()
		_rot_start = game.camera_rig.rotation.y
	_unit_snapshot.clear()
	for u in game.get_units(pid):
		_unit_snapshot[u.get_instance_id()] = u.global_position
	_grant(true)
	var info := _step_info(i)
	EventBus.mode_event.emit("tutorial_step", {"step": i + 1, "steps": STEP_COUNT, "title": info["title"], "text": info["text"]})


func _complete_step(silent: bool = false) -> void:
	if not silent:
		game.notify(pid, "Objetivo concluído!", "good")
		if not MatchConfig.is_test:
			Sfx.play_ui("upgrade_complete")
	if step + 1 >= STEP_COUNT:
		_finished = true
		return
	_enter_step(step + 1)


func tick(delta: float) -> void:
	if _finished:
		return
	_step_time += delta
	_grant_t += delta
	if _grant_t >= GRANT_INTERVAL:
		_grant_t = 0.0
		_grant(false)
	_check_t += delta
	if _check_t < CHECK_INTERVAL:
		return
	_check_t = 0.0
	if _step_time < MIN_STEP_TIME:
		return
	if _step_done():
		_complete_step()


func _step_done() -> bool:
	var p := game.get_player(pid)
	if p == null:
		return false
	match step:
		0:
			if game.camera_rig == null or not is_instance_valid(game.camera_rig):
				return false
			var f := game.camera_rig.get_focus()
			if _focus_start.is_finite() and C.dist2d(f, _focus_start) > 12.0:
				return true
			return absf(angle_difference(game.camera_rig.rotation.y, _rot_start)) > 0.35
		1:
			if _sel_flag:
				return true
			if game.controller != null:
				for e in game.controller.selected:
					if is_instance_valid(e) and e.alive:
						return true
			return false
		2:
			for u in game.get_units(pid):
				var key := u.get_instance_id()
				if _unit_snapshot.has(key):
					var start: Vector3 = _unit_snapshot[key]
					if C.dist2d(u.global_position, start) > 8.0:
						return true
			return false
		3:
			return not game.get_buildings_of_type(pid, "barracks").is_empty()
		4:
			return _produced_flag
		5:
			if _captured_flag:
				return true
			for cp in game.get_capture_points():
				if cp.alive and cp.owner_id == pid:
					return true
			return false
		6:
			return not game.get_buildings_of_type(pid, "supply").is_empty()
		7:
			if _step_time >= 20.0:
				return true
			if _step_time < 9.0:
				return false
			var classes := {}
			for u in game.get_units(pid):
				classes[u.uclass] = true
			return classes.size() >= 2
		8:
			return _power_flag
		9:
			return false
	return false


## Concede o mínimo de recursos/LP necessário ao passo atual (o jogador nunca fica travado).
func _grant(initial: bool) -> void:
	var p := game.get_player(pid)
	if p == null or not p.alive:
		return
	var need_sup := 0.0
	var need_ene := 0.0
	match step:
		3:
			need_sup = _cost_of("buildings", "barracks", "sup") + 150.0
		4:
			need_sup = 350.0
			need_ene = 50.0
		6:
			need_sup = _cost_of("buildings", "supply", "sup") + 50.0
			need_ene = _cost_of("buildings", "supply", "ene")
		8:
			need_ene = 250.0
			if not _power_unlocked() and p.leader_points < 1:
				p.leader_points = 1
				EventBus.resources_changed.emit(pid)
		9:
			if initial:
				_ensure_army(p)
			need_sup = 300.0
	if p.supplies < need_sup or p.energy < need_ene:
		p.add_resources(maxf(0.0, need_sup - p.supplies), maxf(0.0, need_ene - p.energy), false)


func _cost_of(group: String, id: String, key: String) -> float:
	var p := game.get_player(pid)
	if p == null:
		return 0.0
	var d: Dictionary = p.faction.get(group, {}).get(id, {})
	var c: Dictionary = d.get("cost", {})
	return float(c.get(key, 0))


## Se o exército acabou, reforços chegam perto da base antes do ataque final.
func _ensure_army(p: PlayerState) -> void:
	var count := 0
	for u in game.get_units(pid):
		if u.alive and not bool(u.get_meta("temporary", false)):
			count += 1
	if count >= 4:
		return
	var hub := game.get_main_hub(pid)
	if hub == null:
		return
	var fwd := Vector3(sin(p.start_facing), 0.0, cos(p.start_facing))
	var list: Array = p.faction.get("start_units", [])
	for i in list.size():
		var pos := hub.global_position + fwd * 16.0 + Vector3(float(i % 4) * 4.0 - 6.0, 0.0, float(floori(float(i) / 4.0)) * 4.0)
		game.spawn_unit(pid, str(list[i]), pos, p.start_facing, false)
	game.notify(pid, "Reforços chegaram para o ataque final!", "info", hub.global_position + fwd * 16.0)
