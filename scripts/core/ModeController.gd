class_name ModeController
extends Node
## Regras do modo de jogo, condições de vitória/derrota, caixas de suprimento, ondas, tutorial.
## OWNER: agente modes.
##
## Modos (GameDB.get_modes()):
##  - "annihilation": jogador derrotado quando perde TODAS as bases (BaseHub). Última equipe viva vence.
##  - "domination":   pontos de controle (CapturePoint.point_type == "control") somam placar por equipe
##                    (Balance.DOMINATION_PER_POINT/s por ponto). Primeira equipe a Balance.DOMINATION_SCORE vence.
##                    Aniquilação também vale.
##  - "survival":     (Resistência) jogadores humanos/IA aliados (mesma equipe) contra ondas de uma horda
##                    (PlayerState extra com team = C.HORDE_TEAM, sem base). Ondas surgem em map.wave_spawns
##                    (ou start_sites não usados) e atacam a base mais próxima. Vence ao sobreviver a N ondas.
##  - "tutorial":     passos guiados (mover câmera, selecionar, construir, treinar, capturar, usar poder,
##                    destruir posto avançado inimigo). Inimigo "passivo".
## Também: gera caixas de suprimento (Balance.CRATE_*) em map.crate_spawns.
##
## A lógica de Resistência está em mode_survival.gd e a do Tutorial em mode_tutorial.gd (helpers sem class_name).

const SurvivalScript := preload("res://scripts/core/mode_survival.gd")
const TutorialScript := preload("res://scripts/core/mode_tutorial.gd")

const CHECK_INTERVAL := 0.5
const FIRST_CRATE_DELAY := 20.0
const MILESTONES: Array[float] = [0.5, 0.75, 0.9]

var game: Game = null
var mode_id: String = "annihilation"
var mode_def: Dictionary = {}
## team -> placar (dominação)
var scores: Dictionary = {}
var wave: int = 0
var waves_total: int = 0
var next_wave_in: float = 0.0
var horde_pid: int = -1
var tutorial_step: int = 0

## Quando true, o controlador não decide fim de partida (testes de lógica isolada).
var ended: bool = false

var _check_t: float = 0.0
var _crate_t: float = 0.0
var _initial_teams: int = 0
var _milestone_idx: Dictionary = {}
var _survival: RefCounted = null
var _tutorial: RefCounted = null
var _ready_done: bool = false


func setup(p_game: Game, p_mode_id: String) -> void:
	game = p_game
	mode_id = p_mode_id
	mode_def = GameDB.get_mode(p_mode_id)
	if mode_def.is_empty():
		mode_def = {"id": p_mode_id, "name": p_mode_id.capitalize(), "desc": ""}
	scores.clear()
	_milestone_idx.clear()
	wave = 0
	waves_total = 0
	next_wave_in = 0.0
	horde_pid = -1
	tutorial_step = 0
	ended = false
	_check_t = 0.0
	_crate_t = FIRST_CRATE_DELAY
	_survival = null
	_tutorial = null
	var teams: Dictionary = {}
	for p in game.players:
		if p.team == C.HORDE_TEAM:
			horde_pid = p.id
			continue
		teams[p.team] = true
		scores[p.team] = 0.0
		_milestone_idx[p.team] = 0
	_initial_teams = teams.size()
	if mode_id == "survival":
		waves_total = MatchConfig.survival_waves if MatchConfig.survival_waves > 0 else Balance.SURVIVAL_WAVES
		next_wave_in = Balance.SURVIVAL_FIRST_WAVE
		_survival = SurvivalScript.new()
		_survival.setup(self)
	elif mode_id == "tutorial":
		_tutorial = TutorialScript.new()
		_tutorial.setup(self)
	_ready_done = true


func tick(delta: float) -> void:
	if not _ready_done or game == null or game.is_over or ended:
		return
	_tick_crates(delta)
	if mode_id == "domination":
		_tick_domination(delta)
	elif mode_id == "survival" and _survival != null:
		_survival.tick(delta)
	elif mode_id == "tutorial" and _tutorial != null:
		_tutorial.tick(delta)
	_check_t += delta
	if _check_t >= CHECK_INTERVAL:
		_check_t = 0.0
		_check_defeats()
		if not game.is_over and not ended:
			_check_victory()
		if _survival != null and not game.is_over and not ended:
			_survival.check()


# ----------------------------------------------------------------- derrota / vitória

## Jogadores não-horde vivos.
func _live_players() -> Array[PlayerState]:
	var out: Array[PlayerState] = []
	for p in game.players:
		if p.team != C.HORDE_TEAM and p.alive:
			out.append(p)
	return out


func _has_live_hub(pid: int) -> bool:
	for h in game.get_hubs(pid):
		if is_instance_valid(h) and h.alive:
			return true
	return false


func _check_defeats() -> void:
	if game.elapsed < 1.0:
		return
	for p in _live_players():
		if not _has_live_hub(p.id):
			game.defeat_player(p.id)
			if game.is_over:
				ended = true
				return


func _check_victory() -> void:
	var live := _live_players()
	if mode_id == "survival":
		if live.is_empty():
			_finish(C.HORDE_TEAM)
		return
	var teams: Array[int] = []
	for p in live:
		if not teams.has(p.team):
			teams.append(p.team)
	if teams.is_empty():
		_finish(-1)
	elif teams.size() == 1 and _initial_teams >= 2:
		_finish(teams[0])


func _finish(team: int) -> void:
	if ended or game.is_over:
		return
	ended = true
	game.end_match(team)


## Chamado pelo helper de Resistência/Dominação para encerrar com vitória de uma equipe.
func finish_match(team: int) -> void:
	_finish(team)


# ----------------------------------------------------------------- caixas

func _tick_crates(delta: float) -> void:
	_crate_t -= delta
	if _crate_t > 0.0:
		return
	_crate_t = Balance.CRATE_INTERVAL
	if game.get_crates().size() >= Balance.CRATE_MAX:
		return
	var spawns: Array = game.map_def.get("crate_spawns", [])
	if spawns.is_empty():
		return
	var crates := game.get_crates()
	var free: Array[Vector3] = []
	for s in spawns:
		var v: Vector2 = s
		var pos := C.v3(v)
		var taken := false
		for c in crates:
			if is_instance_valid(c) and c.alive and C.dist2d(c.global_position, pos) < 4.0:
				taken = true
				break
		if not taken:
			free.append(pos)
	if free.is_empty():
		return
	var pick: Vector3 = free[game.rng.randi_range(0, free.size() - 1)]
	var crate := game.spawn_crate(pick)
	if crate != null:
		EventBus.minimap_ping.emit(pick, Color(1.0, 0.82, 0.3))
		game.notify(-1, "Caixa de suprimentos disponível", "info", pick)


# ----------------------------------------------------------------- dominação

func _tick_domination(delta: float) -> void:
	for cp in game.get_capture_points():
		if not is_instance_valid(cp) or not cp.alive or cp.point_type != "control":
			continue
		if cp.owner_id < 0:
			continue
		var p := game.get_player(cp.owner_id)
		if p == null or not p.alive or p.team == C.HORDE_TEAM:
			continue
		scores[p.team] = float(scores.get(p.team, 0.0)) + Balance.DOMINATION_PER_POINT * delta
	var best_team := -1
	var best := -1.0
	for t in scores.keys():
		var s: float = scores[t]
		_check_milestone(int(t), s)
		if s >= Balance.DOMINATION_SCORE and s > best:
			best = s
			best_team = int(t)
	if best_team >= 0:
		_finish(best_team)


func _check_milestone(team: int, score: float) -> void:
	var idx: int = _milestone_idx.get(team, 0)
	if idx >= MILESTONES.size():
		return
	var frac := score / Balance.DOMINATION_SCORE
	if frac < MILESTONES[idx]:
		return
	_milestone_idx[team] = idx + 1
	var pct := int(round(MILESTONES[idx] * 100.0))
	var lp := game.get_local_player()
	var mine := lp != null and lp.team == team
	var text := ""
	if mine:
		text = "Sua equipe alcançou %d%% da meta de Dominação!" % pct
	else:
		text = "%s alcançou %d%% da meta de Dominação!" % [team_label(team), pct]
	game.notify(-1, text, "good" if mine else "warn")
	if not MatchConfig.is_test:
		Sfx.play_ui("alert_info")
	EventBus.mode_event.emit("domination_milestone", {"team": team, "percent": pct, "score": score})


## Nome legível de uma equipe ("Comandante" / "A + B").
func team_label(team: int) -> String:
	var names: Array[String] = []
	for p in game.players:
		if p.team == team:
			names.append(p.player_name)
	if names.is_empty():
		return "Equipe %d" % (team + 1)
	return " + ".join(names)


# ----------------------------------------------------------------- HUD

## Informações para o HUD:
## {"mode": String, "title": String, "objective": String,
##  "scores": {team: float}, "score_target": float,            (dominação)
##  "wave": int, "waves_total": int, "next_wave_in": float,    (resistência)
##  "tutorial_title": String, "tutorial_text": String, "tutorial_step": int, "tutorial_steps": int}  (tutorial)
## As chaves específicas de modo só aparecem no respectivo modo.
func get_hud_info() -> Dictionary:
	var info := {
		"mode": mode_id,
		"title": str(mode_def.get("name", mode_id)),
		"objective": "Destrua todas as bases inimigas",
	}
	match mode_id:
		"domination":
			info["objective"] = "Controle os pontos até %d pontos" % int(Balance.DOMINATION_SCORE)
			info["scores"] = scores.duplicate()
			info["score_target"] = Balance.DOMINATION_SCORE
		"survival":
			if _survival != null:
				info["objective"] = _survival.objective_text()
			else:
				info["objective"] = "Sobreviva às ondas"
			info["wave"] = wave
			info["waves_total"] = waves_total
			info["next_wave_in"] = maxf(next_wave_in, 0.0)
		"tutorial":
			if _tutorial != null:
				var t: Dictionary = _tutorial.hud_info()
				info["objective"] = str(t.get("objective", "Siga as instruções"))
				info["tutorial_title"] = str(t.get("title", ""))
				info["tutorial_text"] = str(t.get("text", ""))
				info["tutorial_step"] = int(t.get("step", 0))
				info["tutorial_steps"] = int(t.get("steps", 0))
			else:
				info["objective"] = "Siga as instruções"
	return info


## Avança um passo do tutorial manualmente (HUD "pular" / testes).
func advance_tutorial() -> void:
	if _tutorial != null:
		_tutorial.advance()
