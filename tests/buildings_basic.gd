extends Node
## Teste do módulo buildings: slots, construção, produção, pesquisa, melhorias, torreta, expansão, destruição da base.
## Uso: godot --headless --path . --quit-after 1800 res://tests/buildings_basic.tscn
## Dirige a simulação manualmente (Game._physics_process com delta fixo) para ser rápido e determinístico.

class MockFx extends Effects:
	var shots: int = 0
	var last_damage: float = 0.0
	var last_target: Entity = null

	func fire(_attacker: Entity, target: Entity, _weapon: Dictionary, damage: float, _origin: Vector3 = Vector3.INF) -> void:
		shots += 1
		last_damage = damage
		last_target = target


var game: Game = null
var fails: int = 0
var checks: int = 0
var produced: int = 0
var upgraded: int = 0
var started: bool = false


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		printerr("FALHA: ", msg)


func _ready() -> void:
	MatchConfig.reset_default()
	MatchConfig.map_id = "cratera_kepler"
	if GameDB.get_map("cratera_kepler").is_empty():
		# mapa de conteúdo ainda ausente: injeta um mapa sintético mínimo
		GameDB._maps["buildings_test"] = {
			"id": "buildings_test", "name": "Teste", "desc": "", "biome": "desert", "size": Vector2(240, 240),
			"max_players": 2, "recommended": "1v1",
			"start_sites": [{"pos": Vector2(-85, 70)}, {"pos": Vector2(85, -70)}],
			"expansion_sites": [{"pos": Vector2(-40, 20)}],
			"resource_nodes": [], "control_points": [], "crate_spawns": [], "wave_spawns": [], "obstacles": [],
			"decor_density": 0.0, "seed": 1,
		}
		MatchConfig.map_id = "buildings_test"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.is_test = true
	MatchConfig.spectator = false
	MatchConfig.fog_enabled = false
	MatchConfig.match_seed = 5
	MatchConfig.add_player("Humano", "cet", "", 0, 0, false, "normal", 0)
	MatchConfig.add_player("Alvo", "cx", "", 1, 1, true, "passivo", 1)
	MatchConfig.local_player_id = 0
	EventBus.unit_produced.connect(func(_b: Entity, _u: Entity) -> void: produced += 1)
	EventBus.building_upgraded.connect(func(_e: Entity, _l: int) -> void: upgraded += 1)
	game = Game.new()
	game.match_started.connect(func() -> void: started = true)
	add_child(game)
	await get_tree().create_timer(0.5).timeout
	if not started:
		await get_tree().create_timer(3.0).timeout
	if not started:
		printerr("FALHA: partida não iniciou")
		get_tree().quit(1)
		return
	game.set_physics_process(false)
	await _run()
	print("buildings_basic: %d verificações, %d falhas" % [checks, fails])
	get_tree().quit(1 if fails > 0 else 0)


func sim(seconds: float, step: float = 0.1) -> void:
	var n := int(seconds / step)
	for i in n:
		game._physics_process(step)


func _run() -> void:
	var p: PlayerState = game.get_player(0)
	var hub: BaseHub = game.get_main_hub(0)
	check(hub != null, "base principal existe")
	if hub == null:
		return
	p.add_resources(5000, 3000, false)
	sim(0.2)
	# ------------------------------------------------------------ slots
	check(hub.slots.size() == 6, "6 slots de construção (%d)" % hub.slots.size())
	check(hub.turret_slots.size() == 2, "2 slots de torreta")
	check(hub.get_unlocked_slot_count() == 4, "nível 1 libera 4 slots (%d)" % hub.get_unlocked_slot_count())
	check(hub.get_free_slots().size() == 4, "4 slots livres")
	check(hub.get_max_level() == 3, "nível máximo 3")
	var fwd := hub.get_forward()
	var max_d := 0.0
	var min_front := 99.0
	for s in hub.slots:
		var rel := s.global_position - hub.global_position
		max_d = maxf(max_d, rel.length() + 4.0)
		var ang := absf(rad_to_deg(fwd.angle_to(Vector3(rel.x, 0, rel.z))))
		min_front = minf(min_front, ang)
	check(max_d < 28.0, "slots dentro da área livre de 28 m (%.1f)" % max_d)
	check(min_front > 55.0, "abertura frontal livre (menor ângulo %.0f°)" % min_front)
	for i in 4:
		check(hub.slots[i].unlocked, "slot %d desbloqueado" % i)
	check(not hub.slots[4].unlocked and not hub.slots[5].unlocked, "slots 4 e 5 bloqueados")
	check(hub.rally_point != Vector3.ZERO and C.dist2d(hub.rally_point, hub.global_position) > 15.0, "ponto de reunião à frente")
	check(game.pathfinder.is_blocked(hub.global_position), "pegada da base bloqueada no pathfinder")
	var info := hub.get_next_level_info()
	check(int(info.get("level", 0)) == 2 and info.has("cost") and str(info.get("desc", "")) != "", "get_next_level_info nível 2: %s" % str(info.get("desc", "")))
	check(float(hub.get_income().get("sup", 0.0)) > 0.0, "base gera renda")
	check(hub.get_pop_contribution() >= 40, "base contribui com população")
	check(hub.regen_out_of_combat > 0.0, "CET: Reparo de Campo na base")

	# ------------------------------------------------------------ construção
	var sup_slot: BuildSlot = hub.get_free_slots()[0]
	var rate0 := p.supply_rate
	var b: Building = _build(p, sup_slot, "supply")
	check(b != null, "prédio de suprimentos criado")
	if b == null:
		return
	check(not b.is_ready() and sup_slot.building == b, "prédio começa em construção e ocupa o slot")
	check(b.get_income().get("sup", 1.0) == 0.0, "sem renda em construção")
	sim(2.0)
	check(b.get_progress() > 0.0 and b.get_progress() < 1.0, "progresso de construção avança (%.2f)" % b.get_progress())
	sim(float(b.def.get("build_time", 20.0)) + 3.0)
	check(b.is_ready(), "prédio concluído")
	check(float(b.get_income().get("sup", 0.0)) > 0.0 or float(b.get_income().get("ene", 0.0)) > 0.0, "prédio econômico gera renda")
	check(is_equal_approx(b.hp, b.max_hp), "vida cheia após construir")
	check(game.pathfinder.is_blocked(b.global_position), "prédio bloqueia o pathfinder")

	# tier 2
	if b.can_upgrade():
		var hp0 := b.max_hp
		var inc0 := float(b.get_income().get("sup", 0.0)) + float(b.get_income().get("ene", 0.0))
		b.start_upgrade()
		check(b.upgrading, "melhoria de tier iniciada")
		sim(float(b.def.get("upgrade", {}).get("time", 30.0)) + 3.0)
		check(b.tier == 2 and not b.upgrading, "tier 2 concluído")
		check(b.max_hp > hp0, "vida máxima aumenta no tier 2")
		var inc1 := float(b.get_income().get("sup", 0.0)) + float(b.get_income().get("ene", 0.0))
		check(inc1 >= inc0, "renda não diminui no tier 2")
		check(upgraded >= 1, "EventBus.building_upgraded emitido")

	# ------------------------------------------------------------ produção
	var bslot: BuildSlot = hub.get_free_slots()[0]
	var bar: Building = _build(p, bslot, "barracks")
	check(bar != null, "quartel criado")
	sim(float(bar.def.get("build_time", 20.0)) + 3.0)
	check(bar.is_ready(), "quartel concluído")
	var plist: Array = bar.get_produce_list()
	check(not plist.is_empty(), "quartel produz unidades")
	var uid: String = str(plist[0])
	var udef: Dictionary = GameDB.get_unit("cet", uid)
	var pop_before := p.pop
	var sp: Vector3 = bar.get_spawn_point()
	check(C.dist2d(sp, bar.global_position) > bar.radius, "ponto de saída fora do prédio")
	var units_before := game.get_units(0).size()
	var r := _train(p, bar, uid, udef)
	check(r, "unidade enfileirada")
	check(bar.queue.size() == 1 and p.pop == pop_before + int(udef.get("pop", 0)), "pop reservado ao enfileirar")
	sim(float(udef.get("build_time", 6.0)) * 0.5)
	check(bar.get_queue_progress() > 0.3 and bar.get_queue_progress() < 0.8, "progresso da fila (%.2f)" % bar.get_queue_progress())
	sim(float(udef.get("build_time", 6.0)) * 0.5 + 1.0)
	check(bar.queue.is_empty(), "fila esvaziou")
	check(game.get_units(0).size() == units_before + 1, "unidade produzida (%d -> %d)" % [units_before, game.get_units(0).size()])
	check(produced == 1, "EventBus.unit_produced emitido")
	var made: Array[Unit] = game.get_units(0)
	var u: Unit = made[made.size() - 1]
	check(int(u.get_meta("pop", -1)) == int(udef.get("pop", 0)), "unidade marcada com pop")
	# cancelar item da fila
	_train(p, bar, uid, udef)
	_train(p, bar, uid, udef)
	var pop_q := p.pop
	var removed := bar.cancel_queue_item(1)
	check(not removed.is_empty() and bar.queue.size() == 1, "cancel_queue_item devolve item")
	check(bar.cancel_queue_item(7).is_empty(), "cancel_queue_item com índice inválido")
	if not removed.is_empty():
		p.refund(removed.get("cost", {}), int(removed.get("pop", 0)))
	check(p.pop == pop_q - int(removed.get("pop", 0)), "reembolso libera pop")

	# ------------------------------------------------------------ pesquisa
	var aslot: BuildSlot = hub.get_free_slots()[0] if not hub.get_free_slots().is_empty() else null
	if aslot == null:
		hub.start_upgrade()
		sim(80.0)
		aslot = hub.get_free_slots()[0]
	var arm: Building = game.create_building(0, aslot, "armory", true)
	check(arm != null and arm.is_ready(), "arsenal instantâneo pronto")
	var rlist: Array = arm.get_research_list()
	check(not rlist.is_empty(), "arsenal tem pesquisas")
	if not rlist.is_empty():
		var rid: String = str(rlist[0])
		var rdef: Dictionary = GameDB.get_upgrade("cet", rid)
		arm.start_research(rid, rdef.get("cost", {}), float(rdef.get("time", 10.0)))
		check(arm.research_queue.size() == 1 and p.researching.has(rid), "pesquisa enfileirada")
		sim(float(rdef.get("time", 10.0)) * 0.5)
		check(arm.get_research_progress() > 0.3, "progresso de pesquisa")
		sim(float(rdef.get("time", 10.0)) * 0.5 + 1.0)
		check(p.has_upgrade(rid), "pesquisa concluída e aplicada")
		check(not p.researching.has(rid), "researching limpo")

	# ------------------------------------------------------------ base: subir de nível
	var lp0 := p.leader_points
	var cap0 := p.pop_cap
	if hub.level == 1:
		check(hub.can_upgrade(), "base pode subir de nível")
		hub.start_upgrade()
		check(hub.upgrading, "melhoria da base iniciada")
		sim(float(info.get("time", 45.0)) + 3.0)
	check(hub.level == 2 and not hub.upgrading, "base no nível 2")
	check(hub.get_unlocked_slot_count() == 5, "nível 2 libera 5 slots")
	check(p.pop_cap > cap0, "limite de população aumentou (%d -> %d)" % [cap0, p.pop_cap])
	check(p.leader_points >= lp0 + 1, "+1 Ponto de Líder (%d -> %d)" % [lp0, p.leader_points])
	check(hub.get_next_level_info().get("level", 0) == 3, "próximo nível 3")

	# ------------------------------------------------------------ torreta
	var fx := MockFx.new()
	game.add_child(fx)
	game.effects = fx
	var ts: TurretSlot = hub.turret_slots[0]
	var tdef: Dictionary = p.faction.get("turrets", {}).get("turret", {})
	var t: Turret = game.create_turret(0, ts, "turret", false)
	check(t != null and ts.turret == t, "torreta criada no slot")
	if t != null:
		sim(float(tdef.get("build_time", 15.0)) + 2.0)
		check(t.is_ready(), "torreta concluída")
		var dummy := Entity.new()
		dummy.init_entity(game, 1, "alvo", {"name": "Alvo"}, C.Kind.UNIT, C.UClass.INFANTRY)
		dummy.radius = 1.0
		dummy.max_hp = 100000.0
		dummy.hp = 100000.0
		game.units_root.add_child(dummy)
		var wr := float(t.weapon.get("range", 20.0))
		dummy.position = t.global_position + Vector3(sin(hub.facing), 0.0, cos(hub.facing)) * (wr * 0.6)
		game.register_entity(dummy)
		sim(3.0)
		check(t.target == dummy, "torreta adquiriu o alvo")
		check(fx.shots > 0, "torreta disparou (%d tiros)" % fx.shots)
		check(fx.last_target == dummy and fx.last_damage > 0.0, "dano positivo")
		# fora do alcance
		dummy.position = t.global_position + Vector3(0, 0, wr * 3.0)
		game.spatial.rebuild(game.entities)
		var shots0 := fx.shots
		sim(3.0)
		check(t.target == null and fx.shots == shots0, "sem tiros fora do alcance")
		dummy.position = t.global_position + Vector3(2, 0, 2)
		game.spatial.rebuild(game.entities)
		if t.can_upgrade():
			t.start_upgrade()
			sim(float(tdef.get("upgrade", {}).get("time", 20.0)) + 2.0)
			check(t.tier == 2 and not t.upgrading, "torreta tier 2")
		dummy.die()

	# ------------------------------------------------------------ expansão
	var sites := game.get_expansion_sites()
	if not sites.is_empty():
		var site: ExpansionSite = sites[0]
		var ex: BaseHub = game.create_base(0, site.global_position, site.facing, false, site, true)
		check(ex != null and ex.constructing and ex.get_unlocked_slot_count() == 0, "expansão em construção sem slots")
		check(ex.slots.size() == 4, "expansão tem slots para o máximo (%d)" % ex.slots.size())
		sim(float(ex._xdef.get("build_time", 45.0)) + 3.0)
		check(ex.is_ready() and ex.get_unlocked_slot_count() == 3, "expansão pronta com 3 slots")
		check(site.hub == ex, "site aponta para a expansão")
		check(ex.get_max_level() == 2, "expansão: nível máximo 2")
		var xb: Building = game.create_building(0, ex.get_free_slots()[0], "supply", true)
		check(xb != null, "prédio na expansão")
		ex.die()
		await get_tree().process_frame
		check(not is_instance_valid(xb) or not xb.alive, "destruir expansão destrói seus prédios")
		check(site.hub == null or not is_instance_valid(site.hub), "site liberado")
	else:
		print("buildings_basic: mapa sem sítios de expansão (pulando)")

	# ------------------------------------------------------------ destruir a base
	var all_b: Array[Building] = hub.get_buildings()
	var all_t: Array[Turret] = hub.get_turrets()
	check(all_b.size() >= 3 and all_t.size() == 1, "base com %d prédios e %d torreta" % [all_b.size(), all_t.size()])
	_train(p, bar, uid, udef)
	_train(p, bar, uid, udef)
	var pop_x := p.pop
	hub.die()
	await get_tree().process_frame
	var any_alive := false
	for x in all_b:
		if is_instance_valid(x) and x.alive:
			any_alive = true
	for x in all_t:
		if is_instance_valid(x) and x.alive:
			any_alive = true
	check(not any_alive, "destruir a base destrói prédios e torretas")
	check(p.pop < pop_x, "pop da fila liberado ao destruir o quartel (%d -> %d)" % [pop_x, p.pop])


## Constrói via Commands (se implementado) ou direto no Game.
func _build(p: PlayerState, slot: BuildSlot, bid: String) -> Building:
	var r: Dictionary = Commands.build(game, p.id, slot, bid)
	if bool(r.get("ok", false)):
		return slot.building
	if str(r.get("reason", "")) == "não implementado":
		return game.create_building(p.id, slot, bid, false)
	printerr("Commands.build recusou: ", r.get("reason", ""))
	return null


func _train(p: PlayerState, b: Building, uid: String, udef: Dictionary) -> bool:
	var r: Dictionary = Commands.train(game, p.id, b, uid)
	if bool(r.get("ok", false)):
		return true
	if str(r.get("reason", "")) == "não implementado":
		var cost: Dictionary = udef.get("cost", {})
		if not p.spend(cost, int(udef.get("pop", 0))):
			return false
		b.enqueue_unit(uid, cost, int(udef.get("pop", 0)), float(udef.get("build_time", 6.0)))
		return true
	printerr("Commands.train recusou: ", r.get("reason", ""))
	return false
