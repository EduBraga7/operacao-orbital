extends Node
## Fumaça do core-game: instancia Game.tscn com MatchConfig de teste e roda alguns cenários sem erros.
## Rodar: godot --headless --path . --quit-after 3000 res://tests/core_game_smoke.tscn
## Se o mapa real ainda não existir (conteúdo pendente), injeta um mapa de teste em GameDB.

const SCENE := "res://scenes/core/Game.tscn"

var _fails: int = 0
var _checks: int = 0


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _eq(a: Variant, b: Variant, what: String) -> void:
	_checks += 1
	if a != b:
		_fails += 1
		printerr("FALHOU: %s (obtido=%s esperado=%s)" % [what, str(a), str(b)])


func _ready() -> void:
	_ensure_map("cratera_kepler", 2)
	_ensure_map("vale_thule", 4)
	await _scenario_1v1()
	await _scenario_2v2_domination()
	await _scenario_survival()
	await _scenario_human_local()
	await _scenario_battle()
	print("core_game_smoke: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _ensure_map(map_id: String, need_players: int) -> void:
	var cur: Dictionary = GameDB.get_map(map_id)
	if not cur.is_empty() and (cur.get("start_sites", []) as Array).size() >= need_players:
		return
	GameDB._maps[map_id] = {
		"id": map_id, "name": "Mapa de Teste", "desc": "", "biome": "desert", "size": Vector2(240, 240),
		"max_players": 4, "recommended": "1v1",
		"start_sites": [{"pos": Vector2(-85, 70)}, {"pos": Vector2(85, -70)}, {"pos": Vector2(85, 70)}, {"pos": Vector2(-85, -70)}],
		"expansion_sites": [{"pos": Vector2(0, 90)}, {"pos": Vector2(0, -90)}],
		"resource_nodes": [{"pos": Vector2(-40, 0), "type": "supply"}, {"pos": Vector2(40, 0), "type": "energy"}],
		"control_points": [{"pos": Vector2(0, 0), "name": "Alfa"}],
		"crate_spawns": [Vector2(20, 20)], "wave_spawns": [Vector2(0, 110)], "obstacles": [],
		"decor_density": 0.2, "seed": 7,
	}


func _config(fids: Array, teams: Array, ai_all: bool = true) -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler" if fids.size() <= 2 else "vale_thule"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.is_test = true
	MatchConfig.spectator = ai_all
	MatchConfig.match_seed = 5
	for i in fids.size():
		MatchConfig.add_player("P%d" % i, str(fids[i]), "", int(teams[i]), i, ai_all or i > 0, "normal", i)
	MatchConfig.local_player_id = 0


func _start() -> Game:
	var scene: PackedScene = load(SCENE)
	_ok(scene != null, "Game.tscn carrega")
	var g: Game = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 120:
		await get_tree().physics_frame
		guard += 1
	_ok(g.is_setup_done, "setup_match concluiu")
	return g


func _stop(g: Game) -> void:
	g.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(Game.current == null, "Game.current limpo após sair")
	_eq(Engine.time_scale, 1.0, "time_scale restaurado")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _scenario_1v1() -> void:
	_config(["cet", "cx"], [0, 1])
	var g := await _start()
	_eq(Game.current, g, "Game.current definido")
	_ok(g.map != null and g.effects != null and g.fog != null and g.powers != null and g.mode != null, "sistemas ligados")
	_ok(g.controller != null and g.hud != null and g.camera_rig != null, "controller/hud/camera ligados")
	_ok(g.units_root != null and g.buildings_root != null and g.neutral_root != null, "raízes de entidades")
	_eq(g.players.size(), 2, "2 jogadores")
	_eq(g.ai_directors.size(), 2, "1 AIDirector por IA")
	_ok(g.get_local_player() == g.players[0], "espectador: jogador local = 0")
	_ok(not g.players[0].is_local and not g.players[1].is_local, "espectador: ninguém is_local")
	var sites: Array = g.map_def.get("start_sites", [])
	for p in g.players:
		var hub := g.get_main_hub(p.id)
		_ok(hub != null, "P%d tem base principal" % p.id)
		if hub != null:
			var sp: Vector2 = (sites[p.start_index] as Dictionary)["pos"]
			_ok(C.dist2d(hub.global_position, C.v3(sp)) < 0.5, "base no local de partida")
			_ok(is_equal_approx(hub.facing, p.start_facing), "base voltada ao centro")
			var to_c := Vector3.ZERO - hub.global_position
			_ok(absf(angle_difference(hub.facing, C.yaw_to(to_c))) < 0.05, "facing = direção ao centro")
		var res: Dictionary = Balance.START_RES["normal"]
		_ok(p.supplies >= float(res["sup"]) - 0.01, "recursos iniciais aplicados")
		_ok(p.pop_cap > 0, "pop_cap calculado (%d)" % p.pop_cap)
		_ok(p.supply_rate > 0.0, "renda calculada (%.2f)" % p.supply_rate)
		var units := g.get_units(p.id)
		_eq(units.size(), p.faction.get("start_units", []).size(), "unidades iniciais")
		var pop := 0
		for u in units:
			pop += int(u.get_meta("pop", 0))
		_eq(p.pop, pop, "pop das unidades iniciais reservada")
	_ok(g.get_capture_points().size() >= 2, "pontos de recurso criados")
	var has_control := false
	for cp in g.get_capture_points():
		if cp.point_type == "control":
			has_control = true
	_ok(not has_control, "sem pontos de controle fora de Dominação")
	_eq(g.get_expansion_sites().size(), (g.map_def.get("expansion_sites", []) as Array).size(), "locais de expansão")
	await _frames(300)
	_ok(g.elapsed > 4.0, "tempo avança (%.1f)" % g.elapsed)
	_ok(not g.is_over, "partida em andamento")
	_ok(g.players[0].supplies > float(Balance.START_RES["normal"]["sup"]) - 0.01 or g.players[0].supplies >= 0.0, "economia coerente")
	# consultas básicas com entidades reais
	var u0 := g.get_units(0)
	if not u0.is_empty():
		var near := g.query_radius(u0[0].global_position, 5.0)
		_ok(near.has(u0[0]), "query_radius acha a própria unidade")
	# defeat + end
	var ended := [false]
	g.match_over.connect(func(_t: int) -> void: ended[0] = true)
	g.defeat_player(1)
	_ok(not g.players[1].alive, "defeat_player")
	_eq(g.get_units(1).size() + g.get_structures(1).size(), 0, "entidades do derrotado destruídas")
	g.end_match(0)
	_ok(ended[0] and g.is_over, "end_match")
	await _frames(5)
	await _stop(g)


func _scenario_2v2_domination() -> void:
	_config(["cet", "cx", "vs", "cet"], [0, 1, 0, 1])
	MatchConfig.mode_id = "domination"
	var g := await _start()
	_eq(g.players.size(), 4, "4 jogadores")
	var has_control := false
	for cp in g.get_capture_points():
		if cp.point_type == "control":
			has_control = true
	_ok(has_control, "Dominação cria pontos de controle")
	# aliados em locais vizinhos
	var d_ally := g.players[0].start_pos.distance_to(g.players[2].start_pos)
	var d_enemy := g.players[0].start_pos.distance_to(g.players[1].start_pos)
	var d_enemy2 := g.players[0].start_pos.distance_to(g.players[3].start_pos)
	_ok(d_ally < maxf(d_enemy, d_enemy2), "2v2: aliados mais próximos que o inimigo mais distante")
	var seen := {}
	for p in g.players:
		_ok(not seen.has(p.start_index), "locais de partida distintos")
		seen[p.start_index] = true
	await _frames(120)
	await _stop(g)


func _scenario_survival() -> void:
	_config(["cet", "cx"], [0, 0], false)
	MatchConfig.spectator = false
	MatchConfig.mode_id = "survival"
	var g := await _start()
	_eq(g.players.size(), 3, "Resistência: jogador-horda extra")
	var horde: PlayerState = g.players[2]
	_eq(horde.team, C.HORDE_TEAM, "horda: equipe da horda")
	_eq(horde.player_name, "Horda", "horda: nome")
	_ok(horde.is_ai, "horda: is_ai")
	_ok(g.get_main_hub(horde.id) == null, "horda sem base")
	_eq(g.ai_directors.size(), 1, "horda sem AIDirector (só a IA aliada)")
	_ok(horde.faction_id != "cet", "horda não usa a facção do humano (%s)" % horde.faction_id)
	g.defeat_player(horde.id)
	_ok(horde.alive, "horda nunca é derrotada")
	_ok(g.are_enemies(0, horde.id) and not g.are_enemies(0, 1), "horda é inimiga; aliados não")
	await _frames(60)
	await _stop(g)


func _scenario_human_local() -> void:
	_config(["cet", "cx"], [0, 1], false)
	MatchConfig.spectator = false
	MatchConfig.is_test = true
	var g := await _start()
	_ok(g.players[0].is_local, "humano é local")
	_ok(not g.players[1].is_local, "IA não é local")
	_eq(g.ai_directors.size(), 1, "IA só para o jogador IA")
	_eq(g.get_local_player(), g.players[0], "get_local_player")
	await _frames(30)
	await _test_base_commands(g)
	_test_unit_orders(g)
	await _frames(240)
	await _test_unit_orders_followup(g)
	await _stop(g)


var _order_goal: Vector3 = Vector3.ZERO
var _start_dists: float = 0.0


func _test_unit_orders(g: Game) -> void:
	var us: Array = g.get_units(0)
	_ok(us.size() >= 2, "humano tem unidades iniciais")
	if us.size() < 2:
		return
	var hub := g.get_main_hub(0)
	var fwd := Vector3(sin(hub.facing), 0.0, cos(hub.facing))
	_order_goal = C.flat(us[0].global_position) + fwd * 40.0
	_start_dists = 0.0
	for u in us:
		_start_dists += C.dist2d(u.global_position, _order_goal)
	Commands.move(g, us, _order_goal)
	var targets: Array[Vector3] = []
	for u in us:
		_ok(u.order == Unit.Order.MOVE, "move: ordem MOVE")
		targets.append(u._goal)
	for i in targets.size():
		for j in range(i + 1, targets.size()):
			_ok(C.dist2d(targets[i], targets[j]) >= 2.0, "formação: destinos distintos (%.1f m)" % C.dist2d(targets[i], targets[j]))
	var cx := Vector3.ZERO
	for t in targets:
		cx += t
	cx /= float(targets.size())
	_ok(C.dist2d(cx, _order_goal) < 8.0, "formação centrada no destino")


func _test_unit_orders_followup(g: Game) -> void:
	var us: Array = g.get_units(0)
	var d := 0.0
	for u in us:
		d += C.dist2d(u.global_position, _order_goal)
	_ok(d < _start_dists - 5.0, "unidades se aproximaram do destino (%.1f -> %.1f)" % [_start_dists, d])
	Commands.hold(g, us)
	for u in us:
		_eq(u.order, Unit.Order.HOLD, "hold")
	Commands.stop(g, us)
	for u in us:
		_eq(u.order, Unit.Order.IDLE, "stop")
	var enemy_hub := g.get_main_hub(1)
	Commands.attack(g, us, enemy_hub)
	for u in us:
		_ok(u.order == Unit.Order.ATTACK or u.order == Unit.Order.MOVE, "attack em estrutura inimiga")
	Commands.attack(g, us, us[0])
	for u in us:
		_ok(u.order != Unit.Order.ATTACK, "attack em aliado vira deslocamento")
	var pts := g.get_capture_points()
	if not pts.is_empty():
		Commands.capture(g, us, pts[0])
		var any_capture := false
		for u in us:
			if u.can_capture:
				any_capture = true
				_eq(u.order, Unit.Order.CAPTURE, "capture: capturadores")
			else:
				_ok(u.order == Unit.Order.MOVE, "capture: demais apenas se movem")
		_ok(any_capture, "há capturadores entre as unidades iniciais")
	var r := Commands.ability(g, us, Vector3.INF)
	_ok(r.has("ok") and r.has("reason") and r.has("count"), "ability devolve ok/reason/count")
	var r2 := Commands.ability(g, us, C.flat(enemy_hub.global_position))
	_ok(r2.has("count"), "ability com alvo")
	Commands.move(g, us, Vector3(99999, 0, 99999))
	for u in us:
		_ok(u._goal.x < 200.0, "move: destino limitado ao mapa")
	Commands.stop(g, us)
	# expansão: exige unidade perto; com inimigos ao redor falha
	var sites := g.get_expansion_sites()
	if not sites.is_empty():
		var rr := Commands.build_expansion(g, 0, sites[0])
		_ok(not rr["ok"] and str(rr["reason"]) != "", "expansão sem unidade próxima falha: " + str(rr["reason"]))
		g.players[0].supplies = 5000.0
		var u0: Unit = us[0]
		u0.global_position = sites[0].global_position + Vector3(5, 0, 0)
		g.spatial.rebuild(g.entities)
		var rr2 := Commands.build_expansion(g, 0, sites[0])
		_ok(rr2["ok"], "expansão com unidade perto: " + str(rr2["reason"]))
		if rr2["ok"]:
			_eq(g.get_hubs(0).size(), 2, "expansão criada")
			_ok(not sites[0].is_free(), "local de expansão ocupado")
			_eq(Commands.build_expansion(g, 0, sites[0])["reason"], "Local já ocupado", "expansão repetida")


func _test_base_commands(g: Game) -> void:
	var p := g.players[0]
	var hub := g.get_main_hub(0)
	p.supplies = 5000.0
	p.energy = 5000.0
	var free := hub.get_free_slots()
	_ok(free.size() >= 2, "base com slots livres (%d)" % free.size())
	if free.size() < 2:
		return
	var s0 := p.supplies
	var bdef: Dictionary = p.faction["buildings"]["barracks"]
	var r := Commands.build(g, 0, free[0], "barracks")
	_ok(r["ok"], "build real: " + str(r["reason"]))
	_ok(not free[0].is_empty(), "slot ocupado após build")
	_ok(is_equal_approx(s0 - p.supplies, float(p.get_cost(bdef["cost"], "building")["sup"])), "build cobra o custo")
	var b: Building = free[0].building
	_ok(not b.is_ready(), "prédio nasce em construção")
	_eq(Commands.build(g, 0, free[0], "supply")["reason"], "Slot ocupado", "build em slot ocupado")
	_eq(Commands.train(g, 0, b, "cet_riflemen")["reason"], "Prédio ainda em construção", "train durante construção")
	# prédio instantâneo + treino
	var b2 := g.create_building(0, free[1], "barracks", true)
	_ok(b2 != null and b2.is_ready(), "create_building instantâneo")
	var pop0 := p.pop
	var sup0 := p.supplies
	r = Commands.train(g, 0, b2, "cet_riflemen")
	_ok(r["ok"], "train real: " + str(r["reason"]))
	_eq(p.pop, pop0 + 3, "pop reservada ao enfileirar")
	_ok(p.supplies < sup0, "treino cobrou suprimentos")
	b2.queue[0]["time_left"] = 0.05
	var units_before := g.get_units(0).size()
	await _frames(20)
	_eq(g.get_units(0).size(), units_before + 1, "unidade produzida")
	_eq(p.pop, pop0 + 3, "pop mantida após produzir")
	var produced: Unit = g.get_units(0).back()
	_eq(int(produced.get_meta("pop", 0)), 3, "unidade produzida carrega a pop")
	produced.die(null)
	_eq(p.pop, pop0, "pop liberada quando a unidade morre")
	# cancelar devolve tudo
	var sup1 := p.supplies
	Commands.train(g, 0, b2, "cet_riflemen")
	Commands.cancel_train(g, 0, b2, 0)
	_ok(is_equal_approx(p.supplies, sup1), "cancel_train reembolsa")
	_eq(p.pop, pop0, "cancel_train libera pop")
	# torreta
	var ts: TurretSlot = hub.turret_slots[0]
	r = Commands.build_turret(g, 0, ts, "turret")
	_ok(r["ok"], "build_turret: " + str(r["reason"]))
	_eq(Commands.build_turret(g, 0, ts, "turret")["reason"], "Slot ocupado", "torreta em slot ocupado")
	# reciclagem
	var sup2 := p.supplies
	var inv_sup := int(b.invested["sup"])
	r = Commands.recycle(g, 0, b)
	_ok(r["ok"], "recycle real")
	_ok(is_equal_approx(p.supplies - sup2, floor(inv_sup * Balance.RECYCLE_REFUND)), "recycle devolve metade")
	await _frames(3)
	_ok(free[0].is_empty(), "slot liberado após reciclar")
	_eq(int(p.stats["buildings_lost"]), 0, "reciclar não conta perda")
	# base: melhoria de nível e LP
	r = Commands.upgrade_hub(g, 0, hub)
	_ok(r["ok"], "upgrade_hub: " + str(r["reason"]))
	_ok(hub.upgrading, "base entrou em melhoria")
	_eq(Commands.upgrade_hub(g, 0, hub)["reason"], "Melhoria em andamento", "upgrade_hub repetido")
	var lp0 := p.leader_points
	hub.upgrading = false
	hub.level = 2
	EventBus.building_upgraded.emit(hub, 2)
	_eq(p.leader_points, lp0 + Balance.LP_HUB_LEVEL_BONUS, "LP ao subir a base principal")
	_eq(p.get_tech_level(), 2, "nível tecnológico 2")
	_eq(p.pop_cap, int(g.get_main_hub(0).get_pop_contribution()), "pop cap atualizado")


## Batalha real no centro: confere mortes, abates, pop e estatísticas.
func _scenario_battle() -> void:
	_config(["cet", "vs"], [0, 1])
	var g := await _start()
	var pa := g.players[0]
	var pb := g.players[1]
	for u in g.get_units(-2):
		u.die(null)
	pa.pop = 0
	pb.pop = 0
	await _frames(2)
	var lost_before := int(pa.stats["units_lost"]) + int(pb.stats["units_lost"])
	for i in 8:
		var ua := g.spawn_unit(0, "cet_riflemen", Vector3(-6, 0, float(i) * 3.0 - 12.0), PI * 0.5, false)
		var ub := g.spawn_unit(1, "vs_sentinels", Vector3(6, 0, float(i) * 3.0 - 12.0), -PI * 0.5, false)
		_ok(ua != null and ub != null, "spawn_unit de combate")
		if ua != null:
			ua.set_meta("pop", int(ua.def["pop"]))
			pa.pop += int(ua.def["pop"])
		if ub != null:
			ub.set_meta("pop", int(ub.def["pop"]))
			pb.pop += int(ub.def["pop"])
	var drone := g.spawn_unit(1, "vs_drone", Vector3(0, 0, 0), 0.0, false, 3.0)
	_ok(drone != null and drone.temporary_left > 0.0, "unidade temporária")
	for i in 20:
		await _frames(60)
		if g.get_units(0).size() == 0 or g.get_units(1).size() <= 1:
			break
	var lost := int(pa.stats["units_lost"]) + int(pb.stats["units_lost"]) - lost_before
	_ok(lost > 0, "houve baixas na batalha (%d)" % lost)
	_ok(int(pa.stats["kills"]) + int(pb.stats["kills"]) > 0, "abates contabilizados")
	_ok(float(pa.stats["damage_dealt"]) + float(pb.stats["damage_dealt"]) > 0.0, "dano contabilizado")
	for p in [pa, pb]:
		var pop := 0
		for u in g.get_units(p.id):
			pop += int(u.get_meta("pop", 0))
		_eq(p.pop, pop, "pop de P%d consistente com unidades vivas" % p.id)
	# temporária expirou sem contar perda
	await _frames(240)
	_ok(not is_instance_valid(drone) or not drone.alive, "temporária expirou")
	await _stop(g)
