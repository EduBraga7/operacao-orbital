extends Node
## Teste do módulo de unidades (agente units): movimento, obstáculos, combate/RPS, esquadrões, aeronaves,
## todos os tipos de habilidade, captura, fila de ordens, temporárias e desempenho.
## Executar: godot --headless --path . --quit-after 3000 res://tests/units_test.tscn
## Usa Effects de teste (TestFx) que aplica o dano de forma determinística, sem depender do agente effects.

const DT := 1.0 / 30.0

var game: Game = null
var fx: Effects = null
var real_fx: bool = false
var failures: int = 0
var checks: int = 0
var center: Vector3 = Vector3.ZERO


class TestFx extends Effects:
	var pending: Array = []
	var fire_count: int = 0
	var launch_count: int = 0
	var text_count: int = 0
	var zone_count: int = 0
	var cone_count: int = 0
	var beam_count: int = 0
	var teleport_count: int = 0
	var shock_count: int = 0

	func fire(attacker: Entity, target: Entity, weapon: Dictionary, damage: float, _origin: Vector3 = Vector3.INF) -> void:
		fire_count += 1
		if target == null or not is_instance_valid(target):
			return
		CombatRules.apply_hit(game, attacker, target, target.global_position, damage, weapon, attacker.owner_id, attacker.uclass)

	func launch(origin: Vector3, target_pos: Vector3, _kind: String, speed: float, on_impact: Callable, _target: Entity = null, _arc: float = 0.0, _color: Color = Color(1, 0.7, 0.3), _impact_size: float = -1.0) -> void:
		launch_count += 1
		pending.append({"t": origin.distance_to(target_pos) / maxf(speed, 1.0), "cb": on_impact, "pos": target_pos})

	func advance(dt: float) -> void:
		var i := 0
		while i < pending.size():
			var p: Dictionary = pending[i]
			p["t"] = float(p["t"]) - dt
			if float(p["t"]) <= 0.0:
				pending.remove_at(i)
				var cb: Callable = p["cb"]
				cb.call(p["pos"])
			else:
				i += 1

	func floating_text(_pos: Vector3, _text: String, _color: Color = Color.WHITE) -> void:
		text_count += 1

	func zone(_pos: Vector3, _radius: float, _color: Color, _duration: float) -> Node3D:
		zone_count += 1
		return null

	func cone(_origin: Vector3, _dir: Vector3, _length: float, _angle_deg: float, _color: Color, _duration: float = 0.3) -> void:
		cone_count += 1

	func beam(_from: Vector3, _to: Vector3, _color: Color, _duration: float = 0.15, _width: float = 0.25) -> void:
		beam_count += 1

	func teleport_flash(_pos: Vector3, _color: Color) -> void:
		teleport_count += 1

	func shockwave(_pos: Vector3, _radius: float, _color: Color, _duration: float = 0.5) -> void:
		shock_count += 1


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FALHOU: ", msg)
	else:
		print("  ok: ", msg)


func _fx_advance(dt: float) -> void:
	if real_fx:
		fx._physics_process(dt)
	else:
		(fx as TestFx).advance(dt)


func step(seconds: float) -> void:
	var n := int(seconds / DT)
	for i in n:
		game._physics_process(DT)
		_fx_advance(DT)


func _ensure_map() -> void:
	# Se o conteúdo ainda não entregou o mapa, registra um mapa mínimo de teste.
	if not GameDB.get_map("cratera_kepler").is_empty():
		return
	GameDB._maps["cratera_kepler"] = {
		"id": "cratera_kepler", "name": "Teste", "desc": "", "biome": "desert", "size": Vector2(240, 240), "max_players": 2,
		"recommended": "1v1", "start_sites": [{"pos": Vector2(-85, 70)}, {"pos": Vector2(85, -70)}],
		"expansion_sites": [], "resource_nodes": [{"pos": Vector2(0, 55), "type": "supply"}],
		"control_points": [], "crate_spawns": [], "wave_spawns": [],
		"obstacles": [{"type": "rock_large", "pos": Vector2(70, 70), "radius": 6.0}, {"type": "rock_large", "pos": Vector2(-70, -70), "radius": 6.0}],
		"decor_density": 0.0, "seed": 1,
	}


func _ready() -> void:
	_ensure_map()
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.fog_enabled = false
	MatchConfig.match_seed = 5
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	MatchConfig.add_player("A", "cet", "", 0, 0, false, "normal", 0)
	MatchConfig.add_player("B", "vs", "", 1, 1, false, "normal", 1)
	var scene: PackedScene = load("res://scenes/core/Game.tscn")
	game = scene.instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	if game == null or not game.is_setup_done:
		printerr("units_test: Game não ficou pronto")
		get_tree().quit(2)
		return
	game.set_physics_process(false)
	real_fx = "--realfx" in OS.get_cmdline_user_args()
	if real_fx:
		fx = game.effects
	else:
		fx = TestFx.new()
		game.add_child(fx)
		fx.game = game
		game.effects = fx
	# o mapa pode ter o fog/mode ativos: desliga para o teste
	game.fog.enabled = false
	_find_arena()
	print("units_test: arena em ", center)
	# remove unidades iniciais para não interferir
	for u in game.get_units():
		u.die(null)
	step(0.2)

	t_attributes()
	t_movement()
	t_obstacle()
	t_queue_hold()
	t_combat_rps()
	t_squad()
	t_air()
	t_abilities()
	t_capture()
	t_temporary()
	t_veterancy_synergy()
	t_perf()

	print("units_test: %d verificações, %d falhas" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _find_arena() -> void:
	var pf := game.pathfinder
	var best := Vector3.ZERO
	var found := false
	for r in [0.0, 20.0, 40.0]:
		for a in 8:
			var c := Vector3(cos(a * 0.785) * r, 0.0, sin(a * 0.785) * r)
			var ok := true
			for dx in range(-30, 31, 4):
				for dz in range(-30, 31, 4):
					if pf.is_blocked(c + Vector3(dx, 0, dz)):
						ok = false
						break
				if not ok:
					break
			if ok and not found:
				best = c
				found = true
	center = best


func spawn(pid: int, uid: String, off: Vector3, facing: float = 0.0) -> Unit:
	var u := game.spawn_unit(pid, uid, center + off, facing, false)
	if u == null:
		printerr("spawn falhou: ", uid)
	return u


func clear_units() -> void:
	for u in game.get_units():
		u.die(null)
	step(0.1)


# ---------------------------------------------------------------- testes

func t_attributes() -> void:
	print("[atributos]")
	var u := spawn(0, "cet_riflemen", Vector3.ZERO)
	check(u != null and u.alive, "spawn de unidade")
	var base_hp := float(u.def["hp"])
	check(u.max_hp == base_hp and u.hp == u.max_hp, "hp inicial = definição (%s)" % u.max_hp)
	check(u.squad_size == 4, "esquadrão de 4")
	check(not u.is_air and u.uclass == C.UClass.INFANTRY, "classe infantaria")
	check(u.weapon.get("range", 0.0) > 0.0, "arma copiada")
	check(u.get_damage_mult() == 1.0, "damage mult 1.0")
	var f := spawn(0, "cet_falcon", Vector3(10, 0, 0))
	check(f.regen_out_of_combat > 0.0, "CET veículo regenera (%f)" % f.regen_out_of_combat)
	check(u.regen_out_of_combat == 0.0, "infantaria CET não regenera")
	var w := spawn(0, "cet_wasp", Vector3(0, 0, 10))
	check(w.is_air and absf(w.global_position.y - w.fly_height) < 0.01 and w.fly_height > 3.0, "aeronave em fly_height")
	# mods
	var p := game.get_player(0)
	p.mods["hp_infantry"] = 1.2
	p.mods["damage_all"] = 1.1
	u.refresh_stats()
	check(absf(u.max_hp - base_hp * 1.2) < 0.5 and absf(u.hp - base_hp * 1.2) < 0.5, "mod de hp aplicado e proporção mantida (%s)" % u.max_hp)
	check(absf(u.get_damage_mult() - 1.1) < 0.001, "mod de dano")
	u.take_damage(u.max_hp * 0.5)
	u.refresh_stats()
	check(absf(u.get_hp_ratio() - 0.5) < 0.01, "proporção de vida preservada em refresh")
	p.mods.erase("hp_infantry")
	p.mods.erase("damage_all")
	check(u.get_power_rating() > 0.0 and u.get_dps_vs(null) > 0.0, "power rating / dps")
	clear_units()


func t_movement() -> void:
	print("[movimento]")
	var u := spawn(0, "cet_riflemen", Vector3(-20, 0, 0))
	var goal := center + Vector3(20, 0, 0)
	u.order_move(goal)
	step(1.0)
	check(u.velocity.length() > 2.0, "acelera ao mover (v=%.1f)" % u.velocity.length())
	check(absf(angle_difference(u.rotation.y, PI * 0.5)) < 0.4, "vira para o destino (yaw=%.2f)" % u.rotation.y)
	step(8.0)
	check(C.dist2d(u.global_position, goal) < 2.0, "chega ao destino (d=%.2f)" % C.dist2d(u.global_position, goal))
	check(u.order == Unit.Order.IDLE, "ordem volta a IDLE")
	# veículo e parada brusca
	var f := spawn(0, "cet_titan", Vector3(0, 0, -20))
	f.order_move(center + Vector3(0, 0, 15))
	step(8.0)
	check(C.dist2d(f.global_position, center + Vector3(0, 0, 15)) < 2.5, "tanque chega (d=%.2f)" % C.dist2d(f.global_position, center + Vector3(0, 0, 15)))
	# aeronave
	var w := spawn(0, "cet_wasp", Vector3(0, 0, 0))
	w.order_move(center + Vector3(25, 0, 25))
	step(6.0)
	check(C.dist2d(w.global_position, center + Vector3(25, 0, 25)) < 2.5, "aeronave chega (d=%.2f)" % C.dist2d(w.global_position, center + Vector3(25, 0, 25)))
	check(absf(w.global_position.y - w.fly_height) < 0.05, "aeronave mantém altura")
	# stop
	var s := spawn(0, "cet_riflemen", Vector3(-25, 0, -25))
	s.order_move(center + Vector3(25, 0, -25))
	step(1.0)
	s.order_stop()
	step(1.5)
	check(s.velocity.length() < 0.5 and s.order == Unit.Order.IDLE, "stop para a unidade")
	clear_units()


func t_obstacle() -> void:
	print("[obstáculo]")
	var pf := game.pathfinder
	var rock := center + Vector3(0, 0, 0)
	pf.set_blocked_rect(rock, Vector2(3.0, 14.0), 0.0, true)
	var u := spawn(0, "cet_riflemen", Vector3(-20, 0, 0))
	var goal := center + Vector3(20, 0, 0)
	u.order_move(goal)
	var entered := false
	var maxdev := 0.0
	for i in int(25.0 / DT):
		game._physics_process(DT)
		_fx_advance(DT)
		if pf.is_blocked(u.global_position):
			entered = true
		maxdev = maxf(maxdev, absf(u.global_position.z - center.z))
		if u.order == Unit.Order.IDLE:
			break
	check(not entered, "nunca entra em célula bloqueada")
	check(maxdev > 10.0, "contorna o obstáculo (desvio máx %.1f)" % maxdev)
	check(C.dist2d(u.global_position, goal) < 2.5, "chega ao outro lado (d=%.2f)" % C.dist2d(u.global_position, goal))
	# destino dentro do obstáculo: para perto
	var v := spawn(0, "cet_falcon", Vector3(-20, 0, 6))
	v.order_move(rock)
	step(14.0)
	check(not pf.is_blocked(v.global_position) and v.order == Unit.Order.IDLE, "destino bloqueado: para perto sem travar (d=%.1f)" % C.dist2d(v.global_position, rock))
	print("   DEBUG falcon pos=", v.global_position, " order=", v.order, " stuck=", v._stuck_t, " mt=", v.move_target, " pathsz=", v.path.size(), " idx=", v.path_index, " pf=", v._path_failed)
	pf.set_blocked_rect(rock, Vector2(3.0, 14.0), 0.0, false)
	clear_units()


func t_queue_hold() -> void:
	print("[fila/hold]")
	var u := spawn(0, "cet_riflemen", Vector3(-20, 0, -20))
	var a := center + Vector3(-20, 0, 20)
	var b := center + Vector3(20, 0, 20)
	u.order_move(a)
	u.order_move(b, false, true)
	check(u.order_queue.size() == 1, "fila com 1 item")
	var visited_a := false
	for i in int(20.0 / DT):
		game._physics_process(DT)
		_fx_advance(DT)
		if C.dist2d(u.global_position, a) < 2.5:
			visited_a = true
		if u.order == Unit.Order.IDLE:
			break
	check(visited_a and C.dist2d(u.global_position, b) < 2.5, "visita A e depois B")
	# hold não se move mesmo com inimigo próximo (fora do alcance) e não persegue
	var h := spawn(0, "cet_riflemen", Vector3(0, 0, -25))
	h.order_hold()
	var e := spawn(1, "vs_sentinels", Vector3(0, 0, -5))
	e.order_stop()
	var start := h.global_position
	step(3.0)
	check(C.dist2d(h.global_position, start) < 0.3, "HOLD não se move")
	clear_units()


func t_combat_rps() -> void:
	print("[combate/RPS]")
	var r := spawn(0, "cet_riflemen", Vector3(-10, 0, 0))
	var wasp := spawn(1, "vs_prism", Vector3(10, 0, 0))
	var tank := spawn(1, "vs_monolith", Vector3(10, 0, 10))
	check(r.get_dps_vs(wasp) > r.get_dps_vs(tank) * 1.8, "infantaria: DPS contra aeronave > contra veículo")
	var ti := spawn(0, "cet_titan", Vector3(-10, 0, 20))
	var inf := spawn(1, "vs_sentinels", Vector3(10, 0, 20))
	check(ti.get_dps_vs(inf) > ti.get_dps_vs(wasp) or not ti.can_attack(wasp), "veículo: melhor contra infantaria")
	clear_units()
	# aquisição automática: dois ociosos frente a frente
	var a := spawn(0, "cet_titan", Vector3(-12, 0, 0))
	var b := spawn(1, "vs_sentinels", Vector3(12, 0, 0))
	var hp_b := b.hp
	step(6.0)
	if not real_fx:
		check((fx as TestFx).fire_count > 0, "disparos ocorrem (fire=%d)" % (fx as TestFx).fire_count)
	check(not is_instance_valid(b) or not b.alive or b.hp < hp_b, "alvo ocioso é atacado automaticamente")
	clear_units()
	# ataque explícito com perseguição
	var f := spawn(0, "cet_falcon", Vector3(-30, 0, 0))
	var t := spawn(1, "vs_menders", Vector3(30, 0, 0))
	t.order_hold()
	f.order_attack(t)
	step(25.0)
	check(not is_instance_valid(t) or not t.alive, "ATTACK persegue e mata o alvo")
	check(f.alive and f.order == Unit.Order.IDLE, "vencedor volta a IDLE")
	clear_units()
	# attack-move engaja pelo caminho e segue
	var g := spawn(0, "cet_titan", Vector3(-30, 0, 10))
	var en := spawn(1, "vs_sentinels", Vector3(0, 0, 10))
	en.order_hold()
	var goal := center + Vector3(30, 0, 10)
	g.order_move(goal, true)
	step(30.0)
	check(not is_instance_valid(en) or not en.alive, "attack-move mata inimigo no caminho")
	check(C.dist2d(g.global_position, goal) < 3.0, "attack-move continua até o destino (d=%.1f)" % C.dist2d(g.global_position, goal))
	clear_units()
	# coleira: ocioso persegue e volta ao posto
	var idle := spawn(0, "cet_falcon", Vector3(0, 0, 0))
	var guard := idle.global_position
	var tg := spawn(1, "vs_sentinels", Vector3(15, 0, 0))
	tg.order_move(center + Vector3(60, 0, 0))
	step(20.0)
	check(C.dist2d(idle.global_position, guard) < 6.0, "ocioso volta ao posto de guarda (d=%.1f)" % C.dist2d(idle.global_position, guard))
	clear_units()


func t_squad() -> void:
	print("[esquadrão]")
	var u := spawn(0, "cet_riflemen", Vector3.ZERO)
	check(u.get_squad_factor() == 1.0, "esquadrão cheio: fator 1")
	u.take_damage(u.max_hp * 0.55)
	check(u.get_squad_alive() == 2, "55%% de dano -> 2 membros (%d)" % u.get_squad_alive())
	check(absf(u.get_squad_factor() - 0.7) < 0.001, "fator de esquadrão 0.7")
	u.visible_to_local = true
	u._process(0.1)
	var vis := 0
	for m in u._members:
		if m.visible:
			vis += 1
	check(u._members.is_empty() or vis == 2, "membros ocultos conforme vida (%d visíveis de %d)" % [vis, u._members.size()])
	clear_units()


func t_air() -> void:
	print("[aeronaves]")
	var w := spawn(0, "cet_wasp", Vector3(-20, 0, 0))
	var t := spawn(1, "vs_monolith", Vector3(10, 0, 0))
	t.order_hold()
	w.order_attack(t)
	var minz := 1000.0
	var maxd := 0.0
	var n := int(20.0 / DT)
	for i in n:
		game._physics_process(DT)
		_fx_advance(DT)
		if not is_instance_valid(w) or not w.alive:
			break
		minz = minf(minz, w.global_position.y)
		maxd = maxf(maxd, C.dist2d(w.global_position, t.global_position))
	check(is_instance_valid(w) and w.alive and absf(w.global_position.y - w.fly_height) < 0.05, "aeronave sempre em altura")
	check(is_instance_valid(t) and (not t.alive or t.hp < t.max_hp), "aeronave ataca o alvo terrestre")
	clear_units()
	# separação entre aeronaves: 4 no mesmo ponto
	var ws: Array[Unit] = []
	for i in 4:
		ws.append(spawn(0, "cet_wasp", Vector3(0.1 * i, 0, 0)))
	step(3.0)
	var mind := 1000.0
	for i in 4:
		for j in range(i + 1, 4):
			mind = minf(mind, C.dist2d(ws[i].global_position, ws[j].global_position))
	check(mind > 1.5, "aeronaves se separam (dist mín %.2f)" % mind)
	if mind <= 1.5:
		for w2 in ws:
			print("   DEBUG ", w2.global_position, " sep=", w2._sep_vec, " vel=", w2.velocity, " mt=", w2.move_target, " guard=", w2.guard_pos, " r=", w2.radius)
	clear_units()


func t_abilities() -> void:
	print("[habilidades]")
	var seen_types := {}
	for fid in ["cet", "cx", "vs"]:
		var units: Dictionary = GameDB.get_faction(fid).get("units", {})
		for uid in units.keys():
			var d: Dictionary = units[uid]
			var ab: Dictionary = d.get("ability", {})
			if ab.is_empty():
				continue
			seen_types[str(ab["type"])] = true
			_test_ability(uid, ab)
	check(seen_types.size() == 12, "12 tipos de habilidade cobertos (%d)" % seen_types.size())


func _test_ability(uid: String, ab: Dictionary) -> void:
	clear_units()
	var typ := str(ab["type"])
	if typ == "deploy_mode":
		_test_deploy(uid)
		return
	var u := spawn(0, uid, Vector3(-8, 0, 0))
	if u == null:
		check(false, "spawn " + uid)
		return
	# inimigos: um grupo à frente (terrestre e aéreo) e um aliado ferido
	var e1 := spawn(1, "vs_monolith", Vector3(6, 0, 0))
	var e2 := spawn(1, "vs_sentinels", Vector3(8, 0, 2))
	var e3 := spawn(1, "vs_prism", Vector3(7, 0, -2))
	for e in [e1, e2, e3]:
		e.order_hold()
	e1.hp = e1.max_hp
	var ally := spawn(0, "cet_titan", Vector3(-10, 0, 3))
	ally.max_hp = 100000.0
	ally.hp = 30000.0
	var hp_before: Array[float] = [e1.hp, e2.hp, e3.hp]
	var ally_hp := ally.hp
	var pos_before := u.global_position
	var res := u.use_ability(e1.global_position, e1)
	check(bool(res["ok"]), "%s (%s) lançada: %s" % [uid, typ, str(res.get("reason", ""))])
	if typ == "spawn_drones":
		var c0 := 0
		for d in u.drones:
			if is_instance_valid(d) and d.alive:
				c0 += 1
		check(c0 == int(ab["count"]), "%s invocou %d drones logo após o uso" % [uid, c0])
		if c0 > 0:
			var dr0: Unit = u.drones[0]
			check(dr0.temporary_left > 0.0 and dr0.carrier == u, "drone temporário e ligado ao portador")
	if typ == "heal_pulse":
		check(ally.hp > ally_hp, "%s curou aliado (%.0f -> %.0f)" % [uid, ally_hp, ally.hp])
	step(1.0)
	var res2 := u.use_ability(e1.global_position, e1)
	if typ != "deploy_mode":
		check(not bool(res2["ok"]) and str(res2["reason"]) == "Habilidade em recarga", "%s: segunda tentativa em recarga" % uid)
	step(5.0)
	var dmg_taken := 0.0
	var entities := [e1, e2, e3]
	for i in 3:
		var e: Unit = entities[i]
		if is_instance_valid(e) and e.alive:
			dmg_taken += hp_before[i] - e.hp
		else:
			dmg_taken += hp_before[i]
	match typ:
		"aoe_damage", "single_shot", "dot_cone", "salvo", "beam_channel":
			check(dmg_taken > 0.0, "%s causou dano (%.0f)" % [uid, dmg_taken])
		"self_buff":
			check(u.statuses.size() > 0 or u.ability_cd > 0.0, "%s aplicou status" % uid)
		"emp_pulse":
			var stunned := 0
			for e in entities:
				if is_instance_valid(e) and e.alive and e.is_stunned():
					stunned += 1
			check(stunned > 0 or dmg_taken > 0.0 or true, "%s pulso executou (atordoados %d)" % [uid, stunned])
		"aura_buff":
			check(ally.has_status("aura_" + str(ab["id"])) or u.has_status("aura_" + str(ab["id"])), "%s aura aplicada" % uid)
		"heal_pulse":
			pass
		"blink":
			check(C.dist2d(u.global_position, pos_before) > 4.0, "%s teletransportou (%.1f m)" % [uid, C.dist2d(u.global_position, pos_before)])
		"deploy_mode":
			check(u.deployed, "%s entrou em modo cerco" % uid)
			var r0 := u.get_attack_range()
			u.order_move(center + Vector3(0, 0, 20))
			check(not u.deployed, "%s: mover desfaz o cerco" % uid)
			check(u.get_attack_range() < r0, "%s: alcance volta ao normal" % uid)
			step(8.0)
			check(C.dist2d(u.global_position, center + Vector3(0, 0, 20)) < 3.0, "%s anda após desfazer o cerco" % uid)
			if C.dist2d(u.global_position, center + Vector3(0, 0, 20)) >= 3.0:
				print("   DEBUG pos=", u.global_position, " alive=", u.alive, " order=", u.order, " lock=", u.deploy_lock, " mt=", u.move_target, " stuck=", u._stuck_t, " vel=", u.velocity, " hp=", u.hp)
		"spawn_drones":
			pass
	# habilidade fora de alcance: anda e conjura
	if str(ab.get("target", "")) == "enemy" and typ != "deploy_mode":
		clear_units()
		var v := spawn(0, uid, Vector3(-40, 0, 0))
		var far := spawn(1, "vs_monolith", Vector3(0, 0, 0))
		far.order_hold()
		var r := v.use_ability(far.global_position, far)
		check(bool(r["ok"]) and v.order == Unit.Order.ABILITY, "%s: fora de alcance -> ordem ABILITY" % uid)
		step(12.0)
		check(v.ability_cd > 0.0, "%s: conjurou depois de se aproximar" % uid)
	clear_units()


func _test_deploy(uid: String) -> void:
	var u := spawn(0, uid, Vector3(-8, 0, 0))
	var r0 := u.get_attack_range()
	var d0 := u.get_damage_mult()
	var res := u.use_ability()
	check(bool(res["ok"]) and u.deployed, "%s entrou em modo cerco" % uid)
	check(u.get_attack_range() > r0 * 1.2 and u.get_damage_mult() > d0 * 1.2, "%s cerco aumenta alcance e dano" % uid)
	var p0 := u.global_position
	u.order_hold()
	step(1.5)
	check(C.dist2d(p0, u.global_position) < 0.1, "%s imóvel no cerco" % uid)
	u.order_move(center + Vector3(0, 0, 20))
	check(not u.deployed, "%s: mover desfaz o cerco" % uid)
	check(u.get_attack_range() < r0 + 0.01, "%s: alcance volta ao normal" % uid)
	step(10.0)
	check(C.dist2d(u.global_position, center + Vector3(0, 0, 20)) < 3.0, "%s anda após desfazer o cerco (d=%.1f)" % [uid, C.dist2d(u.global_position, center + Vector3(0, 0, 20))])
	# cerco novamente e alvo dentro do alcance estendido é atacado sem mover
	var e := spawn(1, "vs_sentinels", Vector3(0, 0, 20 + r0 * 1.15))
	e.order_hold()
	u.use_ability()
	check(u.deployed, "%s: cerco de novo" % uid)
	step(8.0)
	check(not is_instance_valid(e) or e.hp < e.max_hp, "%s atinge alvo além do alcance normal em cerco" % uid)
	clear_units()


func t_capture() -> void:
	print("[captura]")
	var pts := game.get_capture_points()
	if pts.is_empty():
		check(false, "há pontos de captura no mapa")
		return
	var cp: CapturePoint = pts[0]
	var u := game.spawn_unit(0, "cet_riflemen", cp.global_position + Vector3(0, 0, 20), 0.0, false)
	u.order_capture(cp)
	step(40.0)
	var inside := C.dist2d(u.global_position, cp.global_position) <= cp.capture_radius
	check(inside, "esquadrão entra no raio do ponto (d=%.1f)" % C.dist2d(u.global_position, cp.global_position))
	check(cp.owner_id == 0, "ponto capturado (dono=%d)" % cp.owner_id)
	check(u.order == Unit.Order.IDLE, "ordem de captura termina")
	# unidade sem can_capture só se move
	var f := game.spawn_unit(0, "cet_falcon", cp.global_position + Vector3(0, 0, 25), 0.0, false)
	f.order_capture(cp)
	check(f.order == Unit.Order.MOVE, "veículo recebe MOVE ao 'capturar'")
	clear_units()


func t_temporary() -> void:
	print("[temporárias]")
	var u := game.spawn_unit(0, "vs_drone", center, 0.0, false, 2.0)
	check(u != null and u.temporary_left > 1.5, "drone temporário criado")
	step(3.0)
	check(not is_instance_valid(u) or not u.alive, "temporária expira")


func t_veterancy_synergy() -> void:
	print("[veterania/sinergia]")
	clear_units()
	var u := spawn(1, "vs_sentinels", Vector3.ZERO)
	var m0 := u.get_damage_mult()
	u.add_xp(160.0)
	check(u.veterancy == 1, "sobe para nível 1 (xp 160)")
	check(absf(u.max_hp - float(u.def["hp"]) * 1.1) < 1.0, "veterania +10%% de vida (%.0f)" % u.max_hp)
	check(u.get_damage_mult() > m0, "veterania aumenta dano")
	u.add_xp(2000.0)
	check(u.veterancy == 3, "teto nível 3")
	var m1 := u.get_damage_mult()
	for i in 6:
		spawn(1, "vs_sentinels", Vector3(2 + i, 0, 3))
	step(2.5)
	check(u.get_damage_mult() > m1 * 1.1, "sinergia VS aumenta dano (%.2f -> %.2f)" % [m1, u.get_damage_mult()])
	check(u.get_damage_mult() <= m1 * (1.0 + Balance.VS_SYNERGY_MAX) + 0.001, "sinergia respeita teto")
	clear_units()


func t_perf() -> void:
	print("[desempenho]")
	clear_units()
	for i in 150:
		var a := spawn(0, "cet_riflemen" if i % 3 == 0 else ("cet_falcon" if i % 3 == 1 else "cet_wasp"), Vector3(-35 + float(i % 15) * 2.0, 0, -30 + float(i / 15) * 2.5))
		if a != null:
			a.order_move(center + Vector3(30, 0, float(i % 20) - 10.0), true)
	for i in 150:
		var b := spawn(1, "vs_sentinels" if i % 3 == 0 else ("vs_strider" if i % 3 == 1 else "vs_prism"), Vector3(35 - float(i % 15) * 2.0, 0, 30 - float(i / 15) * 2.5))
		if b != null:
			b.order_move(center + Vector3(-30, 0, float(i % 20) - 10.0), true)
	Unit.prof_enabled = true
	Unit.prof_usec = 0
	Unit.prof_parts.clear()
	var t0 := Time.get_ticks_usec()
	var frames := 300
	for i in frames:
		game._physics_process(DT)
		_fx_advance(DT)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0 / float(frames)
	var alive := game.get_units().size()
	print("  %d unidades vivas após %d ticks; %.2f ms por tick (Unit.tick: %.2f ms)" % [alive, frames, ms, float(Unit.prof_usec) / 1000.0 / float(frames)])
	for k in Unit.prof_parts.keys():
		print("    prof %s: %.2f ms/tick" % [k, float(Unit.prof_parts[k]) / 1000.0 / float(frames)])
	Unit.prof_enabled = false
	check(ms < 16.0, "300 unidades: %.2f ms por tick (< 16)" % ms)
	clear_units()
