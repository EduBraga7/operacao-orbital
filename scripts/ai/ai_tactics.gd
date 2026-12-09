extends RefCounted
## Táticas da IA: habilidades de unidade (heurísticas por tipo) e Poderes de Líder (desbloqueio em ordem,
## uso em aglomerados/curas/reforços/revelação/teletransporte). Só usa Commands.* e consultas públicas. OWNER: agente ai.

const Cfg = preload("res://scripts/ai/ai_config.gd")
const Intel = preload("res://scripts/ai/ai_intel.gd")
const Army = preload("res://scripts/ai/ai_army.gd")

var I: Intel = null
var army: Army = null
var game: Game = null
var pl: PlayerState = null
var pid: int = 0
var P: Cfg = null

var last_power: String = ""
var abilities_used: int = 0
var powers_used: int = 0

var _last_power_t: float = -100.0
var _last_reveal_t: float = -100.0
var _deploy_t: Dictionary = {}
var _min_n: int = 3


func setup(p_intel: Intel, p_army: Army) -> void:
	I = p_intel
	army = p_army
	game = I.game
	pl = I.pl
	pid = I.pid
	P = I.P
	_min_n = 3 if (P.diff == "dificil" or P.diff == "brutal") else 4


func release() -> void:
	I = null
	army = null
	game = null
	pl = null


static func _val(e: Entity) -> float:
	return maxf(e.value, 40.0)


# ================================================================== habilidades de unidade

func micro(now: float) -> void:
	if P.passive or now < P.ability_after:
		return
	for u in I.my_units:
		if not u.alive or not u.has_ability() or not u.can_use_ability():
			continue
		var ab: Dictionary = u.ability
		var typ := str(ab.get("type", ""))
		if typ == "heal_pulse":
			_do_heal(u, ab)
			continue
		var reach := maxf(float(ab.get("range", 0.0)), u.get_attack_range()) + float(ab.get("radius", 0.0)) + 10.0
		var enemies := game.enemies_in_radius(pid, u.global_position, reach)
		if typ == "deploy_mode":
			_do_deploy(u, ab, now)
			continue
		if enemies.is_empty():
			continue
		match typ:
			"aoe_damage":
				_do_area(u, ab, enemies, false)
			"salvo":
				_do_area(u, ab, enemies, true)
			"dot_cone", "cone_damage":
				_do_cone(u, ab, enemies)
			"single_shot":
				_do_single(u, ab, enemies, 130.0)
			"beam_channel":
				_do_single(u, ab, enemies, 170.0)
			"emp_pulse":
				_do_emp(u, ab, enemies)
			"self_buff":
				_do_self_buff(u, ab, enemies)
			"aura_buff":
				_do_aura(u, ab, enemies)
			"blink":
				_do_blink(u, ab, enemies)
			"spawn_drones":
				_do_drones(u, ab, enemies)


func _cast(u: Unit, pos: Vector3, ent: Entity) -> bool:
	var r := Commands.ability(game, [u], pos, ent)
	if bool(r.get("ok", false)):
		abilities_used += 1
		return true
	return false


## Melhor centro (um dos inimigos) para efeito em área de raio `rad`.
func _best_center(cands: Array, rad: float, from: Vector3, max_dist: float) -> Dictionary:
	var best := {"pos": Vector3.INF, "count": 0, "value": 0.0}
	var n := 0
	for raw in cands:
		var c: Entity = raw
		if max_dist > 0.0 and C.dist2d(c.global_position, from) > max_dist:
			continue
		n += 1
		if n > 24:
			break
		var cnt := 0
		var val := 0.0
		for raw2 in cands:
			var o: Entity = raw2
			if C.dist2d(o.global_position, c.global_position) <= rad:
				cnt += 1
				val += _val(o)
		if val > float(best["value"]):
			best = {"pos": C.flat(c.global_position), "count": cnt, "value": val}
	return best


func _do_area(u: Unit, ab: Dictionary, enemies: Array[Entity], is_salvo: bool) -> void:
	var rng := float(ab.get("range", 0.0))
	var rad := float(ab.get("radius", 5.0))
	var from := u.global_position
	if rng <= 0.0:
		# centrada em si mesma
		var cnt := 0
		for e in enemies:
			if C.dist2d(e.global_position, from) <= rad:
				cnt += 1
		if cnt >= _min_n - 1:
			_cast(u, from, null)
		return
	var best := _best_center(enemies, rad, from, rng - 1.0)
	if int(best["count"]) <= 0:
		return
	var need_val := 300.0 if is_salvo else 360.0
	if int(best["count"]) >= _min_n or (float(best["value"]) >= need_val and int(best["count"]) >= 1 and (is_salvo or P.diff == "brutal")):
		_cast(u, best["pos"], null)


func _do_cone(u: Unit, ab: Dictionary, enemies: Array[Entity]) -> void:
	var rng := float(ab.get("range", 12.0))
	var inf: Array = []
	for e in enemies:
		if e.uclass == C.UClass.INFANTRY and C.dist2d(e.global_position, u.global_position) <= rng:
			inf.append(e)
	if inf.size() < 2:
		return
	var best := _best_center(inf, 6.0, u.global_position, rng)
	if int(best["count"]) >= 2:
		_cast(u, best["pos"], null)


## single_shot / beam_channel: alvo de maior valor (veículos, aeronaves, torretas, bases) ao alcance.
func _do_single(u: Unit, ab: Dictionary, enemies: Array[Entity], min_val: float) -> void:
	var rng := float(ab.get("range", 20.0))
	var best: Entity = null
	var best_s := 0.0
	for e in enemies:
		var d := C.dist2d(e.global_position, u.global_position) - u.radius - e.radius
		if d > rng:
			continue
		var s := _val(e)
		if e.uclass == C.UClass.VEHICLE or e.uclass == C.UClass.AIRCRAFT:
			s *= 1.4
		elif e.uclass == C.UClass.BUILDING:
			s *= 0.9
		if e.hp + e.shield < 250.0:
			s *= 0.4
		if s > best_s:
			best_s = s
			best = e
	if best != null and best_s >= min_val:
		_cast(u, best.global_position, best)


func _do_emp(u: Unit, ab: Dictionary, enemies: Array[Entity]) -> void:
	var rad := float(ab.get("radius", 10.0))
	var rng := float(ab.get("range", 0.0))
	var affects: Array = ab.get("affects", ["vehicle", "aircraft"])
	var tg: Array = []
	for e in enemies:
		if affects.has(C.uclass_to_string(e.uclass)):
			tg.append(e)
	if tg.is_empty():
		return
	if rng <= 0.0:
		var cnt := 0
		var val := 0.0
		for raw in tg:
			var e2: Entity = raw
			if C.dist2d(e2.global_position, u.global_position) <= rad:
				cnt += 1
				val += _val(e2) + e2.shield
		if cnt >= 2 or val >= 320.0:
			_cast(u, u.global_position, null)
		return
	var best := _best_center(tg, rad, u.global_position, rng)
	if int(best["count"]) >= 2 or float(best["value"]) >= 320.0:
		_cast(u, best["pos"], null)


func _engaged(u: Unit, enemies: Array[Entity]) -> bool:
	var rng := u.get_attack_range() * 1.5 + 8.0
	for e in enemies:
		if C.dist2d(e.global_position, u.global_position) <= rng:
			return true
	return false


func _do_self_buff(u: Unit, ab: Dictionary, enemies: Array[Entity]) -> void:
	if not _engaged(u, enemies):
		return
	var val := 0.0
	for e in enemies:
		if C.dist2d(e.global_position, u.global_position) <= u.get_attack_range() * 1.6 + 8.0:
			val += _val(e)
	if val >= 160.0 or u.get_hp_ratio() < 0.7:
		_cast(u, Vector3.INF, null)


func _do_aura(u: Unit, ab: Dictionary, enemies: Array[Entity]) -> void:
	if not _engaged(u, enemies):
		return
	var rad := float(ab.get("radius", 12.0))
	var n := 0
	for a in game.allies_in_radius(pid, u.global_position, rad):
		if a is Unit:
			n += 1
	if n >= 3:
		_cast(u, Vector3.INF, null)


func _do_blink(u: Unit, ab: Dictionary, enemies: Array[Entity]) -> void:
	var dist := float(ab.get("distance", 14.0))
	var near: Entity = null
	var nd := INF
	for e in enemies:
		var d := C.dist2d(e.global_position, u.global_position)
		if d < nd:
			nd = d
			near = e
	if near == null:
		return
	# fuga: muito ferida e cercada
	if u.get_hp_ratio() < 0.3 and nd < 16.0 and army.rally.is_finite():
		var away := C.flat(army.rally - u.global_position)
		if away.length() > 8.0:
			_cast(u, u.global_position + away.normalized() * dist, null)
			return
	# avanço: fecha a distância quando a luta está montada
	var rng := u.get_attack_range()
	if nd > rng * 1.35 and nd < dist + rng * 0.9 and army.defending == false:
		var allies := 0
		for a in game.allies_in_radius(pid, u.global_position, 16.0):
			if a is Unit and a != u:
				allies += 1
		if allies >= 3 and u.get_hp_ratio() > 0.6:
			var go := minf(dist, nd - rng * 0.8)
			if go > 5.0:
				var dir := C.flat(near.global_position - u.global_position).normalized()
				_cast(u, u.global_position + dir * go, null)


func _do_drones(u: Unit, ab: Dictionary, enemies: Array[Entity]) -> void:
	var cnt := 0
	for e in enemies:
		if C.dist2d(e.global_position, u.global_position) <= 30.0 and e.uclass != C.UClass.BUILDING:
			cnt += 1
	if cnt >= 2:
		_cast(u, Vector3.INF, null)


func _do_heal(u: Unit, ab: Dictionary) -> void:
	var rad := float(ab.get("radius", 10.0))
	var affects: Array = ab.get("affects", [])
	var hurt := 0
	var missing := 0.0
	for a in game.allies_in_radius(pid, u.global_position, rad):
		if a == u or not a.is_damaged():
			continue
		if not affects.is_empty() and not affects.has(C.uclass_to_string(a.uclass)):
			continue
		hurt += 1
		missing += (a.max_hp - a.hp) + (a.max_shield - a.shield)
	var amount := float(ab.get("heal", 0.0)) + float(ab.get("shield", 0.0))
	if hurt >= 2 or missing >= amount * 0.7:
		_cast(u, Vector3.INF, null)


## Artilharia: monta o modo cerco quando há alvos no alcance e nada perto; desmonta quando acaba.
func _do_deploy(u: Unit, ab: Dictionary, now: float) -> void:
	if now - float(_deploy_t.get(u.entity_id, -100.0)) < 4.0:
		return
	var w: Dictionary = u.weapon
	var minr := float(w.get("min_range", 0.0))
	var rng := u.get_attack_range()
	var foes := game.enemies_in_radius(pid, u.global_position, rng + 6.0)
	var in_range := 0
	var too_close := 0
	for e in foes:
		var d := C.dist2d(e.global_position, u.global_position) - e.radius
		if d <= rng and d >= minr + 2.0:
			in_range += 1
		elif d < minr + 2.0:
			too_close += 1
	if not u.deployed:
		# só monta parada (ou quase) e com alvos de verdade no alcance
		if in_range >= 1 and too_close == 0 and not u.is_moving():
			_deploy_t[u.entity_id] = now
			_cast(u, Vector3.INF, null)
	else:
		if in_range == 0 or too_close >= 2:
			_deploy_t[u.entity_id] = now
			_cast(u, Vector3.INF, null)


# ================================================================== Poderes de Líder

func powers(now: float) -> void:
	if P.passive or game.powers == null:
		return
	var ids: Array[String] = game.powers.get_player_powers(pid)
	if ids.is_empty():
		return
	# --- desbloqueio na ordem do comandante
	for id in ids:
		var st: Dictionary = game.powers.get_power_state(pid, id)
		if st.is_empty():
			continue
		if bool(st.get("unlocked", false)):
			continue
		if bool(st.get("can_unlock", false)):
			Commands.unlock_power(game, pid, id)
		break
	if now < P.power_after or now - _last_power_t < 4.0:
		return
	# --- uso: avalia do poder mais forte para o mais fraco
	var i := ids.size() - 1
	while i >= 0:
		var id2 := ids[i]
		i -= 1
		var st2: Dictionary = game.powers.get_power_state(pid, id2)
		if st2.is_empty() or not bool(st2.get("unlocked", false)) or not bool(st2.get("can_use", false)):
			continue
		var def: Dictionary = st2.get("def", {})
		var eff: Dictionary = def.get("effect", {})
		var choice := _eval_power(now, def, eff)
		if choice.is_empty():
			continue
		var pos: Vector3 = choice.get("pos", Vector3.ZERO)
		var ctx: Dictionary = choice.get("ctx", {})
		var r := Commands.use_power(game, pid, id2, pos, ctx)
		if bool(r.get("ok", false)):
			_last_power_t = now
			last_power = str(def.get("name", id2))
			powers_used += 1
			if str(eff.get("type", "")) == "reveal":
				_last_reveal_t = now
			return


func _enemy_ents() -> Array:
	var arr: Array = []
	for u in I.vis_enemy_units:
		if u.alive:
			arr.append(u)
	return arr


func _allied_value_near(pos: Vector3, rad: float) -> float:
	var v := 0.0
	for a in game.allies_in_radius(pid, pos, rad):
		if a is Unit:
			v += _val(a)
	return v


## Posição + contexto do poder, ou {} se não vale a pena agora.
func _eval_power(now: float, def: Dictionary, eff: Dictionary) -> Dictionary:
	var typ := str(eff.get("type", ""))
	var supreme := bool(def.get("supreme", false))
	var rad := float(eff.get("radius", def.get("radius", 8.0)))
	var foes := _enemy_ents()
	match typ:
		"strike", "beam", "stun_zone", "dot_zone":
			var pool: Array = foes
			if typ == "dot_zone":
				pool = []
				for e in foes:
					if (e as Entity).uclass == C.UClass.INFANTRY:
						pool.append(e)
			var min_val := 320.0 if not supreme else 480.0
			var min_cnt := _min_n if typ != "beam" else 3
			var cl := I.find_cluster(pool, maxf(rad, 6.0))
			if int(cl["count"]) >= min_cnt and float(cl["value"]) >= min_val:
				var cpos: Vector3 = cl["pos"]
				if _allied_value_near(cpos, rad * 0.9) < float(cl["value"]) * 0.35:
					return {"pos": cpos}
			# base inimiga durante o assalto (dificil+): golpes pesados contra estruturas
			if (typ == "strike" or typ == "beam") and (P.diff == "brutal" or P.diff == "dificil") and army.wave_phase == "assalto":
				var tpos := army._wave_target_pos
				var wcen := army.centroid(army.wave_units())
				if tpos.is_finite() and wcen.is_finite() and C.dist2d(wcen, tpos) < 45.0 and army._wave_target_ent != null:
					if _allied_value_near(tpos, rad * 0.9) < 150.0:
						return {"pos": tpos}
			return {}
		"heal_zone":
			var hurt: Array = []
			for u in I.my_units:
				if u.get_hp_ratio() < 0.65:
					hurt.append(u)
			if hurt.size() < 4:
				return {}
			var cl2 := I.find_cluster(hurt, maxf(rad, 6.0))
			if int(cl2["count"]) >= 4:
				return {"pos": cl2["pos"]}
			return {}
		"buff_zone":
			var affects := str(eff.get("affects", "allies"))
			if affects == "enemies":
				var cl3 := I.find_cluster(foes, maxf(rad, 6.0))
				if int(cl3["count"]) >= _min_n and float(cl3["value"]) >= 320.0:
					return {"pos": cl3["pos"]}
				return {}
			# aliados engajados: unidades minhas com inimigos perto
			var eng: Array = []
			for u in I.my_units:
				if u.get_hp_ratio() <= 0.0:
					continue
				for e in I.vis_enemy_units:
					if C.dist2d(e.global_position, u.global_position) <= u.get_attack_range() + 10.0:
						eng.append(u)
						break
			var need := 5 if not bool(eff.get("global", false)) else 6
			if eng.size() < need:
				return {}
			var cl4 := I.find_cluster(eng, maxf(rad, 8.0))
			if float(cl4["count"]) >= minf(float(need), 5.0):
				return {"pos": cl4["pos"]}
			return {}
		"spawn":
			var eng2: Array = []
			for u in I.my_units:
				for e in I.vis_enemy_units:
					if C.dist2d(e.global_position, u.global_position) <= u.get_attack_range() + 8.0:
						eng2.append(u)
						break
			var defending := I.threat_main and I.threat_power >= 180.0 and now - I.threat_time < 6.0
			if defending:
				var home := I.home_pos()
				var d := C.flat(home - I.threat_pos)
				var dpos := I.threat_pos + (d.normalized() * minf(10.0, d.length()) if d.length() > 0.5 else Vector3.ZERO)
				return {"pos": dpos}
			if eng2.size() >= 3 and I.vis_enemy_power >= I.my_power * 0.35:
				var cl5 := I.find_cluster(foes, 9.0)
				if int(cl5["count"]) >= 3 and float(eff.get("impact_damage", 0.0)) > 0.0:
					return {"pos": cl5["pos"]}
				var cl6 := I.find_cluster(eng2, 12.0)
				if int(cl6["count"]) >= 3:
					return {"pos": cl6["pos"]}
			return {}
		"reveal":
			if now - _last_reveal_t < 75.0:
				return {}
			if I.known_enemy_structs().is_empty():
				var tgt := I.nearest_enemy_start(I.home_pos())
				if tgt.is_finite() and now > 60.0:
					return {"pos": tgt}
			elif army.wave_phase == "reunir" and army._wave_target_pos.is_finite():
				return {"pos": army._wave_target_pos}
			return {}
		"teleport":
			if army.wave_phase == "reunir" and army._wave_stage.is_finite():
				var wu := army.wave_units()
				var wc := army.centroid(wu)
				if wu.size() >= 5 and wc.is_finite() and C.dist2d(wc, army._wave_stage) > 75.0:
					return {"pos": army._wave_stage, "ctx": {"units": wu}}
			return {}
	return {}
