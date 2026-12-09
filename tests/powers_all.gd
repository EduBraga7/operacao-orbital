extends Node
## Teste do PowersSystem: desbloqueia e usa TODOS os poderes de todos os comandantes numa partida de teste
## e verifica efeitos (dano, spawns, status, névoa, recarga, custo) sem erros.
## Rodar: godot --headless --path . --fixed-fps 60 --quit-after 60000 res://tests/powers_all.tscn

const SCENE := "res://scenes/core/Game.tscn"
const A := Vector3(-30.0, 0.0, -40.0)   # só unidades próprias (fogo amigo)
const B := Vector3(40.0, 0.0, 40.0)     # inimigos
const CPOS := Vector3(0.0, 0.0, 60.0)   # aliados feridos / cápsulas
const D := Vector3(-40.0, 0.0, 30.0)    # destino do teleporte

var _fails: int = 0
var _checks: int = 0
var _unlocked_events: int = 0
var _used_events: int = 0


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	EventBus.power_unlocked.connect(func(_pid: int, _id: String) -> void: _unlocked_events += 1)
	EventBus.power_used.connect(func(_pid: int, _id: String, _pos: Vector3) -> void: _used_events += 1)
	var specs: Array = [
		["cet", "cet_duarte", "cx"], ["cet", "cet_vasquez", "vs"],
		["cx", "cx_vaelshira", "cet"], ["cx", "cx_ixa", "vs"],
		["vs", "vs_prime7", "cet"], ["vs", "vs_sol9", "cx"],
	]
	for s in specs:
		await _run_match(str(s[0]), str(s[1]), str(s[2]))
	print("powers_all: %d verificações, %d falhas (unlock=%d use=%d)" % [_checks, _fails, _unlocked_events, _used_events])
	get_tree().quit(1 if _fails > 0 else 0)


func _start(fid: String, cmd: String, enemy: String) -> Game:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	MatchConfig.match_seed = 11
	MatchConfig.add_player("P0", fid, cmd, 0, 0, false, "normal", 0)
	MatchConfig.add_player("P1", enemy, "", 1, 1, false, "normal", 1)
	MatchConfig.local_player_id = 0
	var scene: PackedScene = load(SCENE)
	var g: Game = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 200:
		await get_tree().physics_frame
		guard += 1
	return g


func _spawn_group(g: Game, pid: int, pos: Vector3, n: int) -> Array[Unit]:
	var out: Array[Unit] = []
	var p := g.get_player(pid)
	var starts: Array = p.faction.get("start_units", [])
	var uid := str(starts[0])
	for i in n:
		var off := Vector3(cos(float(i) * 2.1) * 3.0, 0.0, sin(float(i) * 2.1) * 3.0)
		var u := g.spawn_unit(pid, uid, pos + off, 0.0, false)
		if u != null:
			out.append(u)
	return out


func _hp(list: Array[Unit]) -> float:
	var s := 0.0
	for u in list:
		if is_instance_valid(u) and u.alive:
			s += u.hp + u.shield
	return s


func _run_match(fid: String, cmd: String, enemy: String) -> void:
	var g := await _start(fid, cmd, enemy)
	var tag := "[%s] " % cmd
	_ok(g.is_setup_done, tag + "partida iniciou")
	if not g.is_setup_done:
		g.queue_free()
		return
	var pw := g.powers
	var p := g.players[0]
	var ids := pw.get_player_powers(0)
	_ok(ids.size() == 4, tag + "4 poderes")
	# --- regras de desbloqueio
	p.leader_points = 0
	var first := ids[0]
	var st := pw.get_power_state(0, first)
	_ok(not bool(st["can_unlock"]) and str(st["unlock_reason"]) == "Pontos de Líder insuficientes", tag + "unlock sem LP: " + str(st["unlock_reason"]))
	_ok(not bool(st["can_use"]), tag + "bloqueado não usa")
	var r0 := pw.use(0, first, B)
	_ok(not bool(r0["ok"]) and str(r0["reason"]) == "Poder bloqueado", tag + "use bloqueado: " + str(r0["reason"]))
	p.leader_points = 50
	var third := ids[2]
	var st3 := pw.get_power_state(0, third)
	_ok(not bool(st3["can_unlock"]) and str(st3["unlock_reason"]).begins_with("Requer base nível"), tag + "req nível: " + str(st3["unlock_reason"]))
	g.get_main_hub(0).level = 3
	p.supplies = 99999.0
	p.energy = 99999.0
	# desbloqueio
	for id in ids:
		var lp0 := p.leader_points
		var ur := pw.unlock(0, id)
		_ok(bool(ur["ok"]), tag + "unlock " + id + ": " + str(ur["reason"]))
		_ok(p.leader_points == lp0 - int(pw.get_power_state(0, id)["lp_cost"]), tag + "LP gasto " + id)
		_ok(bool(p.unlocked_powers.get(id, false)), tag + "marcado desbloqueado " + id)
		var again := pw.unlock(0, id)
		_ok(not bool(again["ok"]), tag + "unlock duplo falha")
	# --- cenário
	var own_a := _spawn_group(g, 0, A, 3)
	var enemies := _spawn_group(g, 1, B, 6)
	var hurt := _spawn_group(g, 0, CPOS, 3)
	for u in hurt:
		u.hp = u.max_hp * 0.3
	await _frames(5)
	for id in ids:
		for u in enemies:
			if is_instance_valid(u) and u.alive:
				u.die()
		for u in own_a:
			if is_instance_valid(u) and u.alive:
				u.die()
		await _frames(2)
		own_a = _spawn_group(g, 0, A, 3)
		enemies = _spawn_group(g, 1, B, 6)
		await _frames(2)
		await _test_power(g, id, tag, own_a, enemies, hurt)
	# --- instâncias terminam
	await _frames(60 * 16)
	_ok(pw.get_active_powers(0).is_empty(), tag + "sem instâncias ativas ao final")
	_ok(not pw.is_beam_active(0), tag + "sem feixe ao final")
	_ok(not g.is_over, tag + "partida não terminou")
	g.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


func _test_power(g: Game, id: String, tag: String, own_a: Array[Unit], enemies: Array[Unit], hurt: Array[Unit]) -> void:
	var pw := g.powers
	var p := g.players[0]
	var def: Dictionary = pw.get_power_state(0, id)["def"]
	var eff: Dictionary = def["effect"]
	var etype := str(eff["type"])
	var t := tag + id + " (" + etype + "): "
	var st := pw.get_power_state(0, id)
	_ok(bool(st["can_use"]), t + "can_use: " + str(st["use_reason"]))
	var cost: Dictionary = def["cost"]
	var sup0 := p.supplies
	var ene0 := p.energy
	var dmg0 := float(p.stats["damage_dealt"])
	var used0 := int(p.stats["powers_used"])
	var target := B
	if etype == "heal_zone" or etype == "spawn":
		target = CPOS
	var ctx: Dictionary = {}
	if etype == "teleport":
		var sel: Array = []
		for u in own_a:
			sel.append(u)
		ctx["units"] = sel
		target = D
	if str(def["target"]) == "none":
		target = Vector3.INF
	# unidades para buffs: aliados no ponto da zona
	var units_before := g.get_units(0).size()
	var res := pw.use(0, id, target, ctx)
	_ok(bool(res["ok"]), t + "use ok: " + str(res["reason"]))
	if not bool(res["ok"]):
		return
	_ok(is_equal_approx(sup0 - p.supplies, float(cost["sup"])) and is_equal_approx(ene0 - p.energy, float(cost["ene"])), t + "custo cobrado")
	_ok(int(p.stats["powers_used"]) == used0 + 1, t + "powers_used")
	var cdv := pw.get_cooldown(0, id)
	_ok(is_equal_approx(cdv, float(def["cooldown"])), t + "recarga iniciada (%.1f)" % cdv)
	var again := pw.use(0, id, target, ctx)
	_ok(not bool(again["ok"]) and str(again["reason"]).begins_with("Em recarga"), t + "recarga bloqueia: " + str(again["reason"]))
	var sta := pw.get_power_state(0, id)
	_ok(not bool(sta["can_use"]) and float(sta["cooldown"]) > 0.0, t + "estado em recarga")
	match etype:
		"reveal":
			await _frames(30)
			_ok(g.fog.is_visible_to_team(p.team, B), t + "área revelada")
		"strike":
			# fogo amigo: mesmo poder sobre A depois de zerar a recarga
			var own_hp0 := _hp(own_a)
			p.power_cooldowns.erase(id)
			var r2 := pw.use(0, id, A, ctx)
			_ok(bool(r2["ok"]), t + "segundo uso em A")
			var wait := (float(eff["delay"]) + float(eff["count"]) * float(eff["interval"]) + 3.5) * 60.0
			await _frames(int(wait))
			_ok(float(p.stats["damage_dealt"]) > dmg0, t + "causou dano")
			_ok(is_equal_approx(_hp(own_a), own_hp0), t + "sem fogo amigo (%.0f vs %.0f)" % [_hp(own_a), own_hp0])
		"beam":
			_ok(pw.is_beam_active(0), t + "feixe ativo")
			var start := pw.get_beam_position(0)
			var goal := B + Vector3(24.0, 0.0, -10.0)
			var frames := int((float(eff["duration"]) - 1.0) * 60.0)
			for i in frames:
				pw.set_beam_target(0, goal)
				await get_tree().physics_frame
			var moved := C.dist2d(start, pw.get_beam_position(0))
			_ok(moved > 10.0, t + "feixe se moveu (%.1f)" % moved)
			_ok(float(p.stats["damage_dealt"]) > dmg0, t + "feixe causou dano")
			await _frames(150)
			_ok(not pw.is_beam_active(0), t + "feixe terminou")
		"heal_zone":
			var hp0 := _hp(hurt)
			await _frames(180)
			_ok(_hp(hurt) > hp0 + 20.0, t + "curou (%.0f -> %.0f)" % [hp0, _hp(hurt)])
		"buff_zone":
			await _frames(40)
			var sid := "power_" + id
			var affects := str(eff.get("affects", "allies"))
			if bool(eff.get("global", false)):
				var all_ok := true
				for u in g.get_units(0):
					if not u.has_status(sid):
						all_ok = false
				_ok(all_ok and not g.get_units(0).is_empty(), t + "buff global em todas as unidades")
				_ok(not enemies[0].has_status(sid), t + "inimigos fora do buff global")
			elif affects == "enemies":
				var n := 0
				for u in enemies:
					if u.alive and u.has_status(sid):
						n += 1
				_ok(n > 0, t + "inimigos afetados (%d)" % n)
			else:
				# aliados na zona: o ponto alvo é B (inimigos): espera-se que inimigos NÃO tenham o buff
				_ok(not enemies[0].has_status(sid), t + "inimigos fora do buff de aliados")
				p.power_cooldowns.erase(id)
				var r2 := pw.use(0, id, A)
				_ok(bool(r2["ok"]), t + "buff em A")
				await _frames(40)
				var n2 := 0
				for u in own_a:
					if u.alive and u.has_status(sid):
						n2 += 1
				_ok(n2 == own_a.size(), t + "aliados em A com o buff (%d)" % n2)
		"stun_zone":
			await _frames(10)
			var stunned := 0
			for u in enemies:
				if u.alive and u.is_stunned():
					stunned += 1
			var alive_n := 0
			for u in enemies:
				if u.alive:
					alive_n += 1
			_ok(stunned > 0 or alive_n == 0, t + "inimigos atordoados (%d)" % stunned)
			_ok(float(p.stats["damage_dealt"]) > dmg0, t + "causou dano")
			p.power_cooldowns.erase(id)
			var hp_a := _hp(own_a)
			var r3 := pw.use(0, id, A)
			_ok(bool(r3["ok"]), t + "segundo uso em A")
			await _frames(20)
			var own_stunned := false
			for u in own_a:
				if u.is_stunned():
					own_stunned = true
			_ok(not own_stunned and is_equal_approx(_hp(own_a), hp_a), t + "aliados intactos")
		"dot_zone":
			var hp_b := _hp(enemies)
			var hp_a2 := _hp(own_a)
			p.power_cooldowns.erase(id)
			pw.use(0, id, A)
			await _frames(240)
			_ok(_hp(enemies) < hp_b or float(p.stats["damage_dealt"]) > dmg0, t + "veneno causou dano")
			_ok(is_equal_approx(_hp(own_a), hp_a2), t + "veneno não fere aliados")
		"spawn":
			var n_units := 0
			for e2 in eff["units"]:
				n_units += int((e2 as Dictionary)["count"])
			var before := units_before
			await _frames(60 * 6)
			var after := g.get_units(0).size()
			_ok(after - before >= n_units, t + "unidades invocadas (%d -> %d, esperado +%d)" % [before, after, n_units])
			var tmp := float(eff.get("temporary", 0.0))
			if tmp > 0.0:
				var found := false
				for u in g.get_units(0):
					if u.temporary_left > 0.0:
						found = true
				_ok(found, t + "unidades temporárias")
		"teleport":
			await _frames(5)
			var close := 0
			for u in own_a:
				if u.alive and C.dist2d(u.global_position, D) < float(eff["radius"]) + 12.0:
					close += 1
			_ok(close == own_a.size(), t + "selecionadas no destino (%d/%d)" % [close, own_a.size()])
			# sem contexto: exército
			p.power_cooldowns.erase(id)
			var far_units := g.get_units(0)
			var r4 := pw.use(0, id, A + Vector3(10.0, 0.0, 10.0))
			_ok(bool(r4["ok"]), t + "teleporte do exército: " + str(r4["reason"]))
			await _frames(5)
			var near_a := 0
			for u in far_units:
				if u.alive and C.dist2d(u.global_position, A) < 35.0:
					near_a += 1
			_ok(near_a >= mini(far_units.size(), int(eff["max_units"])) - 1, t + "exército teleportado (%d)" % near_a)
	# a recarga diminui com o tempo
	var cd_a := pw.get_cooldown(0, id)
	await _frames(60)
	var cd_b := pw.get_cooldown(0, id)
	_ok(cd_b < cd_a or cd_a == 0.0, t + "recarga diminui")
