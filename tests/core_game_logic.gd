extends Node
## Testes de lógica do core-game: PlayerState (economia/custos/LP/melhorias), registro/consultas do Game e
## validações de Commands, usando objetos montados à mão (não depende de Unit/HUD/etc. completos).
## Rodar: godot --headless --path . --quit-after 600 res://tests/core_game_logic.tscn

var _fails: int = 0
var _checks: int = 0
var _root: Node3D = null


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
	_root = Node3D.new()
	add_child(_root)
	MatchConfig.reset_default()
	MatchConfig.is_test = true
	_test_player_state()
	_test_registry_queries()
	_test_commands()
	print("core_game_logic: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


## Game sem cena (fora da árvore), só com os índices de registro.
func _make_game() -> Game:
	var g := Game.new()
	g.spatial = SpatialGrid.new()
	g.pathfinder = Pathfinder.new()
	g.pathfinder.setup(Vector2(240, 240))
	g.units_root = Node3D.new()
	_root.add_child(g.units_root)
	g.buildings_root = Node3D.new()
	_root.add_child(g.buildings_root)
	g.neutral_root = Node3D.new()
	_root.add_child(g.neutral_root)
	return g


func _make_player(g: Game, pid: int, faction: String, team: int, cmd: String = "") -> PlayerState:
	var p := PlayerState.new()
	_root.add_child(p)
	p.setup(g, {"id": pid, "name": "P%d" % pid, "faction": faction, "commander": cmd, "team": team,
		"color_idx": pid, "is_ai": false, "ai_difficulty": "normal", "start_index": pid})
	g.players.append(p)
	return p


func _add_unit(g: Game, pid: int, pos: Vector3, r: float = 1.0, air: bool = false) -> Unit:
	var u := Unit.new()
	u.owner_id = pid
	u.team = g.players[pid].team
	u.radius = r
	u.is_air = air
	u.kind = C.Kind.UNIT
	u.game = g
	u.value = 100.0
	_root.add_child(u)
	u.global_position = pos
	g.register_entity(u)
	return u


# ------------------------------------------------------------------ PlayerState

func _test_player_state() -> void:
	var g := _make_game()
	var p := _make_player(g, 0, "cet", 0, "cet_duarte")
	var res: Dictionary = Balance.START_RES["normal"]
	_eq(p.supplies, float(res["sup"]), "recursos iniciais (sup)")
	_eq(p.energy, float(res["ene"]), "recursos iniciais (ene)")
	_eq(p.leader_points, Balance.LP_START, "LP inicial")
	_ok(is_equal_approx(p.get_mod("build_speed", "building"), 1.2), "passivo do comandante (build_speed_all 1.2)")
	_eq(p.color, C.player_color(0), "cor do jogador")
	# acessibilidade
	_eq(p.afford_reason({"sup": 99999, "ene": 0}), "Suprimentos insuficientes", "motivo: suprimentos")
	_eq(p.afford_reason({"sup": 0, "ene": 99999}), "Energia insuficiente", "motivo: energia")
	p.pop = p.pop_cap
	_eq(p.afford_reason({"sup": 10, "ene": 0}, 3), "População máxima atingida", "motivo: população")
	p.pop = 0
	_ok(p.can_afford({"sup": 100, "ene": 50}, 3), "pode pagar")
	_ok(p.spend({"sup": 100, "ene": 50}, 3), "spend")
	_eq(p.supplies, float(res["sup"]) - 100.0, "sup após spend")
	_eq(p.pop, 3, "pop após spend")
	_ok(not p.spend({"sup": 99999, "ene": 0}), "spend sem fundos falha")
	_eq(p.supplies, float(res["sup"]) - 100.0, "spend falho não altera")
	p.refund({"sup": 100, "ene": 50}, 3, 1.0)
	_eq(p.supplies, float(res["sup"]), "refund total")
	_eq(p.pop, 0, "refund libera pop")
	p.refund({"sup": 100, "ene": 0}, 0, 0.5)
	_eq(p.supplies, float(res["sup"]) + 50.0, "refund parcial")
	p.add_resources(10.0, 5.0, true)
	_eq(float(p.stats["supplies_gathered"]), 10.0, "add_resources conta coletado")
	p.add_resources(10.0, 0.0, false)
	_eq(float(p.stats["supplies_gathered"]), 10.0, "add_resources sem contar")
	# custos e mods
	p.mods["cost_infantry"] = 0.8
	p.mods["cost_all"] = 0.5
	var c := p.get_cost({"sup": 100, "ene": 25}, "infantry")
	_eq(int(c["sup"]), 40, "get_cost multiplicativo (classe x all)")
	_eq(int(c["ene"]), 10, "get_cost ene")
	_eq(int(p.get_cost({"sup": 100, "ene": 0}, "vehicle")["sup"]), 50, "get_cost só 'all'")
	p.mods.clear()
	_eq(p.get_mod("hp", "infantry"), 1.0, "get_mod ausente = 1")
	# melhorias
	var got := [""]
	var cb := func(pid: int, uid: String) -> void: got[0] = "%d:%s" % [pid, uid]
	EventBus.research_completed.connect(cb)
	p.researching["cet_up_veh_plating"] = true
	p.apply_upgrade("cet_up_veh_plating", GameDB.get_upgrade("cet", "cet_up_veh_plating"))
	EventBus.research_completed.disconnect(cb)
	_eq(got[0], "0:cet_up_veh_plating", "sinal research_completed")
	_ok(p.has_upgrade("cet_up_veh_plating"), "has_upgrade")
	_ok(not p.researching.has("cet_up_veh_plating"), "researching apagado")
	_ok(is_equal_approx(p.get_mod("hp", "vehicle"), 1.15), "mod hp veículo")
	_ok(is_equal_approx(p.get_mod("armor_add", "vehicle"), 0.05), "armor_add aditivo")
	p.apply_upgrade("cet_up_nanoplating", GameDB.get_upgrade("cet", "cet_up_nanoplating"))
	_ok(is_equal_approx(p.get_mod("armor_add", "vehicle"), 0.11), "armor_add soma classe + all")
	# LP
	var lp0 := p.leader_points
	p.add_kill_value(Balance.LP_PER_KILL_VALUE * 2.0 + 10.0)
	_eq(p.leader_points, lp0 + 2, "LP por abates")
	p.add_kill_value(Balance.LP_PER_KILL_VALUE * 0.5)
	_eq(p.leader_points, lp0 + 2, "LP fracionário ainda não")
	p.add_kill_value(Balance.LP_PER_KILL_VALUE * 0.5)
	_eq(p.leader_points, lp0 + 3, "LP fracionário completa")
	var lp1 := p.leader_points
	for i in int(Balance.LP_TIME_INTERVAL) + 1:
		p.tick(1.0)
	_eq(p.leader_points, lp1 + 1, "LP por tempo")
	# base: renda, pop e nível tecnológico
	_eq(p.get_tech_level(), 0, "sem bases: nível 0")
	var hub := BaseHub.new()
	hub.hub_def = GameDB.get_hub("cet")
	hub.owner_id = 0
	hub.team = 0
	hub.is_main = true
	hub.level = 1
	hub.kind = C.Kind.HUB
	hub.radius = 7.0
	_root.add_child(hub)
	g.register_entity(hub)
	_eq(g.get_main_hub(0), hub, "get_main_hub")
	_eq(p.get_tech_level(), 1, "nível tecnológico = nível da base principal")
	p.recompute_income()
	var base_inc: Dictionary = hub.get_income()
	_ok(is_equal_approx(p.supply_rate, float(base_inc["sup"])), "renda de suprimentos da base")
	_ok(is_equal_approx(p.energy_rate, float(base_inc["ene"])), "renda de energia da base")
	p.recompute_pop_cap()
	_eq(p.pop_cap, 40, "pop cap nível 1")
	hub.level = 2
	p.recompute_pop_cap()
	_eq(p.pop_cap, 60, "pop cap nível 2")
	_eq(p.get_tech_level(), 2, "nível tecnológico 2")
	p.apply_upgrade("cet_up_logistics", GameDB.get_upgrade("cet", "cet_up_logistics"))
	p.recompute_income()
	var inc2: Dictionary = hub.get_income()
	_ok(is_equal_approx(p.supply_rate, float(inc2["sup"]) * 1.15), "mod income_sup")
	p.income_mult = 2.0
	p.recompute_income()
	_ok(is_equal_approx(p.supply_rate, float(inc2["sup"]) * 1.15 * 2.0), "income_mult")
	var s0 := p.supplies
	p.tick(2.0)
	_ok(is_equal_approx(p.supplies - s0, p.supply_rate * 2.0), "tick aplica renda")
	g.free()


# ------------------------------------------------------------------ registro e consultas

func _test_registry_queries() -> void:
	var g := _make_game()
	_make_player(g, 0, "cet", 0)
	_make_player(g, 1, "cx", 1)
	_make_player(g, 2, "vs", 0)
	_ok(g.are_enemies(0, 1), "inimigos")
	_ok(not g.are_enemies(0, 2), "aliados não são inimigos")
	_ok(g.are_allies(0, 2), "aliados")
	_ok(not g.are_enemies(0, -1) and not g.are_allies(0, -1), "neutro não é inimigo nem aliado")
	_ok(not g.are_enemies(0, 99), "pid inválido")
	_eq(g.get_alive_teams().size(), 2, "equipes vivas")
	var a := _add_unit(g, 0, Vector3(0, 0, 0))
	var b := _add_unit(g, 1, Vector3(10, 0, 0))
	var c := _add_unit(g, 1, Vector3(30, 0, 0))
	var d := _add_unit(g, 2, Vector3(3, 0, 0))
	var f := _add_unit(g, 1, Vector3(5, 0, 0), 1.0, true)
	_ok(a.entity_id > 0 and a.entity_id != b.entity_id, "entity_id únicos")
	_eq(g.get_units(-2).size(), 5, "get_units(todos)")
	_eq(g.get_units(1).size(), 3, "get_units(pid)")
	_eq(g.get_units(7).size(), 0, "get_units(pid inexistente)")
	var cp := g.get_units(1)
	cp.clear()
	_eq(g.get_units(1).size(), 3, "get_units devolve cópia")
	_eq(g.entities.size(), 5, "entities")
	# query_radius usa distância até a borda
	var q := g.query_radius(Vector3(0, 0, 0), 4.5)
	_ok(q.has(a) and q.has(d) and not q.has(b), "query_radius")
	q = g.query_radius(Vector3(13.2, 0, 0), 2.0)  # b em x=10 tem raio 1: borda a 2.2 -> fora; com raio 2.3 dentro
	_ok(not q.has(b), "query_radius exclui além da borda")
	q = g.query_radius(Vector3(12.9, 0, 0), 2.0)
	_ok(q.has(b), "query_radius inclui pela borda (raio do alvo)")
	# find_nearest_enemy (sem névoa)
	_eq(g.find_nearest_enemy(0, Vector3.ZERO, 50.0), f, "inimigo mais próximo (aéreo a 5 m)")
	_eq(g.find_nearest_enemy(0, Vector3.ZERO, 50.0, false, true), b, "sem acertar ar")
	_eq(g.find_nearest_enemy(0, Vector3.ZERO, 50.0, true, false), f, "só ar")
	_eq(g.find_nearest_enemy(0, Vector3.ZERO, 3.0), null, "fora do alcance")
	_eq(g.find_nearest_enemy(1, Vector3.ZERO, 50.0), a, "aliado (equipe 0) não é alvo da equipe 0, mas é da 1")
	f.targetable = false
	_eq(g.find_nearest_enemy(0, Vector3.ZERO, 50.0), b, "não-targetable ignorado")
	f.targetable = true
	var en := g.enemies_in_radius(0, Vector3.ZERO, 12.0)
	_eq(en.size(), 2, "enemies_in_radius")
	var al := g.allies_in_radius(0, Vector3.ZERO, 12.0)
	_ok(al.has(a) and al.has(d) and al.size() == 2, "allies_in_radius inclui próprios e aliados")
	# morte: liberação de pop, perdas, abates, reciclagem VS
	var p0 := g.players[0]
	var p1 := g.players[1]
	p1.pop = 6
	b.set_meta("pop", 3)
	var kills0 := int(p0.stats["kills"])
	var vp0 := p0.lp_progress
	var lp_before := p0.leader_points
	g.on_entity_died(b, a)
	_eq(p1.pop, 3, "pop liberada na morte")
	_eq(int(p1.stats["units_lost"]), 1, "units_lost")
	_eq(int(p0.stats["kills"]), kills0 + 1, "kills do matador")
	_ok(not g.entities.has(b), "unregister na morte")
	_eq(g.get_units(1).size(), 2, "índice por jogador atualizado")
	_ok(p0.lp_progress > vp0 or p0.leader_points > lp_before, "LP por valor abatido")
	# unidade temporária: sem perdas nem pop
	c.set_meta("pop", 5)
	p1.pop = 5
	c.set_meta("temporary", true)
	g.on_entity_died(c, a)
	_eq(int(p1.stats["units_lost"]), 1, "temporária não conta perda")
	_eq(p1.pop, 5, "temporária não libera pop")
	# alerta "sob ataque" com limite de taxa
	var alerts := [0]
	var cb := func(pid: int, _t: String, kind: String, _pos: Vector3) -> void:
		if pid == 0 and kind == "alert":
			alerts[0] += 1
	EventBus.notify.connect(cb)
	p0.is_ai = false
	g.on_entity_damaged(a, f, 5.0)
	g.on_entity_damaged(a, f, 5.0)
	_eq(alerts[0], 1, "alerta limitado por cooldown")
	g.elapsed += Balance.UNDER_ATTACK_ALERT_COOLDOWN + 1.0
	g.on_entity_damaged(a, f, 5.0)
	_eq(alerts[0], 2, "alerta após cooldown")
	EventBus.notify.disconnect(cb)
	_ok(float(g.players[1].stats["damage_dealt"]) >= 15.0, "damage_dealt do atacante")
	# derrota e fim
	var defeated := [-1]
	var cb2 := func(pid: int) -> void: defeated[0] = pid
	EventBus.player_defeated.connect(cb2)
	g.defeat_player(1)
	EventBus.player_defeated.disconnect(cb2)
	_ok(not g.players[1].alive, "defeat_player marca morto")
	_eq(defeated[0], 1, "sinal player_defeated")
	_eq(g.get_units(1).size(), 0, "defeat_player destrói entidades")
	_eq(g.get_alive_teams().size(), 1, "equipes vivas após derrota")
	var res := [{}]
	var cb3 := func(_wt: int, stats: Dictionary) -> void: res[0] = stats
	EventBus.match_ended.connect(cb3)
	g.end_match(0)
	EventBus.match_ended.disconnect(cb3)
	var st: Dictionary = res[0]
	_ok(g.is_over, "is_over")
	_eq(st.get("winning_team"), 0, "stats.winning_team")
	_eq((st.get("players", []) as Array).size(), 3, "stats.players")
	_ok(st.has("duration") and st.has("mode") and st.has("map"), "stats chaves")
	var p0s: Dictionary = (st["players"] as Array)[0]
	_ok(p0s.has("stats") and p0s.has("color") and p0s.has("local") and p0s.has("alive"), "stats por jogador")
	_eq(Engine.time_scale, 1.0, "time_scale volta a 1")
	g.set_game_speed(10.0)
	_eq(Engine.time_scale, 3.0, "velocidade máxima 3")
	g.set_game_speed(0.1)
	_eq(Engine.time_scale, 0.5, "velocidade mínima 0.5")
	g.set_game_speed(1.0)
	g.free()


# ------------------------------------------------------------------ Commands

func _make_building(g: Game, pid: int, bid: String, hub: BaseHub, tier: int = 1) -> Building:
	var b := Building.new()
	b.owner_id = pid
	b.team = g.players[pid].team
	b.kind = C.Kind.BUILDING
	b.building_id = bid
	b.def = GameDB.get_building(g.players[pid].faction_id, bid)
	b.hub = hub
	b.tier = tier
	b.state = Building.State.READY
	_root.add_child(b)
	g.register_entity(b)
	return b


func _test_commands() -> void:
	var g := _make_game()
	var p := _make_player(g, 0, "cet", 0)
	var hub := BaseHub.new()
	hub.hub_def = GameDB.get_hub("cet")
	hub.owner_id = 0
	hub.team = 0
	hub.is_main = true
	hub.level = 1
	hub.kind = C.Kind.HUB
	_root.add_child(hub)
	g.register_entity(hub)
	p.recompute_pop_cap()
	# build: validações
	var slot := BuildSlot.new()
	slot.hub = hub
	slot.unlocked = false
	_eq(Commands.build(g, 0, slot, "barracks")["reason"], "Slot bloqueado — suba o nível da base", "build: bloqueado")
	slot.unlocked = true
	var occupied := Building.new()
	_root.add_child(occupied)
	slot.building = occupied
	_eq(Commands.build(g, 0, slot, "barracks")["reason"], "Slot ocupado", "build: ocupado")
	slot.building = null
	_eq(Commands.build(g, 0, slot, "hangar")["reason"], "Requer base nível 2", "build: nível da base")
	_eq(Commands.build(g, 0, slot, "xyz")["reason"], "Prédio desconhecido", "build: prédio desconhecido")
	_eq(Commands.build(g, 0, null, "barracks")["reason"], "Slot inválido", "build: slot nulo")
	_eq(Commands.build(g, 1, slot, "barracks")["reason"], "Jogador inválido", "build: jogador inválido")
	p.supplies = 10.0
	_eq(Commands.build(g, 0, slot, "barracks")["reason"], "Suprimentos insuficientes", "build: sem suprimentos")
	hub.constructing = true
	_eq(Commands.build(g, 0, slot, "barracks")["reason"], "Base ainda em construção", "build: base em construção")
	hub.constructing = false
	# train
	var bar := _make_building(g, 0, "barracks", hub)
	p.supplies = 1000.0
	p.energy = 500.0
	_eq(Commands.train(g, 0, bar, "cet_falcon")["reason"], "Este prédio não produz esta unidade", "train: não produz")
	_eq(Commands.train(g, 0, bar, "cet_rocketeers")["reason"], "Requer prédio tier 2", "train: tier")
	bar.state = Building.State.CONSTRUCTING
	_eq(Commands.train(g, 0, bar, "cet_riflemen")["reason"], "Prédio ainda em construção", "train: construindo")
	bar.state = Building.State.READY
	var r := Commands.train(g, 0, bar, "cet_riflemen")
	_ok(r["ok"], "train ok: " + str(r["reason"]))
	_eq(bar.queue.size(), 1, "train enfileira")
	_eq(p.supplies, 900.0, "train cobra custo")
	_eq(p.pop, 3, "train reserva pop")
	var rc := Commands.cancel_train(g, 0, bar, 0)
	_ok(rc["ok"], "cancel_train ok")
	_eq(p.supplies, 1000.0, "cancel reembolsa custo")
	_eq(p.pop, 0, "cancel libera pop")
	_eq(Commands.cancel_train(g, 0, bar, 5)["reason"], "Item inválido", "cancel: índice inválido")
	for i in Balance.QUEUE_MAX:
		Commands.train(g, 0, bar, "cet_riflemen")
	p.supplies = 5000.0
	p.pop_cap = 100
	_eq(Commands.train(g, 0, bar, "cet_riflemen")["reason"], "Fila cheia", "train: fila cheia")
	p.pop_cap = 5
	bar.queue.clear()
	p.pop = 4
	_eq(Commands.train(g, 0, bar, "cet_riflemen")["reason"], "População máxima atingida", "train: população")
	p.pop = 0
	p.pop_cap = 40
	_eq(Commands.train(g, 1, bar, "cet_riflemen")["reason"], "Jogador inválido", "train: jogador inválido")
	# pesquisa
	var arm := _make_building(g, 0, "armory", hub)
	p.supplies = 5000.0
	p.energy = 5000.0
	_eq(Commands.research(g, 0, arm, "cet_up_autoloader")["reason"], "Requer prédio tier 2", "research: tier")
	_eq(Commands.research(g, 0, bar, "cet_up_ammo")["reason"], "Este prédio não pesquisa isso", "research: lista")
	r = Commands.research(g, 0, arm, "cet_up_ammo")
	_ok(r["ok"], "research ok: " + str(r["reason"]))
	_ok(p.researching.has("cet_up_ammo"), "research marca em andamento")
	_eq(Commands.research(g, 0, arm, "cet_up_ammo")["reason"], "Pesquisa em andamento", "research: em andamento")
	p.researching.erase("cet_up_ammo")
	p.upgrades["cet_up_ammo"] = true
	_eq(Commands.research(g, 0, arm, "cet_up_ammo")["reason"], "Já pesquisado", "research: já pesquisado")
	# upgrade de prédio
	bar.upgrading = true
	_eq(Commands.upgrade_building(g, 0, bar)["reason"], "Melhoria em andamento", "upgrade: em andamento")
	bar.upgrading = false
	bar.tier = 2
	_eq(Commands.upgrade_building(g, 0, bar)["reason"], "Já está no tier 2", "upgrade: já tier 2")
	bar.tier = 1
	# base
	hub.level = 3
	_eq(Commands.upgrade_hub(g, 0, hub)["reason"], "Base já está no nível máximo", "upgrade_hub: máximo")
	hub.level = 1
	p.supplies = 1.0
	_eq(Commands.upgrade_hub(g, 0, hub)["reason"], "Suprimentos insuficientes", "upgrade_hub: sem fundos")
	# reciclagem
	_eq(Commands.recycle(g, 0, hub)["reason"], "Bases não podem ser recicladas", "recycle: base")
	var other := _make_building(g, 0, "supply", hub)
	other.invested = {"sup": 100, "ene": 30}
	var s0 := p.supplies
	var e0 := p.energy
	r = Commands.recycle(g, 0, other)
	_ok(r["ok"], "recycle ok")
	_ok(is_equal_approx(p.supplies - s0, 50.0) and is_equal_approx(p.energy - e0, 15.0), "recycle devolve 50%")
	_ok(not other.alive, "recycle mata o prédio")
	_ok(bool(other.get_meta("recycled", false)), "meta recycled")
	_eq(Commands.recycle(g, 0, other)["ok"], false, "recycle de morto falha")
	# poderes sem sistema
	g.powers = null
	_eq(Commands.use_power(g, 0, "x", Vector3.ZERO)["ok"], false, "use_power sem sistema")
	# partida encerrada / jogador derrotado
	p.alive = false
	_eq(Commands.train(g, 0, bar, "cet_riflemen")["reason"], "Jogador derrotado", "comando de jogador morto")
	p.alive = true
	g.is_over = true
	_eq(Commands.train(g, 0, bar, "cet_riflemen")["reason"], "A partida terminou", "comando após o fim")
	g.is_over = false
	# ordens com listas sujas não quebram
	var junk: Array = [null, Node.new(), 5]
	Commands.stop(g, junk)
	Commands.move(g, junk, Vector3.ZERO)
	Commands.hold(g, junk)
	_eq(Commands.ability(g, junk, Vector3.ZERO)["count"], 0, "ability sem unidades")
	g.free()
