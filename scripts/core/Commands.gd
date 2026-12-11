class_name Commands
extends RefCounted
## Comandos validados do jogo — usados IGUALMENTE pelo jogador humano (HUD/PlayerController) e pela IA.
## OWNER: agente core-game.
## Funções de economia/base retornam {"ok": bool, "reason": String} (reason em pt-BR para toast).
## Toda validação de regra (custo, tier, nível da base, slot livre, dono) acontece AQUI.

## Raio (m) livre de inimigos exigido para erguer uma expansão.
const EXPANSION_ENEMY_CLEARANCE := 15.0


static func ok() -> Dictionary:
	return {"ok": true, "reason": ""}


static func fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


# --------------------------------------------------------------- validações comuns

## Retorna {} se a partida/jogador permitem agir; senão o dicionário de falha.
static func _check_player(game: Game, pid: int) -> Dictionary:
	if game == null or not is_instance_valid(game):
		return fail("Partida indisponível")
	if game.is_over:
		return fail("A partida terminou")
	var p := game.get_player(pid)
	if p == null:
		return fail("Jogador inválido")
	if not p.alive:
		return fail("Jogador derrotado")
	return {}


static func _valid(e: Object) -> bool:
	return e != null and is_instance_valid(e) and e is Entity and (e as Entity).alive


## Estrutura existe, está viva e pertence ao jogador.
static func _check_owned(e: Entity, pid: int) -> Dictionary:
	if not _valid(e):
		return fail("Alvo inválido")
	if e.owner_id != pid:
		return fail("Isso não pertence a você")
	return {}


static func _cost_to_int(cost: Dictionary) -> Dictionary:
	return {"sup": int(cost.get("sup", 0)), "ene": int(cost.get("ene", 0))}


static func _is_zero(cost: Dictionary) -> bool:
	return int(cost.get("sup", 0)) == 0 and int(cost.get("ene", 0)) == 0


static func _add_cost(target: Dictionary, cost: Dictionary) -> void:
	target["sup"] = int(target.get("sup", 0)) + int(cost.get("sup", 0))
	target["ene"] = int(target.get("ene", 0)) + int(cost.get("ene", 0))


# --------------------------------------------------------------- base / economia

## Constrói `building_id` (supply|power|barracks|garage|hangar|armory) em um slot livre e desbloqueado
## de uma base do jogador. Valida custo, building.hub_level, max_per_player. Cria via game.create_building.
static func build(game: Game, pid: int, slot: BuildSlot, building_id: String) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if slot == null or not is_instance_valid(slot) or slot.hub == null or not is_instance_valid(slot.hub):
		return fail("Slot inválido")
	var hub := slot.hub
	if not hub.alive or hub.owner_id != pid:
		return fail("Esta base não é sua")
	if not hub.is_ready():
		return fail("Base ainda em construção")
	if not slot.unlocked:
		return fail("Slot bloqueado — suba o nível da base")
	if not slot.is_empty():
		return fail("Slot ocupado")
	var bdefs: Dictionary = p.faction.get("buildings", {})
	if not bdefs.has(building_id):
		return fail("Prédio desconhecido")
	var def: Dictionary = bdefs[building_id]
	var need_level := int(def.get("hub_level", 1))
	if p.get_tech_level() < need_level:
		return fail("Requer base nível %d" % need_level)
	var max_n := int(def.get("max_per_player", 0))
	if max_n > 0 and game.get_buildings_of_type(pid, building_id).size() >= max_n:
		return fail("Limite deste prédio atingido")
	var cost := p.get_cost(def.get("cost", {}), "building")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	var b := game.create_building(pid, slot, building_id, false)
	if b == null:
		p.refund(cost)
		return fail("Não foi possível construir aqui")
	if _is_zero(b.invested):
		b.invested = _cost_to_int(cost)
	return ok()


## Enfileira uma unidade. Valida: prédio pronto e do jogador, unidade na lista produces, unit.tier <= building.tier,
## unit.hub_level <= nível da base principal, custo + população, fila < Balance.QUEUE_MAX. Reserva pop.
static func train(game: Game, pid: int, building: Building, unit_id: String) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(building, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if not building.is_ready():
		return fail("Prédio ainda em construção")
	if not building.get_produce_list().has(unit_id):
		return fail("Este prédio não produz esta unidade")
	var udefs: Dictionary = p.faction.get("units", {})
	if not udefs.has(unit_id):
		return fail("Unidade desconhecida")
	var udef: Dictionary = udefs[unit_id]
	var tier := int(udef.get("tier", 1))
	if tier > building.tier:
		return fail("Requer prédio tier %d" % tier)
	var need_level := int(udef.get("hub_level", 1))
	if p.get_tech_level() < need_level:
		return fail("Requer base nível %d" % need_level)
	if building.queue.size() >= Balance.QUEUE_MAX:
		return fail("Fila cheia")
	var cost := p.get_cost(udef.get("cost", {}), str(udef.get("class", "all")))
	var pop_cost := int(udef.get("pop", 0))
	var reason := p.afford_reason(cost, pop_cost)
	if reason != "":
		return fail(reason)
	if not p.spend(cost, pop_cost):
		return fail("Suprimentos insuficientes")
	building.enqueue_unit(unit_id, cost, pop_cost, float(udef.get("build_time", 10.0)) * Balance.pace_unit_time())
	return ok()


## Cancela item da fila (index) com reembolso total.
static func cancel_train(game: Game, pid: int, building: Building, index: int) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(building, pid)
	if not f.is_empty():
		return f
	if index < 0 or index >= building.queue.size():
		return fail("Item inválido")
	var p := game.get_player(pid)
	var item: Dictionary = building.cancel_queue_item(index)
	if item.is_empty():
		return fail("Item inválido")
	var cost: Dictionary = item.get("cost", {})
	p.refund(cost, int(item.get("pop", 0)), 1.0)
	return ok()


## Melhora o prédio para tier 2 (custo e tempo em def.upgrade).
static func upgrade_building(game: Game, pid: int, building: Building) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(building, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if not building.is_ready():
		return fail("Prédio ainda em construção")
	var up: Dictionary = building.def.get("upgrade", {})
	if up.is_empty():
		return fail("Sem melhoria disponível")
	if building.tier >= 2:
		return fail("Já está no tier 2")
	if building.upgrading:
		return fail("Melhoria em andamento")
	var need_level := int(up.get("hub_level", 1))
	if p.get_tech_level() < need_level:
		return fail("Requer base nível %d" % need_level)
	var cost := p.get_cost(up.get("cost", {}), "building")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not building.can_upgrade():
		return fail("Não é possível melhorar agora")
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	var before := building.invested.duplicate()
	building.start_upgrade()
	if building.invested == before:
		_add_cost(building.invested, cost)
	return ok()


## Sobe o nível da base (hub.get_next_level_info()).
static func upgrade_hub(game: Game, pid: int, hub: BaseHub) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(hub, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if not hub.is_ready():
		return fail("Base ainda em construção")
	if hub.upgrading:
		return fail("Melhoria em andamento")
	var info := hub.get_next_level_info()
	if info.is_empty():
		return fail("Base já está no nível máximo")
	var cost := p.get_cost(info.get("cost", {}), "building")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not hub.can_upgrade():
		return fail("Não é possível melhorar agora")
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	hub.start_upgrade()
	return ok()


## Pesquisa uma melhoria (upgrade_id na lista research do prédio; tier exigido; não concluída/em andamento).
static func research(game: Game, pid: int, building: Building, upgrade_id: String) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(building, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if not building.is_ready():
		return fail("Prédio ainda em construção")
	if not building.get_research_list().has(upgrade_id):
		return fail("Este prédio não pesquisa isso")
	if p.has_upgrade(upgrade_id):
		return fail("Já pesquisado")
	if p.researching.has(upgrade_id):
		return fail("Pesquisa em andamento")
	var udefs: Dictionary = p.faction.get("upgrades", {})
	if not udefs.has(upgrade_id):
		return fail("Melhoria desconhecida")
	var def: Dictionary = udefs[upgrade_id]
	var tier := int(def.get("tier", 1))
	if tier > building.tier:
		return fail("Requer prédio tier %d" % tier)
	var need_level := int(def.get("hub_level", 1))
	if p.get_tech_level() < need_level:
		return fail("Requer base nível %d" % need_level)
	if building.research_queue.size() >= Balance.RESEARCH_QUEUE_MAX:
		return fail("Fila de pesquisa cheia")
	var cost := p.get_cost(def.get("cost", {}), "all")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	p.researching[upgrade_id] = true
	building.start_research(upgrade_id, cost, float(def.get("time", 30.0)) * Balance.pace_time())
	return ok()


## Cancela item da fila de pesquisa (index) com reembolso total.
static func cancel_research(game: Game, pid: int, building: Building, index: int) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(building, pid)
	if not f.is_empty():
		return f
	if index < 0 or index >= building.research_queue.size():
		return fail("Item inválido")
	var p := game.get_player(pid)
	var item: Dictionary = building.cancel_research_item(index)
	if item.is_empty():
		return fail("Item inválido")
	p.refund(item.get("cost", {}), 0, 1.0)
	return ok()


static func build_turret(game: Game, pid: int, tslot: TurretSlot, turret_id: String) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if tslot == null or not is_instance_valid(tslot) or tslot.hub == null or not is_instance_valid(tslot.hub):
		return fail("Slot inválido")
	var hub := tslot.hub
	if not hub.alive or hub.owner_id != pid:
		return fail("Esta base não é sua")
	if not hub.is_ready():
		return fail("Base ainda em construção")
	if not tslot.is_empty():
		return fail("Slot ocupado")
	var tdefs: Dictionary = p.faction.get("turrets", {})
	if not tdefs.has(turret_id):
		return fail("Torreta desconhecida")
	var def: Dictionary = tdefs[turret_id]
	var need_level := int(def.get("hub_level", 1))
	if p.get_tech_level() < need_level:
		return fail("Requer base nível %d" % need_level)
	var cost := p.get_cost(def.get("cost", {}), "turret")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	var t := game.create_turret(pid, tslot, turret_id, false)
	if t == null:
		p.refund(cost)
		return fail("Não foi possível construir aqui")
	if _is_zero(t.invested):
		t.invested = _cost_to_int(cost)
	return ok()


static func upgrade_turret(game: Game, pid: int, turret: Turret) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(turret, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if not turret.is_ready():
		return fail("Torreta ainda em construção")
	var up: Dictionary = turret.def.get("upgrade", {})
	if up.is_empty():
		return fail("Sem melhoria disponível")
	if turret.tier >= 2:
		return fail("Já está no tier 2")
	if turret.upgrading:
		return fail("Melhoria em andamento")
	var need_level := int(up.get("hub_level", 1))
	if p.get_tech_level() < need_level:
		return fail("Requer base nível %d" % need_level)
	var cost := p.get_cost(up.get("cost", {}), "turret")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not turret.can_upgrade():
		return fail("Não é possível melhorar agora")
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	var before := turret.invested.duplicate()
	turret.start_upgrade()
	if turret.invested == before:
		_add_cost(turret.invested, cost)
	return ok()


## Constrói nova base num ExpansionSite livre. Exige unidade própria a até Balance.EXPANSION_CONTROL_RADIUS
## e nenhum inimigo a menos de 15 m. Custo em faction.hub.expansion.cost.
static func build_expansion(game: Game, pid: int, site: ExpansionSite) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	var p := game.get_player(pid)
	if site == null or not is_instance_valid(site):
		return fail("Local inválido")
	if not site.is_free():
		return fail("Local já ocupado")
	var hub_def: Dictionary = p.faction.get("hub", {})
	var exp: Dictionary = hub_def.get("expansion", {})
	if exp.is_empty():
		return fail("Sua facção não pode expandir")
	var pos := site.global_position
	# enemies primeiro: "Inimigos próximos impedem a construção"
	for e in game.query_radius(pos, EXPANSION_ENEMY_CLEARANCE):
		if e.alive and e.targetable and e.owner_id >= 0 and game.are_enemies(pid, e.owner_id):
			return fail("Inimigos próximos impedem a construção")
	var has_unit := false
	for e in game.query_radius(pos, Balance.EXPANSION_CONTROL_RADIUS):
		if e is Unit and e.alive and e.owner_id == pid:
			has_unit = true
			break
	if not has_unit:
		return fail("Envie uma unidade ao local primeiro")
	var cost := p.get_cost(exp.get("cost", {}), "building")
	var reason := p.afford_reason(cost)
	if reason != "":
		return fail(reason)
	if not p.spend(cost):
		return fail("Suprimentos insuficientes")
	var hub := game.create_base(pid, pos, site.facing, false, site, true)
	if hub == null:
		p.refund(cost)
		return fail("Não foi possível construir aqui")
	game.notify(pid, "Expansão em construção", "info", pos)
	return ok()


## Recicla prédio/torreta (não bases): devolve Balance.RECYCLE_REFUND do custo investido; libera o slot.
static func recycle(game: Game, pid: int, structure: Entity) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	f = _check_owned(structure, pid)
	if not f.is_empty():
		return f
	if structure is BaseHub:
		return fail("Bases não podem ser recicladas")
	if not (structure is Building or structure is Turret):
		return fail("Isso não pode ser reciclado")
	if bool(structure.get_meta("recycled", false)):
		return fail("Já está sendo reciclado")
	var p := game.get_player(pid)
	var invested: Dictionary = {}
	var raw_inv: Variant = structure.get("invested")
	if raw_inv is Dictionary:
		invested = raw_inv
	var rs := int(floor(float(invested.get("sup", 0)) * Balance.RECYCLE_REFUND))
	var re := int(floor(float(invested.get("ene", 0)) * Balance.RECYCLE_REFUND))
	p.add_resources(float(rs), float(re), false)
	if game.effects != null and (rs > 0 or re > 0):
		var txt := "+%d S" % rs if re <= 0 else ("+%d E" % re if rs <= 0 else "+%d S +%d E" % [rs, re])
		game.effects.floating_text(structure.global_position + Vector3(0, structure.height, 0), txt, Color(0.6, 1.0, 0.7))
	structure.set_meta("recycled", true)
	structure.die(null)
	return ok()


static func set_rally(game: Game, pid: int, hub: BaseHub, pos: Vector3) -> void:
	if not _check_player(game, pid).is_empty():
		return
	if not _check_owned(hub, pid).is_empty():
		return
	var target := Vector3(pos.x, 0.0, pos.z)
	if game.pathfinder != null:
		target = game.pathfinder.nearest_free(target)
		target.y = 0.0
	hub.set_rally_point(target)


# --------------------------------------------------------------- unidades

## Filtra a lista para unidades válidas e vivas (tolera referências liberadas).
static func _valid_units(game: Game, units: Array) -> Array[Unit]:
	var out: Array[Unit] = []
	if game == null or not is_instance_valid(game) or game.is_over:
		return out
	for u in units:
		if not is_instance_valid(u) or not (u is Unit):
			continue
		var unit: Unit = u
		if not unit.alive or unit.owner_id < 0:
			continue
		var p := game.get_player(unit.owner_id)
		if p == null or not p.alive:
			continue
		out.append(unit)
	return out


static func _local_owned(game: Game, units: Array[Unit]) -> bool:
	if units.is_empty():
		return false
	var p := game.get_player(units[0].owner_id)
	return p != null and p.is_local


## Move em formação (fileiras perpendiculares à direção, espaçamento pelo maior raio).
## attack_move=true: ataca o que encontrar no caminho. queue=true: adiciona à fila de ordens (Shift).
static func move(game: Game, units: Array, pos: Vector3, attack_move: bool = false, queue: bool = false) -> void:
	var list := _valid_units(game, units)
	if list.is_empty():
		return
	var ground: Array[Unit] = []
	var air: Array[Unit] = []
	for u in list:
		if u.is_air:
			air.append(u)
		else:
			ground.append(u)
	var dest := Vector3(pos.x, 0.0, pos.z)
	if game.pathfinder != null:
		dest = game.pathfinder.clamp_to_bounds(dest, 1.0)
	_move_group(game, ground, dest, attack_move, queue, false)
	_move_group(game, air, dest, attack_move, queue, true)
	if _local_owned(game, list) and game.effects != null:
		game.effects.order_marker(dest, attack_move)
		Sfx.play_ui("move_ack")
		Sfx.play_unit_voice(list[0], "attack" if attack_move else "move")


## Distribui um grupo (terrestre ou aéreo) em formação centrada em `dest`.
static func _move_group(game: Game, group: Array[Unit], dest: Vector3, attack_move: bool, queue: bool, flying: bool) -> void:
	var n := group.size()
	if n == 0:
		return
	if n == 1:
		group[0].order_move(_snap(game, dest, flying), attack_move, queue)
		return
	var center := Vector3.ZERO
	var max_r := 1.0
	for u in group:
		center += u.global_position
		max_r = maxf(max_r, u.radius)
	center /= float(n)
	var dir := Vector3(dest.x - center.x, 0.0, dest.z - center.z)
	if dir.length() < 0.5:
		dir = Vector3(sin(group[0].rotation.y), 0.0, cos(group[0].rotation.y))
	dir = dir.normalized()
	var perp := Vector3(dir.z, 0.0, -dir.x)
	var spacing := maxf(max_r * 2.0 + 0.8, 2.6)
	var cols := clampi(ceili(sqrt(float(n) * 1.8)), 1, n)
	# ordena por avanço (frente primeiro) para minimizar cruzamentos
	var keyed: Array = []
	for u in group:
		var rel := u.global_position - center
		keyed.append([rel.dot(dir), rel.dot(perp), u])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
	var row := 0
	var idx := 0
	while idx < n:
		var cnt := mini(cols, n - idx)
		var chunk: Array = keyed.slice(idx, idx + cnt)
		chunk.sort_custom(func(a: Array, b: Array) -> bool: return float(a[1]) < float(b[1]))
		for c in cnt:
			var u: Unit = chunk[c][2]
			var lateral := (float(c) - float(cnt - 1) * 0.5) * spacing
			var target := dest - dir * (float(row) * spacing) + perp * lateral
			u.order_move(_snap(game, target, flying), attack_move, queue)
		idx += cnt
		row += 1


static func _snap(game: Game, pos: Vector3, flying: bool) -> Vector3:
	var t := Vector3(pos.x, 0.0, pos.z)
	if game.pathfinder == null:
		return t
	t = game.pathfinder.clamp_to_bounds(t, 1.0)
	if not flying:
		t = game.pathfinder.nearest_free(t)
		t.y = 0.0
	return t


static func attack(game: Game, units: Array, target: Entity, queue: bool = false) -> void:
	var list := _valid_units(game, units)
	if list.is_empty():
		return
	if not _valid(target):
		return
	var hostile := false
	for u in list:
		if u.is_enemy_of(target):
			hostile = true
			break
	for u in list:
		if hostile and u.is_enemy_of(target) and u.can_attack(target):
			u.order_attack(target, queue)
		else:
			# não pode (ou não deve) atacar: apenas se desloca até o alvo
			u.order_move(_snap(game, target.global_position, u.is_air), false, queue)
	if hostile and _local_owned(game, list) and game.effects != null:
		game.effects.order_marker(target.global_position, true)
		Sfx.play_ui("attack_ack")
		Sfx.play_unit_voice(list[0], "attack")


static func stop(game: Game, units: Array) -> void:
	for u in _valid_units(game, units):
		u.order_stop()


static func hold(game: Game, units: Array) -> void:
	for u in _valid_units(game, units):
		u.order_hold()


## Unidades com can_capture vão capturar o ponto; as demais apenas se movem até ele.
static func capture(game: Game, units: Array, point: CapturePoint) -> void:
	var list := _valid_units(game, units)
	if list.is_empty() or not _valid(point):
		return
	var others_ground: Array[Unit] = []
	var others_air: Array[Unit] = []
	for u in list:
		if u.can_capture:
			u.order_capture(point)
		elif u.is_air:
			others_air.append(u)
		else:
			others_ground.append(u)
	_move_group(game, others_ground, point.global_position, false, false, false)
	_move_group(game, others_air, point.global_position, false, false, true)
	if _local_owned(game, list) and game.effects != null:
		game.effects.order_marker(point.global_position, false)
		Sfx.play_ui("move_ack")
		Sfx.play_unit_voice(list[0], "move")


## Usa a habilidade das unidades selecionadas que estiverem prontas. Para habilidades de alvo "point",
## target_pos deve ser válido; para "enemy", usa target_ent ou o inimigo mais próximo de target_pos.
## Retorna {"ok", "reason", "count": quantas usaram}.
static func ability(game: Game, units: Array, target_pos: Vector3, target_ent: Entity = null) -> Dictionary:
	var list := _valid_units(game, units)
	var res := {"ok": false, "reason": "Nenhuma unidade com habilidade", "count": 0}
	if list.is_empty():
		return res
	var has_pos := target_pos != Vector3.INF and is_finite(target_pos.x) and is_finite(target_pos.z)
	var ent: Entity = target_ent if _valid(target_ent) else null
	if not has_pos and ent != null:
		target_pos = ent.global_position
		has_pos = true
	var count := 0
	var any_ability := false
	var any_ready := false
	var need_target := false
	var no_enemy := false
	var last_reason := ""
	var enemy_cache := {}
	for u in list:
		if not u.has_ability():
			continue
		any_ability = true
		if not u.can_use_ability():
			continue
		any_ready = true
		var ttype := u.ability_target_type()
		var r: Dictionary
		if ttype == "point":
			if not has_pos:
				need_target = true
				continue
			r = u.use_ability(target_pos)
		elif ttype == "enemy":
			var victim: Entity = null
			if ent != null and ent.alive and ent.targetable and u.is_enemy_of(ent):
				victim = ent
			elif has_pos:
				var key := u.owner_id
				if enemy_cache.has(key):
					victim = enemy_cache[key]
				else:
					var rng_m := float(u.ability.get("range", 0.0))
					if rng_m <= 0.0:
						rng_m = 10.0
					victim = game.find_nearest_enemy(u.owner_id, target_pos, rng_m, true, true)
					enemy_cache[key] = victim
			if victim == null or not is_instance_valid(victim):
				no_enemy = true
				continue
			r = u.use_ability(victim.global_position, victim)
		else:
			r = u.use_ability()
		if bool(r.get("ok", false)):
			count += 1
		else:
			last_reason = str(r.get("reason", ""))
	res["count"] = count
	if count > 0:
		res["ok"] = true
		res["reason"] = ""
		return res
	if not any_ability:
		res["reason"] = "Nenhuma unidade com habilidade"
	elif not any_ready:
		res["reason"] = "Habilidade em recarga"
	elif need_target:
		res["reason"] = "Selecione um alvo"
	elif no_enemy:
		res["reason"] = "Nenhum inimigo no alvo"
	elif last_reason != "":
		res["reason"] = last_reason
	else:
		res["reason"] = "Não foi possível usar a habilidade"
	return res


# --------------------------------------------------------------- poderes de líder

static func unlock_power(game: Game, pid: int, power_id: String) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	if game.powers == null:
		return fail("Poderes indisponíveis")
	var r: Dictionary = game.powers.unlock(pid, power_id)
	return {"ok": bool(r.get("ok", false)), "reason": str(r.get("reason", ""))}


## context: {"units": Array[Unit]} para poderes que agem sobre seleção (teleport).
static func use_power(game: Game, pid: int, power_id: String, target_pos: Vector3, context: Dictionary = {}) -> Dictionary:
	var f := _check_player(game, pid)
	if not f.is_empty():
		return f
	if game.powers == null:
		return fail("Poderes indisponíveis")
	var r: Dictionary = game.powers.use(pid, power_id, target_pos, context)
	return {"ok": bool(r.get("ok", false)), "reason": str(r.get("reason", ""))}
