extends RefCounted
## Lógica do modo Resistência (ondas da horda). Helper de ModeController (sem class_name).

const WARN_TIME := 10.0
const REISSUE_INTERVAL := 4.0
const MAX_UNITS_PER_WAVE := 48
const MIN_CLEAR_DELAY := 3.0
## Tempo máximo (s) até a próxima onda depois de limpar a anterior (recompensa por jogar rápido).
const CLEARED_NEXT_CAP := 30.0
const BOSS_EVERY := 4
const SPECIAL_EXCLUDE: Array[String] = ["vs_ghost_tower", "vs_drone"]

var mc: ModeController = null
var game: Game = null

var _warned: bool = false
var _spawning_done: bool = false
var _pending_clear: Array[int] = []
var _last_wave_time: float = -100.0
var _reissue_t: float = 0.0
var _tension: bool = false
var _spawn_cycle: int = 0
var _pool_cache: Dictionary = {}


func setup(p_mc: ModeController) -> void:
	mc = p_mc
	game = p_mc.game
	_warned = false
	_spawning_done = false
	_pending_clear.clear()
	_pool_cache.clear()


func objective_text() -> String:
	if mc.wave <= 0:
		return "Prepare a defesa: %d ondas virão" % mc.waves_total
	if _spawning_done and not _pending_clear.is_empty():
		return "Derrote a última onda!"
	if _pending_clear.is_empty():
		return "Sobreviva a %d ondas (onda %d/%d repelida)" % [mc.waves_total, mc.wave, mc.waves_total]
	return "Repila a onda %d de %d" % [mc.wave, mc.waves_total]


func is_boss_wave(w: int) -> bool:
	return w % BOSS_EVERY == 0 or w == mc.waves_total


# ----------------------------------------------------------------- tick

func tick(delta: float) -> void:
	if mc.horde_pid < 0:
		return
	if not _spawning_done:
		mc.next_wave_in -= delta
		var upcoming := mc.wave + 1
		if not _warned and mc.next_wave_in <= WARN_TIME and mc.next_wave_in > 0.0:
			_warned = true
			_warn(upcoming)
		if mc.next_wave_in <= 0.0:
			_spawn_wave(upcoming)
	_reissue_t += delta
	if _reissue_t >= REISSUE_INTERVAL:
		_reissue_t = 0.0
		_reissue_orders()


## Chamado a cada ~0.5 s: onda limpa?
func check() -> void:
	if mc.horde_pid < 0 or _pending_clear.is_empty():
		return
	if game.elapsed - _last_wave_time < MIN_CLEAR_DELAY:
		return
	if not game.get_units(mc.horde_pid).is_empty():
		return
	_on_cleared()


# ----------------------------------------------------------------- aviso e spawn

func _warn(w: int) -> void:
	var boss := is_boss_wave(w)
	var text := "Onda %d chegando em %d s" % [w, int(WARN_TIME)]
	if w == mc.waves_total:
		text = "ONDA FINAL chegando em %d s!" % int(WARN_TIME)
	elif boss:
		text = "Onda %d (CHEFE) chegando em %d s" % [w, int(WARN_TIME)]
	game.notify(-1, text, "warn")
	if not MatchConfig.is_test:
		Sfx.play("wave_incoming")
	EventBus.mode_event.emit("wave_incoming", {"wave": w, "total": mc.waves_total, "seconds": WARN_TIME, "boss": boss})


func wave_budget(w: int) -> float:
	var b: float = Balance.SURVIVAL_BUDGET_BASE + Balance.SURVIVAL_BUDGET_PER_WAVE * float(w) * (1.0 + Balance.SURVIVAL_BUDGET_GROWTH * float(w))
	if w == mc.waves_total:
		b *= 1.3
	elif is_boss_wave(w):
		b *= 1.15
	elif w <= 2:
		b *= 0.85
	return b


func _spawn_wave(w: int) -> void:
	mc.wave = w
	_last_wave_time = game.elapsed
	_warned = false
	var boss := is_boss_wave(w)
	var faction_id := _pick_faction()
	var list := compose_wave(w, faction_id)
	var points := _spawn_points()
	var used := clampi(1 + floori(float(w) / 4.0), 1, points.size())
	if boss:
		used = mini(points.size(), used + 1)
	var offset := _spawn_cycle
	_spawn_cycle += 1
	var spawned: Array[Unit] = []
	var rng := game.rng
	for i in list.size():
		var pt: Vector3 = points[(offset + i % used) % points.size()]
		var jitter := Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-7.0, 7.0))
		var facing := C.yaw_to(-pt) if pt.length() > 1.0 else 0.0
		var u := game.spawn_unit(mc.horde_pid, list[i], pt + jitter, facing, false)
		if u == null:
			continue
		u.set_meta("horde_wave", w)
		# a horda fica mais resistente a cada onda
		var mult := 1.0 + Balance.SURVIVAL_HP_GROWTH * float(w - 1)
		if mult > 1.0:
			u.max_hp *= mult
			u.hp = u.max_hp
		spawned.append(u)
	_pending_clear.append(w)
	if w >= mc.waves_total:
		_spawning_done = true
		mc.next_wave_in = 0.0
	else:
		mc.next_wave_in = Balance.SURVIVAL_WAVE_INTERVAL
	_dispatch(spawned)
	var where: Vector3 = points[offset % points.size()]
	var text := "Onda %d de %d: a horda atacou!" % [w, mc.waves_total]
	if w == mc.waves_total:
		text = "ONDA FINAL! A maior horda avança!"
	elif boss:
		text = "Onda %d: CHEFE! Unidades pesadas se aproximam!" % w
	game.notify(-1, text, "alert", where)
	EventBus.minimap_ping.emit(where, Color(1.0, 0.2, 0.15))
	EventBus.mode_event.emit("wave_started", {"wave": w, "total": mc.waves_total, "boss": boss, "units": spawned.size()})
	if not _tension and not MatchConfig.is_test:
		Sfx.play_music("tension")
		_tension = true


func _on_cleared() -> void:
	var waves := _pending_clear.duplicate()
	_pending_clear.clear()
	var bonus: Dictionary = Balance.SURVIVAL_BONUS_PER_WAVE
	var sup: int = int(bonus.get("sup", 0))
	var ene: int = int(bonus.get("ene", 0))
	var n := waves.size()
	var last_w: int = waves[n - 1]
	for p in game.players:
		if p.team == C.HORDE_TEAM or not p.alive:
			continue
		p.add_resources(float(sup * n), float(ene * n), false)
	if _spawning_done and last_w >= mc.waves_total:
		game.notify(-1, "Todas as ondas repelidas! Vitória!", "good")
		EventBus.mode_event.emit("wave_cleared", {"wave": last_w, "total": mc.waves_total, "final": true})
		_end_tension()
		var team := _winning_team()
		mc.finish_match(team)
		return
	game.notify(-1, "Onda %d repelida! +%d S +%d E" % [last_w, sup * n, ene * n], "good")
	if not MatchConfig.is_test:
		Sfx.play_ui("unit_ready")
	EventBus.mode_event.emit("wave_cleared", {"wave": last_w, "total": mc.waves_total, "final": false, "bonus": {"sup": sup * n, "ene": ene * n}})
	mc.next_wave_in = minf(mc.next_wave_in, CLEARED_NEXT_CAP)
	_end_tension()


func _end_tension() -> void:
	if _tension and not MatchConfig.is_test:
		Sfx.play_music("battle")
	_tension = false


func _winning_team() -> int:
	var lp := game.get_local_player()
	if lp != null and lp.alive and lp.team != C.HORDE_TEAM:
		return lp.team
	for p in game.players:
		if p.team != C.HORDE_TEAM and p.alive:
			return p.team
	return -1


# ----------------------------------------------------------------- composição

func _pick_faction() -> String:
	var hp := game.get_player(mc.horde_pid)
	var fixed := MatchConfig.survival_horde_faction
	if fixed != "" and not GameDB.get_faction(fixed).is_empty():
		return fixed
	if fixed == "":
		var ids := GameDB.get_faction_ids()
		if not ids.is_empty():
			return ids[game.rng.randi_range(0, ids.size() - 1)]
	return hp.faction_id if hp != null else "cx"


## Unidades elegíveis da facção: [{id, value, tier, cls, heavy}] (cache por facção).
func _pool(faction_id: String) -> Array:
	if _pool_cache.has(faction_id):
		return _pool_cache[faction_id]
	var out: Array = []
	var units: Dictionary = GameDB.get_faction(faction_id).get("units", {})
	for uid in units.keys():
		var id := str(uid)
		var d: Dictionary = units[uid]
		if SPECIAL_EXCLUDE.has(id) or float(d.get("temporary", 0.0)) > 0.0:
			continue
		var w: Dictionary = d.get("weapon", {})
		if w.is_empty() or float(w.get("damage", 0.0)) <= 0.0:
			continue
		var cost: Dictionary = d.get("cost", {})
		var value := float(cost.get("sup", 0)) + float(cost.get("ene", 0))
		if value <= 0.0:
			continue
		var cls := str(d.get("class", "infantry"))
		var tier := int(d.get("tier", 1))
		var heavy := value >= 300.0 or (tier >= 2 and cls != "infantry")
		out.append({"id": id, "value": value, "tier": tier, "cls": cls, "heavy": heavy, "role": str(d.get("role", ""))})
	if out.is_empty():
		# sem armas definidas: usa qualquer unidade não temporária
		for uid in units.keys():
			var d2: Dictionary = units[uid]
			if SPECIAL_EXCLUDE.has(str(uid)) or float(d2.get("temporary", 0.0)) > 0.0:
				continue
			var c2: Dictionary = d2.get("cost", {})
			out.append({"id": str(uid), "value": maxf(1.0, float(c2.get("sup", 0)) + float(c2.get("ene", 0))),
				"tier": int(d2.get("tier", 1)), "cls": str(d2.get("class", "infantry")), "heavy": false, "role": ""})
	_pool_cache[faction_id] = out
	return out


## Lista de ids de unidades da onda w (determinística pelo rng do jogo).
func compose_wave(w: int, faction_id: String) -> Array[String]:
	var result: Array[String] = []
	var pool := _pool(faction_id)
	if pool.is_empty():
		return result
	var budget := wave_budget(w)
	var boss := is_boss_wave(w)
	var total := maxi(mc.waves_total, 2)
	var progress := clampf(float(w - 1) / float(total - 1), 0.0, 1.0)
	var rng := game.rng
	# chefes: reserva ~55% do orçamento para unidades pesadas
	if boss and w >= 3:
		var heavy: Array = []
		for e in pool:
			if bool(e["heavy"]):
				heavy.append(e)
		var reserve := budget * 0.55
		var guard := 0
		while not heavy.is_empty() and reserve > 0.0 and guard < 12:
			guard += 1
			var aff: Array = []
			for e in heavy:
				if float(e["value"]) <= reserve:
					aff.append(e)
			if aff.is_empty():
				break
			var pick: Dictionary = aff[rng.randi_range(0, aff.size() - 1)]
			result.append(str(pick["id"]))
			reserve -= float(pick["value"])
			budget -= float(pick["value"])
	var safety := 0
	while result.size() < MAX_UNITS_PER_WAVE and safety < 200:
		safety += 1
		var cands: Array = []
		var weights: Array[float] = []
		var sum := 0.0
		for e in pool:
			var value: float = e["value"]
			if value > budget:
				continue
			var tier: int = e["tier"]
			var cls: String = e["cls"]
			var wt := 1.0
			if tier <= 1:
				wt = maxf(0.25, 1.6 - progress * 1.2)
			else:
				if w <= 2:
					continue
				wt = 0.15 + progress * 1.8
			if w <= 3 and (bool(e["heavy"]) or cls == "aircraft"):
				continue
			if cls == "aircraft":
				if w < 4:
					continue
				wt *= 0.6
			if w <= 5 and str(e["role"]).find("suporte") >= 0:
				wt *= 0.3
			if boss and bool(e["heavy"]):
				wt *= 2.0
			cands.append(e)
			weights.append(wt)
			sum += wt
		if cands.is_empty():
			break
		var r := rng.randf() * sum
		var chosen: Dictionary = cands[cands.size() - 1]
		for i in cands.size():
			r -= weights[i]
			if r <= 0.0:
				chosen = cands[i]
				break
		result.append(str(chosen["id"]))
		budget -= float(chosen["value"])
	if result.is_empty():
		# garante ao menos uma unidade (a mais barata)
		var cheapest: Dictionary = pool[0]
		for e in pool:
			if float(e["value"]) < float(cheapest["value"]):
				cheapest = e
		result.append(str(cheapest["id"]))
	return result


# ----------------------------------------------------------------- pontos de surgimento

func _spawn_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var ws: Array = game.map_def.get("wave_spawns", [])
	for v in ws:
		var p: Vector2 = v
		out.append(C.v3(p))
	if not out.is_empty():
		return out
	# sem wave_spawns: locais de partida não usados
	var sites: Array = game.map_def.get("start_sites", [])
	for i in sites.size():
		var used := false
		for p in game.players:
			if p.team != C.HORDE_TEAM and p.start_index == i:
				used = true
				break
		if not used:
			var sd: Dictionary = sites[i]
			var sp: Vector2 = sd.get("pos", Vector2.ZERO)
			out.append(C.v3(sp))
	if not out.is_empty():
		return out
	# bordas do mapa
	var size: Vector2 = game.map_def.get("size", Vector2(200, 200))
	var hx := size.x * 0.5 - 12.0
	var hz := size.y * 0.5 - 12.0
	out.append(Vector3(0.0, 0.0, hz))
	out.append(Vector3(0.0, 0.0, -hz))
	out.append(Vector3(hx, 0.0, 0.0))
	out.append(Vector3(-hx, 0.0, 0.0))
	return out


# ----------------------------------------------------------------- ordens

## Alvos hostis da horda: estruturas dos jogadores vivos (senão as unidades deles).
func _targets() -> Array[Entity]:
	var out: Array[Entity] = []
	for e in game.get_structures(-2):
		if is_instance_valid(e) and e.alive and e.owner_id >= 0 and e.team != C.HORDE_TEAM:
			out.append(e)
	if out.is_empty():
		for u in game.get_units(-2):
			if is_instance_valid(u) and u.alive and u.owner_id >= 0 and u.team != C.HORDE_TEAM:
				out.append(u)
	return out


func _nearest(list: Array[Entity], pos: Vector3) -> Entity:
	var best: Entity = null
	var best_d := INF
	for e in list:
		var d := C.dist2d_sq(e.global_position, pos)
		if d < best_d:
			best_d = d
			best = e
	return best


## Ordem inicial: grupos por ponto de surgimento seguem em marcha de ataque até a estrutura mais próxima.
func _dispatch(units: Array[Unit]) -> void:
	if units.is_empty():
		return
	var targets := _targets()
	if targets.is_empty():
		return
	var groups: Dictionary = {}
	for u in units:
		var t := _nearest(targets, u.global_position)
		if t == null:
			continue
		var key := t.get_instance_id()
		if not groups.has(key):
			groups[key] = {"target": t, "units": []}
		(groups[key]["units"] as Array).append(u)
	for key in groups.keys():
		var g: Dictionary = groups[key]
		var tgt: Entity = g["target"]
		Commands.move(game, g["units"], tgt.global_position, true)


## A cada ~4 s: unidades da horda ociosas voltam a avançar (ou atacam o que está perto).
func _reissue_orders() -> void:
	if mc.horde_pid < 0:
		return
	var horde := game.get_units(mc.horde_pid)
	if horde.is_empty():
		return
	var targets: Array[Entity] = []
	var built := false
	for u in horde:
		if not is_instance_valid(u) or not u.alive or not u.is_idle():
			continue
		if not built:
			targets = _targets()
			built = true
		if targets.is_empty():
			return
		var t := _nearest(targets, u.global_position)
		if t == null:
			continue
		var edge := C.dist2d(t.global_position, u.global_position) - t.radius
		if edge < 30.0 and u.can_attack(t):
			u.order_attack(t)
		else:
			u.order_move(t.global_position, true)
