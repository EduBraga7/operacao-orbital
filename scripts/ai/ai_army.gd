extends RefCounted
## Exército da IA: ponto de reunião, captura de pontos, defesa, ondas de ataque (reunir -> assalto), recuo e
## fogo concentrado. Só dá ordens via Commands.*. OWNER: agente ai.

const Cfg = preload("res://scripts/ai/ai_config.gd")
const Intel = preload("res://scripts/ai/ai_intel.gd")

const K_MOVE := 1
const K_AMOVE := 2
const K_ATTACK := 3
const K_CAPTURE := 4

var I: Intel = null
var game: Game = null
var pl: PlayerState = null
var pid: int = 0
var P: Cfg = null

## Estado geral: "reunir" | "defender" | "atacar" | "recuar".
var mode: String = "reunir"
var rally: Vector3 = Vector3.INF
var defending: bool = false
var wave_phase: String = ""
var wave_count: int = 0
var wave_target_desc: String = "—"

var _unit_by_id: Dictionary = {}
var _orders: Dictionary = {}
var _tasks: Dictionary = {}
var _rt: Dictionary = {}
var _cp_block: Dictionary = {}
var _wave_target_pos: Vector3 = Vector3.INF
var _wave_target_ent: Entity = null
var _wave_stage: Vector3 = Vector3.INF
var _wave_power0: float = 0.0
var _wave_phase_t: float = 0.0
var _wave_started: float = 0.0
var _wave_end: float = -1000.0
var _rally_t: float = 0.0
var _focus_t: float = 0.0
var _defend_end: float = -1000.0
var _searched: Dictionary = {}
var _clean_t: float = 0.0
var _n_total: int = 0
var _n_home: int = 0
var _n_wave: int = 0


func setup(p_intel: Intel) -> void:
	I = p_intel
	game = I.game
	pl = I.pl
	pid = I.pid
	P = I.P


func release() -> void:
	I = null
	game = null
	pl = null
	_wave_target_ent = null
	_tasks.clear()


# ================================================================== utilidades

func _role(u: Unit) -> String:
	return str(I.roles.get(u.entity_id, ""))


func home_units() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in I.my_units:
		if u.alive and not I.roles.has(u.entity_id):
			out.append(u)
	return out


func wave_units() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in I.my_units:
		if u.alive and str(I.roles.get(u.entity_id, "")) == "wave":
			out.append(u)
	return out


func power_of(units: Array) -> float:
	var s := 0.0
	for u in units:
		s += (u as Unit).get_power_rating()
	return s


func centroid(units: Array) -> Vector3:
	if units.is_empty():
		return Vector3.INF
	var c := Vector3.ZERO
	for u in units:
		c += (u as Unit).global_position
	c /= float(units.size())
	c.y = 0.0
	return c


## Envia ordem só às unidades cuja ordem anterior difere (evita refazer caminhos a cada avaliação).
func _order(units: Array, kind: int, pos: Vector3, force: bool = false) -> void:
	var now := game.elapsed
	var todo: Array[Unit] = []
	for raw in units:
		var u: Unit = raw
		if not is_instance_valid(u) or not u.alive:
			continue
		var o: Dictionary = _orders.get(u.entity_id, {})
		var need := force or o.is_empty()
		if not need:
			var ok_kind := int(o["k"])
			var op: Vector3 = o["p"]
			var age := now - float(o["t"])
			if ok_kind == K_ATTACK and kind != K_ATTACK and age < 4.0 and not u.is_idle():
				continue
			if ok_kind != kind or C.dist2d(op, pos) > 10.0:
				need = true
			elif u.is_idle() and age > 3.0 and C.dist2d(u.global_position, pos) > 14.0:
				need = true
		if need:
			todo.append(u)
			_orders[u.entity_id] = {"k": kind, "p": pos, "t": now}
	if todo.is_empty():
		return
	match kind:
		K_MOVE:
			Commands.move(game, todo, pos, false)
		K_AMOVE:
			Commands.move(game, todo, pos, true)


func _set_role(u: Unit, role: String) -> void:
	if role == "":
		I.roles.erase(u.entity_id)
	else:
		I.roles[u.entity_id] = role


# ================================================================== ciclo

func think() -> void:
	var now := game.elapsed
	_unit_by_id.clear()
	for u in I.my_units:
		_unit_by_id[u.entity_id] = u
	_cleanup(now)
	_update_rally(now)
	if P.passive:
		_defend(now)
		_idle_army(now)
		_update_mode(now)
		_n_total = I.my_units.size()
		_n_home = _n_total
		return
	_assign_captures(now)
	_defend(now)
	if MatchConfig.mode_id != "survival":
		_update_wave(now)
	_idle_army(now)
	_retreat_wounded(now)
	_update_mode(now)
	_n_total = I.my_units.size()
	_n_home = home_units().size()
	_n_wave = wave_units().size()


func _cleanup(now: float) -> void:
	for k in I.roles.keys():
		if not _unit_by_id.has(k):
			I.roles.erase(k)
			_tasks.erase(k)
			_rt.erase(k)
	if now - _clean_t > 20.0:
		_clean_t = now
		for k in _orders.keys():
			if not _unit_by_id.has(k):
				_orders.erase(k)


func _update_mode(now: float) -> void:
	if defending:
		mode = "defender"
	elif wave_phase != "":
		mode = "atacar"
	elif now - _wave_end < 15.0 and _wave_end > 0.0:
		mode = "recuar"
	else:
		mode = "reunir"


# ================================================================== reunião

func _update_rally(now: float) -> void:
	if now - _rally_t < 8.0 and rally.is_finite():
		return
	_rally_t = now
	var mh := I.main_hub()
	if mh == null:
		var hs := I.my_hubs()
		if hs.is_empty():
			return
		mh = hs[0]
	var home := mh.global_position
	var target := I.nearest_enemy_start(home)
	if not target.is_finite():
		target = Vector3.ZERO
	var dir := C.flat(target - home)
	if dir.length() < 1.0:
		dir = mh.get_forward()
	dir = dir.normalized()
	var dist := 27.0 if not P.passive else 20.0
	var pos := home + dir * dist
	if game.pathfinder != null:
		pos = game.pathfinder.nearest_free(game.pathfinder.clamp_to_bounds(pos, 4.0))
	pos.y = 0.0
	rally = pos
	for h in I.my_hubs():
		if C.dist2d(h.rally_point, rally) > 5.0:
			Commands.set_rally(game, pid, h, rally)


## Unidades paradas e longe do ponto de reunião voltam para ele.
func _idle_army(now: float) -> void:
	if not rally.is_finite() or defending or wave_phase == "reunir":
		return
	var stray: Array[Unit] = []
	for u in home_units():
		if u.deployed:
			continue
		if u.is_idle() and C.dist2d(u.global_position, rally) > 24.0:
			stray.append(u)
	if not stray.is_empty():
		_order(stray, K_AMOVE, rally)


# ================================================================== captura

func _assign_captures(now: float) -> void:
	if P.capture_tasks <= 0:
		return
	var domination := MatchConfig.mode_id == "domination"
	# --- valida tarefas existentes
	var active_cps: Dictionary = {}
	for eid in _tasks.keys():
		var t: Dictionary = _tasks[eid]
		var u: Unit = _unit_by_id.get(eid, null)
		var cp: CapturePoint = t.get("cp", null)
		if u == null or not u.alive or cp == null or not is_instance_valid(cp) or not cp.alive:
			_tasks.erase(eid)
			I.roles.erase(eid)
			continue
		var mine := cp.owner_id >= 0 and cp.team == pl.team
		if mine and not bool(t["done"]):
			t["done"] = true
			if not (domination and cp.point_type == "control"):
				_tasks.erase(eid)
				I.roles.erase(eid)
				continue
		elif not mine and bool(t["done"]):
			t["done"] = false
			t["t"] = now
			Commands.capture(game, [u], cp)
		if not bool(t["done"]):
			if now - float(t["t"]) > 80.0:
				_cp_block[cp.entity_id] = now + 70.0
				_tasks.erase(eid)
				I.roles.erase(eid)
				continue
			if u.is_idle():
				Commands.capture(game, [u], cp)
			active_cps[cp.entity_id] = int(active_cps.get(cp.entity_id, 0)) + 1
	var max_tasks := P.capture_tasks
	if active_cps.size() >= max_tasks:
		return
	# --- novas tarefas
	var home := I.home_pos()
	var cands: Array[Dictionary] = []
	for cp in game.get_capture_points():
		if not cp.alive:
			continue
		if cp.owner_id >= 0 and cp.team == pl.team:
			continue
		if float(_cp_block.get(cp.entity_id, 0.0)) > now:
			continue
		var need_n := 1
		if domination and cp.point_type == "control":
			need_n = P.capture_control_squads
		if int(active_cps.get(cp.entity_id, 0)) >= need_n:
			continue
		var d_me := C.dist2d(cp.global_position, home)
		var es := I.nearest_enemy_start(cp.global_position)
		var d_en := C.dist2d(cp.global_position, es) if es.is_finite() else 9999.0
		var limit := 1.05 if not domination else 1.35
		if d_me > d_en * limit + 6.0:
			continue
		if I.enemy_power_near(cp.global_position, 26.0) > 80.0:
			continue
		if cp.point_type == "energy" and pl.energy > 350.0 and pl.energy_rate > 2.5:
			continue
		var sc := d_me
		if cp.point_type == "control" and domination:
			sc -= 40.0
		elif cp.point_type == "supply":
			sc -= 12.0
		cands.append({"cp": cp, "s": sc, "need": need_n})
	if cands.is_empty():
		return
	cands.sort_custom(func(a: Dictionary, z: Dictionary) -> bool: return float(a["s"]) < float(z["s"]))
	for c in cands:
		var cp2: CapturePoint = c["cp"]
		var need := int(c["need"]) - int(active_cps.get(cp2.entity_id, 0))
		if active_cps.size() >= max_tasks and not active_cps.has(cp2.entity_id):
			break
		for i in need:
			var u2 := _closest_capturer(cp2.global_position)
			if u2 == null:
				return
			_set_role(u2, "capture")
			_tasks[u2.entity_id] = {"cp": cp2, "t": now, "done": false}
			Commands.capture(game, [u2], cp2)
			_orders.erase(u2.entity_id)
			active_cps[cp2.entity_id] = int(active_cps.get(cp2.entity_id, 0)) + 1


func _closest_capturer(pos: Vector3) -> Unit:
	var best: Unit = null
	var bd := INF
	for u in home_units():
		if not u.can_capture or u.temporary_left > 0.0 or u.get_hp_ratio() < 0.5:
			continue
		var d := C.dist2d(u.global_position, pos)
		if d < bd:
			bd = d
			best = u
	return best


# ================================================================== defesa

func _defend(now: float) -> void:
	var active := I.threat_pos.is_finite() and now - I.threat_time < 4.0
	if not active:
		if defending:
			defending = false
			_defend_end = now
		return
	var home := home_units()
	var tpos := I.threat_pos
	var passive_range := 55.0
	if P.passive:
		# tutorial: só reage a inimigos muito perto da base
		var near := false
		for t in I.threats:
			if C.dist2d(t.global_position, I.home_pos()) < passive_range:
				near = true
		if not near:
			return
	var hpow := power_of(home)
	# incursão pequena: destaca só as unidades mais próximas (o resto segue a vida normal)
	if not I.threat_main and I.threat_power < hpow * 0.45 and not P.passive:
		if defending:
			defending = false
			_defend_end = now
		var need := I.threat_power * 1.8 + 40.0
		var sorted: Array = home.duplicate()
		sorted.sort_custom(func(a: Unit, b: Unit) -> bool:
			return C.dist2d(a.global_position, tpos) < C.dist2d(b.global_position, tpos))
		var team_sel: Array = []
		var acc := 0.0
		for raw in sorted:
			var su: Unit = raw
			if su.deployed:
				continue
			team_sel.append(su)
			acc += su.get_power_rating()
			if acc >= need:
				break
		if not team_sel.is_empty():
			_order(team_sel, K_AMOVE, tpos)
		return
	defending = true
	var defenders: Array = home.duplicate()
	# poder insuficiente: chama capturadores perto e (se inteligente) a onda de ataque
	if I.threat_power > hpow * 0.8:
		for u in I.my_units:
			if _role(u) == "capture" and C.dist2d(u.global_position, tpos) < 90.0:
				defenders.append(u)
	if wave_phase != "" and P.smart_defense and I.threat_main:
		var wpow := power_of(wave_units())
		if I.threat_power > (hpow + 1.0) * 1.2 and wpow < I.threat_power * 4.0:
			for u in wave_units():
				defenders.append(u)
			_end_wave(now, false)
	if defenders.is_empty():
		return
	# quem já está perto da ameaça continua lutando sozinho
	var send: Array = []
	for raw in defenders:
		var u2: Unit = raw
		if u2.deployed and C.dist2d(u2.global_position, tpos) < u2.get_attack_range() * 1.4:
			continue
		if C.dist2d(u2.global_position, tpos) > 12.0:
			send.append(u2)
	if not send.is_empty():
		_order(send, K_AMOVE, tpos)


# ================================================================== ondas de ataque

func _update_wave(now: float) -> void:
	if wave_phase == "":
		_maybe_launch(now)
	else:
		_run_wave(now)


func wave_threshold(now: float) -> float:
	var thr := P.wave_base + P.wave_growth * maxf(0.0, now - P.wave_first) / 60.0
	if pl.pop_cap > 0 and float(pl.pop) >= float(pl.pop_cap) * P.wave_pop_trigger:
		thr *= 0.62
	return thr / maxf(P.aggression, 0.3)


func _maybe_launch(now: float) -> void:
	if now < P.wave_first or now - _wave_end < P.wave_cooldown or defending:
		return
	var home: Array[Unit] = []
	for u in home_units():
		if u.temporary_left > 0.0 and u.temporary_left < 12.0:
			continue
		home.append(u)
	if home.size() < P.min_wave_units:
		return
	var cen := centroid(home)
	var tgt := _pick_target(cen)
	if tgt.is_empty():
		return
	var thr := wave_threshold(now)
	var tpos: Vector3 = tgt["pos"]
	# não ataca posições comprovadamente muito defendidas
	var known_def := I.enemy_power_near(tpos, 45.0)
	thr = maxf(thr, known_def * 1.35)
	var pw := power_of(home)
	if pw < thr:
		return
	_launch(now, home, tgt, pw)


func _launch(now: float, units: Array, tgt: Dictionary, pw: float) -> void:
	wave_count += 1
	_wave_started = now
	_wave_power0 = pw
	_set_target(tgt)
	var cen := centroid(units)
	for raw in units:
		_set_role(raw as Unit, "wave")
	var dist := C.dist2d(cen, _wave_target_pos)
	if P.stage_regroup and dist > 95.0:
		var dir := C.flat(_wave_target_pos - cen).normalized()
		var stage := _wave_target_pos - dir * 48.0
		if game.pathfinder != null:
			stage = game.pathfinder.nearest_free(game.pathfinder.clamp_to_bounds(stage, 4.0))
		stage.y = 0.0
		_wave_stage = stage
		wave_phase = "reunir"
		_wave_phase_t = now
		_order(units, K_AMOVE, _wave_stage, true)
	else:
		wave_phase = "assalto"
		_wave_phase_t = now
		_order(units, K_AMOVE, _wave_target_pos, true)


func _set_target(tgt: Dictionary) -> void:
	_wave_target_pos = tgt["pos"]
	_wave_target_ent = tgt.get("ent", null)
	wave_target_desc = str(tgt.get("desc", "—"))


func _end_wave(now: float, retreat_home: bool) -> void:
	var wu := wave_units()
	for u in wu:
		_set_role(u, "")
	if retreat_home and rally.is_finite() and not wu.is_empty():
		_order(wu, K_MOVE, rally, true)
	wave_phase = ""
	_wave_end = now
	_wave_target_ent = null


func _run_wave(now: float) -> void:
	var wu := wave_units()
	var pw := power_of(wu)
	if wu.is_empty() or pw < _wave_power0 * 0.12:
		_end_wave(now, false)
		return
	var cen := centroid(wu)
	# reforços: unidades novas na base se juntam quando há poder suficiente
	_reinforce(now, wu)
	if wave_phase == "reunir":
		var near := 0
		for u in wu:
			if C.dist2d(u.global_position, _wave_stage) < 26.0:
				near += 1
		if float(near) >= float(wu.size()) * 0.7 or now - _wave_phase_t > 50.0:
			wave_phase = "assalto"
			_wave_phase_t = now
		else:
			_order(wu, K_AMOVE, _wave_stage)
			return
	# --- assalto: confere o alvo
	if _wave_target_ent == null or not is_instance_valid(_wave_target_ent) or not _wave_target_ent.alive:
		var tgt := _pick_target(cen)
		if tgt.is_empty():
			_end_wave(now, true)
			return
		_set_target(tgt)
	elif _wave_target_ent != null:
		_wave_target_pos = C.flat(_wave_target_ent.global_position)
	# alvo sem estrutura (posição inicial): vazio? marca como procurado
	if _wave_target_ent == null and C.dist2d(cen, _wave_target_pos) < 22.0 and I.vis_enemy_structs.is_empty():
		_searched[_key(_wave_target_pos)] = now
		var tgt2 := _pick_target(cen)
		if tgt2.is_empty():
			_end_wave(now, true)
			return
		_set_target(tgt2)
	# recuo de lutas perdidas
	if P.retreat and now - _wave_started > 20.0:
		var epow := I.enemy_power_near(cen, 45.0)
		if pw < _wave_power0 * 0.45 and epow > pw * 1.15:
			_end_wave(now, true)
			return
	_order(wu, K_AMOVE, _wave_target_pos)
	if P.focus_fire and now - _focus_t > 2.5:
		_focus_t = now
		_focus_fire(wu, cen)


func _reinforce(now: float, wu: Array[Unit]) -> void:
	if wave_phase != "assalto":
		return
	var home := home_units()
	if home.size() < 3:
		return
	var hp := power_of(home)
	if hp >= maxf(_wave_power0 * 0.3, 150.0) and not defending:
		_wave_power0 += hp
		for u in home:
			_set_role(u, "wave")
		_order(home, K_AMOVE, _wave_target_pos)


## Escolhe o alvo da onda: pontos (Dominação), expansões, estruturas conhecidas ou a base inicial inimiga.
func _pick_target(from: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_s := INF
	var now := game.elapsed
	if MatchConfig.mode_id == "domination":
		for cp in game.get_capture_points():
			if not cp.alive or cp.point_type != "control":
				continue
			if cp.owner_id >= 0 and cp.team == pl.team and not cp.contested:
				continue
			var s := C.dist2d(from, cp.global_position) - 30.0
			if s < best_s:
				best_s = s
				best = {"pos": C.flat(cp.global_position), "ent": null, "desc": "ponto %s" % cp.point_name}
	for s in I.known_enemy_structs():
		var d := C.dist2d(from, s.global_position)
		var sc := d
		if s is BaseHub:
			if not (s as BaseHub).is_main:
				sc -= 30.0
		elif s is Turret:
			sc += 35.0
		if sc < best_s:
			best_s = sc
			best = {"pos": C.flat(s.global_position), "ent": s, "desc": s.display_name}
	if not best.is_empty():
		return best
	# nada conhecido: vai à base inicial inimiga (ainda não procurada), depois a locais de expansão
	var home := I.home_pos()
	for epid in I.alive_enemy_pids():
		var sp: Vector3 = I.enemy_starts.get(epid, Vector3.INF)
		if not sp.is_finite():
			continue
		if now - float(_searched.get(_key(sp), -1000.0)) < 90.0:
			continue
		var d2 := C.dist2d(from, sp)
		if d2 < best_s:
			best_s = d2
			best = {"pos": C.flat(sp), "ent": null, "desc": "base inimiga (%s)" % game.get_player(epid).player_name}
	if not best.is_empty():
		return best
	for site in game.get_expansion_sites():
		if not site.alive or C.dist2d(site.global_position, home) < 60.0:
			continue
		if now - float(_searched.get(_key(site.global_position), -1000.0)) < 90.0:
			continue
		var d3 := C.dist2d(from, site.global_position)
		if d3 < best_s:
			best_s = d3
			best = {"pos": C.flat(site.global_position), "ent": null, "desc": "local de expansão"}
	return best


func _key(pos: Vector3) -> int:
	return int(round(pos.x / 8.0)) * 1000 + int(round(pos.z / 8.0))


# ================================================================== micro: recuo e foco

## Unidades muito feridas em luta recuam (dificil+) e voltam quando se recuperam.
func _retreat_wounded(now: float) -> void:
	if not P.retreat or not rally.is_finite():
		return
	for u in I.my_units:
		var role := _role(u)
		if role == "retreat":
			var since := float(_rt.get(u.entity_id, now))
			if now - since > 22.0 or u.get_hp_ratio() > 0.7:
				_set_role(u, "")
				_rt.erase(u.entity_id)
			continue
		if role != "wave" or u.temporary_left > 0.0:
			continue
		if u.get_hp_ratio() < 0.26 and u.value >= 100.0:
			var foe := game.find_nearest_enemy(pid, u.global_position, 26.0, true, true)
			if foe != null:
				_set_role(u, "retreat")
				_rt[u.entity_id] = now
				_order([u], K_MOVE, rally, true)


## Fogo concentrado (brutal): ataca o inimigo mais perigoso e barato de matar perto da onda.
func _focus_fire(wu: Array[Unit], cen: Vector3) -> void:
	var best: Entity = null
	var best_s := 0.0
	for e in I.vis_enemy_units:
		if not e.alive or not e.targetable:
			continue
		var d := C.dist2d(e.global_position, cen)
		if d > 34.0:
			continue
		var ehp := maxf(e.hp + e.shield, 30.0)
		var s := (e.get_power_rating() + 20.0) / ehp * (1.0 - clampf(d / 60.0, 0.0, 0.5))
		if s > best_s:
			best_s = s
			best = e
	if best == null:
		return
	var group: Array = []
	for u in wu:
		if u.can_attack(best) and C.dist2d(u.global_position, best.global_position) < u.get_attack_range() * 1.7 + 6.0:
			group.append(u)
	if group.size() < 2:
		return
	Commands.attack(game, group, best)
	Commands.move(game, group, _wave_target_pos, true, true)
	var now := game.elapsed
	for u in group:
		_orders[(u as Unit).entity_id] = {"k": K_ATTACK, "p": best.global_position, "t": now}


# ================================================================== texto

func describe() -> String:
	var s := "exército %d (força %d)" % [_n_total, int(I.my_power)]
	match mode:
		"atacar":
			s += " | onda %d (%s, %d un.) -> %s" % [wave_count, wave_phase, _n_wave, wave_target_desc]
		"defender":
			s += " | defendendo (%d inimigos, força %d)" % [I.threats.size(), int(I.threat_power)]
		"recuar":
			s += " | recuando"
		_:
			s += " | reunindo (%d na base, limiar %d)" % [_n_home, int(wave_threshold(game.elapsed))]
	return s
