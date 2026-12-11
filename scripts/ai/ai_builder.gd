extends RefCounted
## Planejador de construção da IA: abertura por dificuldade, economia, produção, melhorias de tier, nível da base,
## torretas, pesquisa e expansões. Usa SOMENTE Commands.* (mesmas regras do humano). OWNER: agente ai.

const Cfg = preload("res://scripts/ai/ai_config.gd")
const Intel = preload("res://scripts/ai/ai_intel.gd")
const Prod = preload("res://scripts/ai/ai_production.gd")

const PROD_IDS: Array[String] = ["barracks", "garage", "hangar"]

var I: Intel = null
var prod: Prod = null
var game: Game = null
var pl: PlayerState = null
var pid: int = 0
var P: Cfg = null

## Expansão em andamento.
var exp_site: ExpansionSite = null
var exp_unit: Unit = null
var exp_since: float = 0.0
var exp_fails: int = 0
var _site_block: Dictionary = {}

## Texto da última decisão (debug).
var status: String = "abertura"

var _by_id: Dictionary = {}
var _builds_done: int = 0
var _hub_bonus_t: float = 0.0


func setup(p_intel: Intel, p_prod: Prod) -> void:
	I = p_intel
	prod = p_prod
	game = I.game
	pl = I.pl
	pid = I.pid
	P = I.P


func release() -> void:
	I = null
	prod = null
	game = null
	pl = null
	exp_site = null
	exp_unit = null


# ================================================================== ciclo

func think() -> void:
	var now := game.elapsed
	I.reserve_sup = 0.0
	I.reserve_ene = 0.0
	if I.my_hubs().is_empty():
		status = "sem base"
		return
	_index()
	_builds_done = 0
	var threatened := now - I.threat_time < 25.0 and I.threat_main
	if threatened or P.passive:
		_turret_step(now)
	_run_wants(now)
	if not P.passive:
		_expansion_step(now)
		_research_step(now)
		_turret_step(now)


func _index() -> void:
	_by_id.clear()
	for s in game.get_structures(pid):
		if s is Building and s.alive:
			var b: Building = s
			var arr: Array = _by_id.get(b.building_id, [])
			arr.append(b)
			_by_id[b.building_id] = arr


func _have(bid: String) -> int:
	return (_by_id.get(bid, []) as Array).size()


func _have_ready(bid: String) -> int:
	var n := 0
	for b in (_by_id.get(bid, []) as Array):
		if (b as Building).is_ready():
			n += 1
	return n


func _def(bid: String) -> Dictionary:
	var bdefs: Dictionary = pl.faction.get("buildings", {})
	return bdefs.get(bid, {})


func _free_slot_count() -> int:
	var n := 0
	for h in I.my_hubs():
		n += h.get_free_slots().size()
	return n


func _ready_expansions() -> int:
	var n := 0
	for h in I.my_hubs():
		if not h.is_main:
			n += 1
	return n


func _all_expansions() -> int:
	var n := 0
	for h in game.get_hubs(pid):
		if h.alive and not h.is_main:
			n += 1
	return n


# ================================================================== lista de desejos

func _run_wants(now: float) -> void:
	var wants := _make_wants(now)
	for w in wants:
		if _builds_done >= P.max_builds_per_think:
			break
		var res := _exec(w)
		if res == 1:
			_builds_done += 1
		elif res == 2 and bool(w.get("block", false)):
			break


func _exec(w: Dictionary) -> int:
	match str(w["kind"]):
		"build":
			return _try_build(str(w["id"]), bool(w.get("block", false)))
		"hub":
			return _try_hub_upgrade(w["hub"], bool(w.get("block", false)))
		"bupg":
			return _try_building_upgrade(w["b"], bool(w.get("block", false)))
	return 0


func _make_wants(now: float) -> Array[Dictionary]:
	var w: Array[Dictionary] = []
	var tech := pl.get_tech_level()
	var mh := I.main_hub()
	# --- 1. abertura
	var need := {}
	var bdefs: Dictionary = pl.faction.get("buildings", {})
	for id in P.opening:
		# pula itens que o nível da base ainda não libera (ex.: Garagem exige nível 2); entram no passo 4
		if int((bdefs.get(id, {}) as Dictionary).get("hub_level", 1)) > tech:
			continue
		need[id] = int(need.get(id, 0)) + 1
		if _have(id) < int(need[id]):
			w.append({"kind": "build", "id": id, "block": true})
			status = "abertura (%s)" % _bname(id)
			return w
	status = "desenvolvimento"
	# --- 2. nível 2 da base
	if mh != null and tech < 2 and (now >= P.hub2_after or (prod.pop_blocked and now > 90.0)) and mh.can_upgrade():
		w.append({"kind": "hub", "hub": mh, "block": true})
	# --- 3. energia: só constrói reator quando falta (suprimentos são o gargalo do jogo)
	var ene_short := pl.energy < 130.0 and pl.energy_rate < 3.2 + 0.12 * pl.supply_rate
	if ene_short and _have("power") < 3:
		w.append({"kind": "build", "id": "power", "block": false})
	# --- 4. tecnologia / produção secundária
	var wts := I.enemy_weights()
	var want_hangar_first := float(wts["vehicle"]) > 0.5
	var order_tech: Array[String] = ["armory", "hangar"]
	if want_hangar_first:
		order_tech = ["hangar", "armory"]
	if not P.research or now < P.research_after:
		order_tech = ["hangar"]
	# produção de veículos (Garagem) vem antes do resto assim que o nível da base libera
	order_tech.push_front("garage")
	for id in order_tech:
		if _have(id) < 1:
			if int((bdefs.get(id, {}) as Dictionary).get("hub_level", 1)) > tech:
				continue
			w.append({"kind": "build", "id": id, "block": false})
	# --- 5. extras de economia (principalmente nas expansões)
	var exps := _ready_expansions()
	var want_supply := 1 + (1 if exps >= 1 else 0) + (1 if exps >= 2 else 0)
	if _have("supply") < want_supply:
		w.append({"kind": "build", "id": "supply", "block": false})
	# --- 6. melhorias de tier das produções (counters) e da economia
	if now >= P.tier2_after:
		var up := _wanted_prod_upgrade()
		if up != null:
			w.append({"kind": "bupg", "b": up, "block": false})
	if now >= P.tier2_after * 0.8 + 40.0:
		for bid in ["supply", "power"]:
			for b in (_by_id.get(bid, []) as Array):
				var bb: Building = b
				if bb.is_ready() and bb.tier < 2 and not bb.upgrading and bb.can_upgrade():
					w.append({"kind": "bupg", "b": bb, "block": false})
					break
	# --- 7. nível 3 da base
	if mh != null and tech == 2 and (now >= P.hub3_after or (prod.pop_blocked and now > 240.0)) and mh.can_upgrade():
		w.append({"kind": "hub", "hub": mh, "block": true})
	# --- 8. produção extra quando sobra dinheiro
	var float_thr := 380.0 + 70.0 * float(_prod_count())
	if pl.supplies - I.reserve_sup > float_thr and _free_slot_count() > 0:
		var pick := _pick_extra_prod()
		if pick != "":
			w.append({"kind": "build", "id": pick, "block": false})
	# --- 9. melhorias de expansão
	if now >= P.hub2_after + 60.0:
		for h in I.my_hubs():
			if not h.is_main and h.can_upgrade() and pl.supplies > 450.0:
				w.append({"kind": "hub", "hub": h, "block": false})
				break
	# --- 10. armazém de pesquisa nível 2
	if P.research and now >= P.tier2_after + 120.0:
		for b in (_by_id.get("armory", []) as Array):
			var ab: Building = b
			if ab.is_ready() and ab.tier < 2 and not ab.upgrading and ab.can_upgrade() and _tier1_research_left(ab) <= 1:
				w.append({"kind": "bupg", "b": ab, "block": false})
	return w


func _prod_count() -> int:
	var n := 0
	for id in PROD_IDS:
		n += _have(id)
	return n


## Qual prédio de produção extra construir (o que mais agrada contra a composição inimiga; no máx. 2 de cada).
func _pick_extra_prod() -> String:
	var tech := pl.get_tech_level()
	var best := ""
	var best_s := -1.0
	for id in PROD_IDS:
		if _have(id) < 1 or _have(id) >= 2:
			continue
		var def := _def(id)
		if def.is_empty() or int(def.get("hub_level", 1)) > tech:
			continue
		var s := prod.building_value(id)
		# só constrói se todos os existentes desse tipo estão ocupados
		var busy := true
		for b in (_by_id.get(id, []) as Array):
			if (b as Building).is_ready() and (b as Building).queue.size() == 0:
				busy = false
		if busy and s > best_s:
			best_s = s
			best = id
	return best


func _tier1_research_left(b: Building) -> int:
	var n := 0
	var udefs: Dictionary = pl.faction.get("upgrades", {})
	for uid in b.get_research_list():
		var d: Dictionary = udefs.get(uid, {})
		if int(d.get("tier", 1)) <= 1 and not pl.has_upgrade(str(uid)):
			n += 1
	return n


## Prédio de produção que mais ganha ao subir para tier 2 (nulo se ninguém vale a pena).
func _wanted_prod_upgrade() -> Building:
	var best: Building = null
	var best_g := 1.05
	for id in PROD_IDS:
		for bb in (_by_id.get(id, []) as Array):
			var b: Building = bb
			if not b.is_ready() or b.tier >= 2 or b.upgrading or not b.can_upgrade():
				continue
			var g := prod.tier2_gain(b)
			if g > best_g:
				best_g = g
				best = b
	return best


# ================================================================== execução

func _bname(bid: String) -> String:
	var d := _def(bid)
	return str(d.get("name", bid))


## Escolhe o slot livre preferido para o prédio (economia -> expansões primeiro; resto -> base principal).
func _pick_slot(bid: String) -> BuildSlot:
	var hubs := I.my_hubs()
	var eco := str(_def(bid).get("role", "")) == "economy"
	if eco:
		hubs.reverse()
	for h in hubs:
		var fs := h.get_free_slots()
		if not fs.is_empty():
			return fs[0]
	return null


## 0 = impossível agora, 1 = construído, 2 = possível mas sem recursos.
func _try_build(bid: String, block: bool) -> int:
	var def := _def(bid)
	if def.is_empty():
		return 0
	if pl.get_tech_level() < int(def.get("hub_level", 1)):
		return 0
	var max_n := int(def.get("max_per_player", 0))
	if max_n > 0 and _have(bid) >= max_n:
		return 0
	var slot := _pick_slot(bid)
	if slot == null:
		return 0
	var cost := pl.get_cost(def.get("cost", {}), "building")
	if not pl.can_afford(cost):
		if block:
			_set_reserve(cost, 35.0)
		return 2
	var r := Commands.build(game, pid, slot, bid)
	if bool(r.get("ok", false)):
		_by_id[bid] = (_by_id.get(bid, []) as Array) + [game.get_buildings_of_type(pid, bid).back()]
		return 1
	return 0


func _try_hub_upgrade(hub: BaseHub, block: bool) -> int:
	if hub == null or not is_instance_valid(hub) or not hub.can_upgrade():
		return 0
	var info := hub.get_next_level_info()
	if info.is_empty():
		return 0
	var cost := pl.get_cost(info.get("cost", {}), "building")
	if not pl.can_afford(cost):
		if block:
			_set_reserve(cost, 45.0)
		return 2
	var r := Commands.upgrade_hub(game, pid, hub)
	return 1 if bool(r.get("ok", false)) else 0


func _try_building_upgrade(b: Building, block: bool) -> int:
	if b == null or not is_instance_valid(b) or not b.alive or not b.can_upgrade():
		return 0
	var up: Dictionary = b.def.get("upgrade", {})
	var cost := pl.get_cost(up.get("cost", {}), "building")
	# não deixa a produção parar por completo: exige um colchão pequeno
	if not pl.can_afford(cost):
		if block:
			_set_reserve(cost, 30.0)
		return 2
	var r := Commands.upgrade_building(game, pid, b)
	return 1 if bool(r.get("ok", false)) else 0


## Reserva recursos para um item caro só se der para juntá-los em `horizon` segundos.
func _set_reserve(cost: Dictionary, horizon: float) -> void:
	var sup := float(cost.get("sup", 0))
	var ene := float(cost.get("ene", 0))
	var t_sup := 0.0 if pl.supplies >= sup else (sup - pl.supplies) / maxf(pl.supply_rate, 0.2)
	var t_ene := 0.0 if pl.energy >= ene else (ene - pl.energy) / maxf(pl.energy_rate, 0.2)
	if maxf(t_sup, t_ene) <= horizon:
		I.reserve_sup = sup
		I.reserve_ene = ene


# ================================================================== torretas

func _turret_step(now: float) -> void:
	var tdefs: Dictionary = pl.faction.get("turrets", {})
	if tdefs.is_empty():
		return
	var tid := str(tdefs.keys()[0])
	var tdef: Dictionary = tdefs[tid]
	var threatened := now - I.threat_time < 90.0
	var survival := MatchConfig.mode_id == "survival"
	var cost := pl.get_cost(tdef.get("cost", {}), "turret")
	for h in I.my_hubs():
		var tur := h.get_turrets()
		var desire := P.turrets_per_hub
		if survival:
			desire += 1
		if now < P.turret_after and not threatened and not survival:
			desire = 0
		if threatened and h.is_main:
			desire = h.turret_slots.size()
		if P.passive:
			desire = P.turrets_per_hub
		if tur.size() < desire:
			if pl.supplies - I.reserve_sup >= float(cost.get("sup", 0)) + (0.0 if threatened else 40.0) and pl.energy - I.reserve_ene >= float(cost.get("ene", 0)):
				for ts in h.turret_slots:
					if is_instance_valid(ts) and ts.is_empty() and ts.unlocked:
						var r := Commands.build_turret(game, pid, ts, tid)
						if bool(r.get("ok", false)):
							return
						break
		elif not P.passive and pl.supplies - I.reserve_sup > 420.0:
			for t in tur:
				if t.is_ready() and t.tier < 2 and not t.upgrading and t.can_upgrade():
					var up: Dictionary = t.def.get("upgrade", {})
					var ucost := pl.get_cost(up.get("cost", {}), "turret")
					if pl.supplies - I.reserve_sup >= float(ucost.get("sup", 0)) + 200.0 and pl.energy - I.reserve_ene >= float(ucost.get("ene", 0)):
						Commands.upgrade_turret(game, pid, t)
						return


# ================================================================== pesquisa

func _research_step(now: float) -> void:
	if not P.research or now < P.research_after:
		return
	var udefs: Dictionary = pl.faction.get("upgrades", {})
	var floating := pl.supplies - I.reserve_sup > 500.0
	for ab in (_by_id.get("armory", []) as Array):
		var b: Building = ab
		if not b.is_ready() or b.upgrading:
			continue
		if b.research_queue.size() >= (2 if floating else 1):
			continue
		var best_id := ""
		var best_s := 0.0
		for uid in b.get_research_list():
			var id := str(uid)
			if pl.has_upgrade(id) or pl.researching.has(id):
				continue
			var d: Dictionary = udefs.get(id, {})
			if d.is_empty() or int(d.get("tier", 1)) > b.tier:
				continue
			var s := _upgrade_score(d, now)
			if s > best_s:
				best_s = s
				best_id = id
		if best_id == "":
			continue
		var cost := pl.get_cost((udefs[best_id] as Dictionary).get("cost", {}), "all")
		if pl.supplies - I.reserve_sup >= float(cost.get("sup", 0)) and pl.energy - I.reserve_ene >= float(cost.get("ene", 0)):
			Commands.research(game, pid, b, best_id)
		elif I.reserve_sup <= 0.0:
			_set_reserve(cost, 20.0)
		return


## Valor de uma melhoria para o exército atual (por custo).
func _upgrade_score(d: Dictionary, now: float) -> float:
	var shares := I.my_class_shares()
	var total := 0.0
	var effs: Array = d.get("effects", [])
	for e in effs:
		var ed: Dictionary = e
		var stat := str(ed.get("stat", ""))
		var cls := str(ed.get("class", "all"))
		var share := 1.0
		if cls == "turret" or cls == "building":
			share = 0.25
		elif shares.has(cls):
			share = 0.12 + float(shares[cls])
		var mult := float(ed.get("mult", 1.0))
		var add := float(ed.get("add", 0.0))
		var mag := 0.0
		var wt := 1.0
		match stat:
			"hp":
				mag = mult - 1.0
				wt = 1.0
			"damage":
				mag = mult - 1.0
				wt = 1.25
			"cooldown":
				mag = 1.0 / maxf(mult, 0.2) - 1.0
				wt = 1.1
			"armor_add":
				mag = add * 1.3
				wt = 1.0
			"shield":
				mag = mult - 1.0
				wt = 0.7
			"speed":
				mag = mult - 1.0
				wt = 0.3
			"range":
				mag = mult - 1.0
				wt = 0.55
			"vision":
				mag = mult - 1.0
				wt = 0.15
			"build_speed":
				mag = mult - 1.0
				wt = 0.3
			"cost":
				mag = 1.0 / maxf(mult, 0.2) - 1.0
				wt = 0.9
			"income_sup", "income_ene":
				mag = mult - 1.0
				wt = 2.6 if now < 600.0 else 1.6
		total += mag * wt * share
	var c: Dictionary = d.get("cost", {})
	var price := (float(c.get("sup", 0)) + 1.4 * float(c.get("ene", 0))) / 100.0
	return total / maxf(price, 0.5)


# ================================================================== expansões

func _expansion_step(now: float) -> void:
	if not P.expand or now < P.expand_after:
		_release_expander()
		return
	var hub_def: Dictionary = pl.faction.get("hub", {})
	var expd: Dictionary = hub_def.get("expansion", {})
	if expd.is_empty():
		return
	var cost := pl.get_cost(expd.get("cost", {}), "building")
	var have_n := _all_expansions()
	if have_n >= P.max_expansions:
		_release_expander()
		return
	# precisa de base nível 2 (dificil+) ou de dinheiro folgado (normal)
	if exp_site == null:
		if pl.get_tech_level() < 2 and now < P.hub2_after + 90.0:
			return
		if pl.supplies < float(cost.get("sup", 0)) * 0.45:
			return
		exp_site = _pick_site()
		if exp_site == null:
			return
		exp_unit = null
		exp_since = now
		exp_fails = 0
	if not is_instance_valid(exp_site) or not exp_site.is_free():
		_release_expander()
		return
	if now - exp_since > 110.0:
		_site_block[exp_site.site_index] = now + 90.0
		_release_expander()
		return
	if exp_unit == null or not is_instance_valid(exp_unit) or not exp_unit.alive:
		exp_unit = _pick_expander()
		if exp_unit == null:
			return
		I.roles[exp_unit.entity_id] = "expand"
	var dist := C.dist2d(exp_unit.global_position, exp_site.global_position)
	if dist > Balance.EXPANSION_CONTROL_RADIUS - 6.0:
		if exp_unit.is_idle():
			Commands.move(game, [exp_unit], exp_site.global_position, false)
		if dist < 110.0:
			_set_reserve(cost, 40.0)
		return
	_set_reserve(cost, 40.0)
	if not pl.can_afford(cost):
		return
	var r := Commands.build_expansion(game, pid, exp_site)
	if bool(r.get("ok", false)):
		I.reserve_sup = 0.0
		I.reserve_ene = 0.0
		_release_expander()
	else:
		exp_fails += 1
		if str(r.get("reason", "")).begins_with("Inimigos") and exp_fails >= 3:
			_site_block[exp_site.site_index] = now + 80.0
			_release_expander()


func _release_expander() -> void:
	if exp_unit != null and is_instance_valid(exp_unit):
		I.roles.erase(exp_unit.entity_id)
	exp_unit = null
	exp_site = null


## Local de expansão livre, não bloqueado e do "meu lado" do mapa.
func _pick_site() -> ExpansionSite:
	var home := I.home_pos()
	var best: ExpansionSite = null
	var best_s := INF
	var now := game.elapsed
	for s in game.get_expansion_sites():
		if not s.alive or not s.is_free():
			continue
		if float(_site_block.get(s.site_index, 0.0)) > now:
			continue
		var dm := C.dist2d(s.global_position, home)
		var es := I.nearest_enemy_start(s.global_position)
		if es.is_finite() and C.dist2d(s.global_position, es) < dm * 0.95:
			continue
		if I.enemy_power_near(s.global_position, 30.0) > 80.0:
			continue
		# evita expandir sobre outros jogadores aliados/inimigos (a base já ocupa o local)
		if dm < best_s:
			best_s = dm
			best = s
	return best


## Unidade rápida e livre para escoltar a expansão.
func _pick_expander() -> Unit:
	var best: Unit = null
	var best_s := -INF
	for u in I.my_units:
		if not u.alive or u.temporary_left > 0.0:
			continue
		var role := str(I.roles.get(u.entity_id, ""))
		if role == "capture" or role == "wave" or role == "expand":
			continue
		var s := u.speed - C.dist2d(u.global_position, exp_site.global_position) * 0.01
		if u.is_air:
			s -= 3.0
		if s > best_s:
			best_s = s
			best = u
	return best
