class_name PlayerState
extends Node
## Estado de um jogador: economia, população, tecnologia, pontos de líder, estatísticas.
## OWNER: agente core-game.
## Custos são dicionários {"sup": int, "ene": int}.

var game: Game = null
var id: int = 0
var player_name: String = ""
var faction_id: String = ""
var faction: Dictionary = {}
var commander_id: String = ""
var commander: Dictionary = {}
var team: int = 0
var color_idx: int = 0
var color: Color = Color.WHITE
var is_ai: bool = false
var ai_difficulty: String = "normal"
var is_local: bool = false
var alive: bool = true
var start_index: int = 0
var start_pos: Vector3 = Vector3.ZERO
var start_facing: float = 0.0

# Economia
var supplies: float = 0.0
var energy: float = 0.0
## População usada (reservada ao entrar na fila) e limite.
var pop: int = 0
var pop_cap: int = 40
## Renda por segundo (recalculada por recompute_income()).
var supply_rate: float = 0.0
var energy_rate: float = 0.0
## Multiplicador de renda da dificuldade da IA etc.
var income_mult: float = 1.0

# Tecnologia
## upgrade_id -> true (concluídas)
var upgrades: Dictionary = {}
## upgrade_id -> true (em pesquisa — evita duplicadas)
var researching: Dictionary = {}
## Modificadores agregados: chave "<stat>_<classe>" -> mult. stat: hp, damage, speed, range, vision,
## cooldown, shield, armor_add, build_speed, income_sup, income_ene, cost.  classe: infantry, vehicle,
## aircraft, building, turret, all.
var mods: Dictionary = {}

# Líder
var leader_points: int = 0
## Progresso fracionário para o próximo LP (abates).
var lp_progress: float = 0.0
## power_id -> true
var unlocked_powers: Dictionary = {}
## power_id -> segundos restantes
var power_cooldowns: Dictionary = {}

# Estatísticas (exibidas no fim de partida)
var stats := {
	"units_built": 0, "units_lost": 0, "kills": 0, "buildings_built": 0, "buildings_lost": 0,
	"supplies_gathered": 0.0, "energy_gathered": 0.0, "powers_used": 0, "damage_dealt": 0.0,
	"crates": 0, "points_captured": 0,
}

var _lp_timer: float = 0.0
## Retomada: desvantagem atual (0..1), recarga da milícia e temporizador de reavaliação.
var comeback: float = 0.0
var _comeback_t: float = 0.0
var _militia_cd: float = 0.0


## Inicializa a partir de um dicionário de MatchConfig.players. Aplica recursos iniciais
## (Balance.START_RES[MatchConfig.starting_resources]), LP inicial e passivo do comandante.
func setup(p_game: Game, cfg: Dictionary) -> void:
	game = p_game
	id = int(cfg.get("id", 0))
	name = "Player_%d" % id
	player_name = str(cfg.get("name", "Jogador %d" % (id + 1)))
	faction_id = str(cfg.get("faction", "cet"))
	faction = GameDB.get_faction(faction_id)
	commander_id = str(cfg.get("commander", ""))
	commander = GameDB.get_commander(faction_id, commander_id)
	if commander.is_empty():
		var cmds: Array = GameDB.get_commanders(faction_id)
		if not cmds.is_empty():
			commander = cmds[0]
			commander_id = str(commander.get("id", ""))
	team = int(cfg.get("team", id))
	color_idx = int(cfg.get("color_idx", id))
	color = C.player_color(color_idx)
	is_ai = bool(cfg.get("is_ai", false))
	ai_difficulty = str(cfg.get("ai_difficulty", "normal"))
	start_index = int(cfg.get("start_index", id))
	alive = true
	var res: Dictionary = Balance.START_RES.get(MatchConfig.starting_resources, Balance.START_RES["normal"])
	supplies = float(res.get("sup", 0))
	energy = float(res.get("ene", 0))
	leader_points = Balance.LP_START
	lp_progress = 0.0
	_lp_timer = 0.0
	mods.clear()
	var passive: Dictionary = commander.get("passive", {})
	var pmods: Dictionary = passive.get("mods", {})
	for key in pmods.keys():
		var k := str(key)
		if k.begins_with("armor_add"):
			mods[k] = float(mods.get(k, 0.0)) + float(pmods[key])
		else:
			mods[k] = float(mods.get(k, 1.0)) * float(pmods[key])
	if team == C.HORDE_TEAM:
		pop_cap = Balance.POP_HARD_CAP


# ----------------------------------------------------------------- custos

func _cost_sup(cost: Dictionary) -> float:
	return float(cost.get("sup", 0))


func _cost_ene(cost: Dictionary) -> float:
	return float(cost.get("ene", 0))


func can_afford(cost: Dictionary, pop_cost: int = 0) -> bool:
	return afford_reason(cost, pop_cost) == ""


## Retorna o motivo em pt-BR se não puder pagar ("" se puder): "Suprimentos insuficientes", etc.
func afford_reason(cost: Dictionary, pop_cost: int = 0) -> String:
	if supplies + 0.001 < _cost_sup(cost):
		return "Suprimentos insuficientes"
	if energy + 0.001 < _cost_ene(cost):
		return "Energia insuficiente"
	if pop_cost > 0 and pop + pop_cost > pop_cap:
		return "População máxima atingida"
	return ""


func spend(cost: Dictionary, pop_cost: int = 0) -> bool:
	if not can_afford(cost, pop_cost):
		return false
	supplies = maxf(0.0, supplies - _cost_sup(cost))
	energy = maxf(0.0, energy - _cost_ene(cost))
	if pop_cost > 0:
		pop += pop_cost
	EventBus.resources_changed.emit(id)
	return true


## Devolve ratio * custo e libera pop_cost.
func refund(cost: Dictionary, pop_cost: int = 0, ratio: float = 1.0) -> void:
	supplies += _cost_sup(cost) * ratio
	energy += _cost_ene(cost) * ratio
	if pop_cost > 0:
		pop = maxi(0, pop - pop_cost)
	EventBus.resources_changed.emit(id)


func add_resources(sup: float, ene: float, count_as_gathered: bool = true) -> void:
	supplies += sup
	energy += ene
	if count_as_gathered:
		if sup > 0.0:
			stats["supplies_gathered"] = float(stats["supplies_gathered"]) + sup
		if ene > 0.0:
			stats["energy_gathered"] = float(stats["energy_gathered"]) + ene
	EventBus.resources_changed.emit(id)


func release_pop(n: int) -> void:
	if n <= 0:
		return
	pop = maxi(0, pop - n)
	EventBus.resources_changed.emit(id)


## Custo efetivo após modificadores (ex.: mods "cost_infantry"). Arredonda para inteiro.
func get_cost(base_cost: Dictionary, uclass_str: String = "all") -> Dictionary:
	var m := get_mod("cost", uclass_str)
	return {
		"sup": maxi(0, roundi(_cost_sup(base_cost) * m)),
		"ene": maxi(0, roundi(_cost_ene(base_cost) * m)),
	}


## Multiplicador agregado: mods[stat_all] * mods[stat_<uclass_str>] (1.0 se ausente).
## EXCEÇÃO: "armor_add" é aditivo — retorna a SOMA de armor_add_all + armor_add_<classe> (0.0 se ausente).
func get_mod(stat: String, uclass_str: String = "all") -> float:
	if stat == "armor_add":
		var s := float(mods.get("armor_add_all", 0.0))
		if uclass_str != "all":
			s += float(mods.get("armor_add_" + uclass_str, 0.0))
		return s
	var m := float(mods.get(stat + "_all", 1.0))
	if uclass_str != "all":
		m *= float(mods.get(stat + "_" + uclass_str, 1.0))
	return m


## Nível tecnológico do jogador = nível da base PRINCIPAL viva (se não houver, o maior nível entre as bases; 0 sem
## bases). Usado para requisitos "hub_level" de unidades, prédios e poderes.
func get_tech_level() -> int:
	if game == null:
		return 1
	var main := game.get_main_hub(id)
	if main != null:
		return main.level
	var best := 0
	for h in game.get_hubs(id):
		if h.alive and h.is_ready():
			best = maxi(best, h.level)
	return best


func has_upgrade(upgrade_id: String) -> bool:
	return bool(upgrades.get(upgrade_id, false))


## Aplica efeitos da melhoria em mods, marca concluída, chama game.on_mods_changed(id), EventBus.research_completed.
## effects: [{"stat": "hp", "class": "infantry", "mult": 1.2}, {"stat": "armor_add", "class": "vehicle", "add": 0.1}]
func apply_upgrade(upgrade_id: String, upgrade_def: Dictionary) -> void:
	var effs: Array = upgrade_def.get("effects", [])
	for eff in effs:
		var d: Dictionary = eff
		var stat := str(d.get("stat", ""))
		if stat == "":
			continue
		var key := "%s_%s" % [stat, str(d.get("class", "all"))]
		if d.has("add") or stat == "armor_add":
			var amount := float(d.get("add", d.get("mult", 0.0)))
			mods[key] = float(mods.get(key, 0.0)) + amount
		else:
			mods[key] = float(mods.get(key, 1.0)) * float(d.get("mult", 1.0))
	upgrades[upgrade_id] = true
	researching.erase(upgrade_id)
	if game != null:
		game.on_mods_changed(id)
		game.notify(id, "Pesquisa concluída: %s" % str(upgrade_def.get("name", upgrade_id)), "good")
		if is_local and game.is_setup_done:
			Sfx.play_ui("research_complete")
	EventBus.research_completed.emit(id, upgrade_id)


# ------------------------------------------------------------------ renda / pop

## Recalcula supply_rate/energy_rate: renda das bases (nível), prédios prontos (Building.get_income),
## pontos capturados (CapturePoint.get_income) * income_mult * mods income_*.
func recompute_income() -> void:
	if game == null:
		return
	var sup := 0.0
	var ene := 0.0
	if team != C.HORDE_TEAM:
		for h in game.get_hubs(id):
			if h.alive and h.is_ready():
				var inc: Dictionary = h.get_income()
				sup += float(inc.get("sup", 0.0))
				ene += float(inc.get("ene", 0.0))
		for s in game.get_structures(id):
			if s is Building and s.alive and (s as Building).is_ready():
				var inc2: Dictionary = (s as Building).get_income()
				sup += float(inc2.get("sup", 0.0))
				ene += float(inc2.get("ene", 0.0))
		for cp in game.get_capture_points():
			if cp.alive and cp.owner_id == id:
				var inc3: Dictionary = cp.get_income()
				sup += float(inc3.get("sup", 0.0))
				ene += float(inc3.get("ene", 0.0))
	supply_rate = sup * get_mod("income_sup") * income_mult * Balance.pace_income() * (1.0 + Balance.COMEBACK_SUPPLY_BONUS * comeback)
	energy_rate = ene * get_mod("income_ene") * income_mult * Balance.pace_income()
	EventBus.resources_changed.emit(id)


## Valor (sup + ene) do exército vivo de um jogador.
func _army_value(pid: int) -> float:
	var v := 0.0
	for u in game.get_units(pid):
		if is_instance_valid(u) and u.alive:
			var c: Dictionary = u.def.get("cost", {})
			v += float(c.get("sup", 0)) + float(c.get("ene", 0))
	return v


## Mecânica de retomada (Balance.COMEBACK_*): só no ritmo lento (Aniquilação/Dominação).
func _tick_comeback(delta: float) -> void:
	if game == null or Balance.pace_income() == 1.0:
		return
	_militia_cd = maxf(0.0, _militia_cd - delta)
	# câmbio de emergência (contínuo)
	if comeback > 0.0 and energy > Balance.COMEBACK_ENE_KEEP:
		var conv := minf(energy - Balance.COMEBACK_ENE_KEEP, Balance.COMEBACK_ENE_RATE * comeback * delta)
		energy -= conv
		supplies += conv * Balance.COMEBACK_ENE_TO_SUP
	_comeback_t -= delta
	if _comeback_t > 0.0:
		return
	_comeback_t = 3.0
	var mine := _army_value(id)
	var best := 0.0
	for other in game.players:
		if other != null and other.alive and other.team != team and other.team != C.HORDE_TEAM:
			best = maxf(best, _army_value(other.id))
	var prev := comeback
	var deficit := 0.0
	if best > 0.0:
		deficit = 1.0 - mine / best
	comeback = clampf((deficit - Balance.COMEBACK_START) / (1.0 - Balance.COMEBACK_START), 0.0, 1.0)
	if absf(comeback - prev) > 0.01:
		recompute_income()
	if prev < 0.25 and comeback >= 0.25:
		game.notify(id, "Reforços de Comando: renda de suprimento aumentada", "info")
	_try_militia()


func _try_militia() -> void:
	if comeback < Balance.COMEBACK_MILITIA_MIN or _militia_cd > 0.0:
		return
	var hub := game.get_main_hub(id)
	if hub == null or not hub.alive:
		return
	var threat := false
	for e in game.query_radius(hub.global_position, Balance.COMEBACK_MILITIA_RADIUS):
		if is_instance_valid(e) and e.alive and e is Unit and e.team != team and e.team >= 0:
			threat = true
			break
	if not threat:
		return
	_militia_cd = Balance.COMEBACK_MILITIA_COOLDOWN
	var list: Array = faction.get("start_units", [])
	var fwd := Vector3(sin(start_facing), 0.0, cos(start_facing))
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var base := hub.global_position + fwd * (hub.radius + 6.0)
	for i in list.size():
		var pos := base + side * ((float(i) - float(list.size() - 1) * 0.5) * 5.0)
		if game.pathfinder != null:
			pos = game.pathfinder.nearest_free(pos)
		game.spawn_unit(id, str(list[i]), pos, start_facing, false)
	game.notify(id, "Milícia da colônia mobilizada para defender a base", "alert", hub.global_position)


## Recalcula pop_cap a partir das bases (nível da principal + Balance.POP_PER_EXPANSION por expansão).
func recompute_pop_cap() -> void:
	if game == null:
		return
	if team == C.HORDE_TEAM:
		pop_cap = Balance.POP_HARD_CAP
		return
	var total := 0
	for h in game.get_hubs(id):
		if h.alive:
			total += h.get_pop_contribution()
	pop_cap = clampi(total, 0, Balance.POP_HARD_CAP)
	EventBus.resources_changed.emit(id)


# ------------------------------------------------------------------ líder

func add_leader_points(n: int) -> void:
	if n == 0:
		return
	leader_points = maxi(0, leader_points + n)
	if n > 0 and game != null:
		game.notify(id, "Ponto de Líder obtido!", "good")
	EventBus.resources_changed.emit(id)


## Progresso por abates: lp_progress += value / Balance.LP_PER_KILL_VALUE.
func add_kill_value(value: float) -> void:
	if value <= 0.0 or team == C.HORDE_TEAM:
		return
	lp_progress += value / Balance.LP_PER_KILL_VALUE
	var gained := 0
	while lp_progress >= 1.0:
		lp_progress -= 1.0
		gained += 1
	if gained > 0:
		add_leader_points(gained)


## Renda, LP por tempo (Balance.LP_TIME_INTERVAL). Cooldowns de poderes são do PowersSystem.
func tick(delta: float) -> void:
	if not alive or team == C.HORDE_TEAM:
		return
	var s := supply_rate * delta
	var e := energy_rate * delta
	if s > 0.0 or e > 0.0:
		supplies += s
		energy += e
		stats["supplies_gathered"] = float(stats["supplies_gathered"]) + s
		stats["energy_gathered"] = float(stats["energy_gathered"]) + e
	_tick_comeback(delta)
	_lp_timer += delta
	if _lp_timer >= Balance.LP_TIME_INTERVAL:
		_lp_timer -= Balance.LP_TIME_INTERVAL
		add_leader_points(1)
