extends RefCounted
## Produção da IA: pontuação de utilidade (pedra-papel-tesoura + bonus_vs), mistura ~50% counters / 30% base /
## 20% suporte, filas curtas, atenção a população e reservas do planejador. OWNER: agente ai.

const Cfg = preload("res://scripts/ai/ai_config.gd")
const Intel = preload("res://scripts/ai/ai_intel.gd")

var I: Intel = null
var game: Game = null
var pl: PlayerState = null
var pid: int = 0
var P: Cfg = null

## Último item enfileirado (debug) e se a população travou a produção.
var last_pick: String = ""
var pop_blocked: bool = false

var _ctx: Dictionary = {}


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


# ================================================================== contexto / pontuação

func _unit_defs() -> Dictionary:
	return pl.faction.get("units", {})


## Prepara pesos e contagens do exército (a cada avaliação).
func _make_ctx() -> void:
	var weights := I.enemy_weights()
	var total_pop := 0.0
	var support_pop := 0.0
	var art_pop := 0.0
	var combat_units := 0
	var same: Dictionary = {}
	var udefs := _unit_defs()
	for u in I.my_units:
		var d: Dictionary = udefs.get(u.def_id, {})
		if d.is_empty() or u.temporary_left > 0.0:
			continue
		var pop := float(d.get("pop", 1))
		total_pop += pop
		same[u.def_id] = float(same.get(u.def_id, 0.0)) + pop
		match _role_of(d):
			"support":
				support_pop += pop
			"artillery":
				art_pop += pop
				combat_units += 1
			_:
				combat_units += 1
	# unidades já na fila
	for s in game.get_structures(pid):
		if s is Building:
			for item in (s as Building).queue:
				var uid := str((item as Dictionary).get("unit_id", ""))
				var d2: Dictionary = udefs.get(uid, {})
				if d2.is_empty():
					continue
				var pop2 := float(d2.get("pop", 1))
				total_pop += pop2
				same[uid] = float(same.get(uid, 0.0)) + pop2
				match _role_of(d2):
					"support":
						support_pop += pop2
					_:
						combat_units += 1
	_ctx = {"w": weights, "total": total_pop, "support": support_pop, "art": art_pop, "combat": combat_units, "same": same}


static func _role_of(d: Dictionary) -> String:
	var ab: Dictionary = d.get("ability", {})
	var atype := str(ab.get("type", ""))
	if atype == "heal_pulse":
		return "support"
	if atype == "deploy_mode":
		return "artillery"
	return "core"


## Eficácia (≈1 = neutra) da unidade contra a composição inimiga esperada.
func unit_eff(d: Dictionary, weights: Dictionary) -> float:
	var w: Dictionary = d.get("weapon", {})
	var ucls := C.uclass_from_string(str(d.get("class", "infantry")))
	var bonus: Dictionary = w.get("bonus_vs", {})
	var total := 0.0
	for cname in ["infantry", "vehicle", "aircraft"]:
		var wt := float(weights.get(cname, 0.0))
		if wt <= 0.0:
			continue
		var tcls := C.uclass_from_string(cname)
		var eff := 0.05
		var can_hit := bool(w.get("hits_air", true)) if cname == "aircraft" else bool(w.get("hits_ground", true))
		if can_hit:
			eff = CombatRules.rps_mult(ucls, tcls) * float(bonus.get(cname, 1.0))
		# quão bem o inimigo daquela classe me contra-ataca
		var back := CombatRules.rps_mult(tcls, ucls)
		total += wt * eff / maxf(back, 0.5)
	return total


## Qualidade (poder por custo) da unidade, independente do inimigo.
func unit_quality(d: Dictionary) -> float:
	var w: Dictionary = d.get("weapon", {})
	var dmg := float(w.get("damage", 0.0))
	var cd := maxf(float(w.get("cooldown", 1.0)), 0.1)
	var dps := dmg / cd
	if float(w.get("splash", 0.0)) > 0.0:
		dps *= 1.2
	var hp := float(d.get("hp", 100.0)) + float(d.get("shield", 0.0))
	var cost: Dictionary = d.get("cost", {})
	# Energia parada vale menos: com estoque alto, a IA prefere unidades que gastam energia.
	var ene_w := 1.3 if I.pl.energy < 500.0 else 0.5
	var price := float(cost.get("sup", 0)) + ene_w * float(cost.get("ene", 0))
	var pr := hp * maxf(dps, 1.0) / 100.0
	return pow(pr / maxf(price, 20.0), 0.7)


## Pontuação final (sem jitter) de uma unidade dado o contexto atual.
func score_unit(uid: String, d: Dictionary) -> float:
	var eff := unit_eff(d, _ctx["w"])
	var k := P.counter_w * 2.0
	var s := pow(maxf(eff, 0.05), k) * unit_quality(d)
	var role := _role_of(d)
	var combat: int = _ctx["combat"]
	var total: float = maxf(float(_ctx["total"]), 1.0)
	match role:
		"support":
			var share := float(_ctx["support"]) / total
			if combat < 6:
				s *= 0.0
			elif share >= 0.14:
				s *= 0.05
			else:
				s *= 0.9
			# suporte que só cura blindados/estruturas vale menos sem veículos
			var ab: Dictionary = d.get("ability", {})
			var aff: Array = ab.get("affects", [])
			if aff.has("vehicle") and not aff.has("infantry"):
				var shares := I.my_class_shares()
				s *= 0.3 + float(shares.get("vehicle", 0.0)) * 1.5
		"artillery":
			var ashare := float(_ctx["art"]) / total
			if combat < 7:
				s *= 0.0
			elif ashare >= 0.17:
				s *= 0.1
			else:
				s *= 0.8
	# diversidade: evita encher o exército com uma só unidade
	var same_share := float((_ctx["same"] as Dictionary).get(uid, 0.0)) / total
	s /= 1.0 + 1.6 * same_share
	return s


func _tech_ok(d: Dictionary) -> bool:
	return int(d.get("hub_level", 1)) <= pl.get_tech_level()


## Candidatas ao prédio `b` (tier atual), com pontuação. [{"uid", "d", "score", "cost", "pop"}]
func _candidates(b: Building, max_tier: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var udefs := _unit_defs()
	for uid in b.get_produce_list():
		var id := str(uid)
		var d: Dictionary = udefs.get(id, {})
		if d.is_empty() or int(d.get("tier", 1)) > max_tier or not _tech_ok(d):
			continue
		var cost := pl.get_cost(d.get("cost", {}), str(d.get("class", "all")))
		out.append({"uid": id, "d": d, "score": score_unit(id, d), "cost": cost, "pop": int(d.get("pop", 1))})
	return out


## Razão entre a melhor unidade disponível após o tier 2 e a melhor atual (>1 = vale melhorar).
func tier2_gain(b: Building) -> float:
	if _ctx.is_empty():
		_make_ctx()
	var now_best := 0.0
	for c in _candidates(b, b.tier):
		now_best = maxf(now_best, float(c["score"]))
	var t2_best := 0.0
	for c in _candidates(b, 2):
		t2_best = maxf(t2_best, float(c["score"]))
	if t2_best <= 0.0:
		return 0.0
	return t2_best / maxf(now_best, 0.02)


## Valor do melhor produto de um tipo de prédio (para decidir construções extras).
func building_value(bid: String) -> float:
	if _ctx.is_empty():
		_make_ctx()
	var bdef: Dictionary = (pl.faction.get("buildings", {}) as Dictionary).get(bid, {})
	var best := 0.0
	var udefs := _unit_defs()
	for uid in bdef.get("produces", []):
		var d: Dictionary = udefs.get(str(uid), {})
		if d.is_empty() or int(d.get("tier", 1)) > 2 or not _tech_ok(d):
			continue
		best = maxf(best, score_unit(str(uid), d))
	return best


# ================================================================== produção

func _depth() -> int:
	var d := P.queue_depth
	if pl.supplies - I.reserve_sup > 650.0:
		d += 1
	return d


func think() -> void:
	pop_blocked = false
	_make_ctx()
	var plans: Array[Dictionary] = []
	var depth := _depth()
	for s in game.get_structures(pid):
		if not (s is Building):
			continue
		var b: Building = s
		if not b.alive or not b.is_ready() or b.upgrading or b.get_produce_list().is_empty():
			continue
		if b.queue.size() >= depth:
			continue
		var cands := _candidates(b, b.tier)
		if cands.is_empty():
			continue
		for c in cands:
			c["score"] = float(c["score"]) * game.rng.randf_range(0.9, 1.1)
		cands.sort_custom(func(a: Dictionary, z: Dictionary) -> bool: return float(a["score"]) > float(z["score"]))
		plans.append({"b": b, "cands": cands, "top": float(cands[0]["score"])})
	plans.sort_custom(func(a: Dictionary, z: Dictionary) -> bool: return float(a["top"]) > float(z["top"]))
	var bypass_reserve := I.threat_main or (game.elapsed - I.threat_time < 15.0 and I.threat_power > I.my_power * 0.5)
	for plan in plans:
		var b2: Building = plan["b"]
		if not is_instance_valid(b2) or b2.queue.size() >= depth:
			continue
		var cands2: Array = plan["cands"]
		var idx := 0
		for c in cands2:
			var cd: Dictionary = c
			if float(cd["score"]) <= 0.0001:
				break
			var cost: Dictionary = cd["cost"]
			var pop: int = cd["pop"]
			if pl.pop + pop > pl.pop_cap:
				pop_blocked = true
				idx += 1
				continue
			var rs := 0.0 if bypass_reserve else I.reserve_sup
			var re := 0.0 if bypass_reserve else I.reserve_ene
			var ok_sup := pl.supplies - rs >= float(cost.get("sup", 0))
			var ok_ene := pl.energy - re >= float(cost.get("ene", 0))
			if ok_sup and ok_ene:
				var r := Commands.train(game, pid, b2, str(cd["uid"]))
				if bool(r.get("ok", false)):
					last_pick = str((cd["d"] as Dictionary).get("short", cd["uid"]))
				break
			# melhor opção ainda não paga, mas quase: espera em vez de gastar com algo pior
			if idx == 0:
				var def_s := maxf(float(cost.get("sup", 0)) - (pl.supplies - rs), 0.0) / maxf(pl.supply_rate, 0.5)
				var def_e := maxf(float(cost.get("ene", 0)) - (pl.energy - re), 0.0) / maxf(pl.energy_rate, 0.3)
				if maxf(def_s, def_e) <= 8.0 and b2.queue.size() > 0:
					break
			idx += 1


## Modo passivo (tutorial): poucas unidades de infantaria de base, nada mais.
func think_passive() -> void:
	_make_ctx()
	var n := 0
	for u in I.my_units:
		if u.alive:
			n += 1
	for s in game.get_structures(pid):
		if s is Building:
			n += (s as Building).queue.size()
	if n >= P.passive_units:
		return
	for s in game.get_structures(pid):
		if not (s is Building):
			continue
		var b: Building = s
		if not b.is_ready() or b.queue.size() > 0 or b.get_produce_list().is_empty():
			continue
		var cands := _candidates(b, 1)
		cands.sort_custom(func(a: Dictionary, z: Dictionary) -> bool: return float(a["score"]) > float(z["score"]))
		for c in cands:
			if _role_of(c["d"]) != "core":
				continue
			var r := Commands.train(game, pid, b, str(c["uid"]))
			if bool(r.get("ok", false)):
				return
		return
