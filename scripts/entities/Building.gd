class_name Building
extends Entity
## Prédio construído num BuildSlot de uma base: econômico (supply/power), produção (barracks/garage/hangar)
## ou tecnologia (armory). OWNER: agente buildings.
## Construção leva def.build_time / mods build_speed. Enquanto em construção: visual "holograma"/andaime
## (Models.set_construction_look), sem renda, sem produção. Tier 2 via start_upgrade (def.upgrade).
## Produção: fila de até Balance.QUEUE_MAX; termina -> game.spawn_unit(owner, unit_id, get_spawn_point())
## e a unidade recebe order_move até hub.rally_point; EventBus.unit_produced; game.notify(owner, "Unidade pronta: <nome>").
## Pesquisa (armory): fila separada de até Balance.RESEARCH_QUEUE_MAX; termina -> player.apply_upgrade.
## Ao morrer: libera o slot, devolve pop de todos os itens da fila (e custo dos não iniciados) e recalcula renda.
##
## Também hospeda helpers estáticos compartilhados com BaseHub/Turret (is_local_owner, notify_local, damage_fx_update).

enum State { CONSTRUCTING, READY }

var building_id: String = ""
var hub: BaseHub = null
var slot: BuildSlot = null
var tier: int = 1
var state: int = State.CONSTRUCTING
var build_progress: float = 0.0
var upgrading: bool = false
var upgrade_progress: float = 0.0
## [{"unit_id": String, "time_left": float, "total": float, "cost": Dictionary, "pop": int}]
var queue: Array[Dictionary] = []
## [{"upgrade_id": String, "time_left": float, "total": float, "cost": Dictionary}]
var research_queue: Array[Dictionary] = []
## Total investido (custo + melhorias) para reciclagem.
var invested: Dictionary = {"sup": 0, "ene": 0}

var _late_inited: bool = false
var _blocked: bool = false
var _upgrade_total: float = 1.0
var _spawn_count: int = 0
var _last_look: float = -1.0
var _last_hp: float = 0.0
var _flash_cd: float = 0.0
var _fx_timer: float = 0.0


func setup_building(p_game: Game, pid: int, p_building_id: String, p_def: Dictionary, p_hub: BaseHub, p_slot: BuildSlot, instant: bool = false) -> void:
	building_id = p_building_id
	hub = p_hub
	slot = p_slot
	init_entity(p_game, pid, p_building_id, p_def, C.Kind.BUILDING, C.UClass.BUILDING)
	radius = float(def.get("radius", 3.8))
	height = float(def.get("height", 5.0))
	vision = float(def.get("vision", 20.0))
	tier = 1
	_apply_stats(false)
	_last_hp = hp
	var p := get_player()
	var col: Color = p.color if p != null else Color.WHITE
	model = Models.create_building_visual(faction_id, building_id, def, col)
	if model != null:
		add_child(model)
	var base_cost: Dictionary = def.get("cost", {})
	var paid: Dictionary = base_cost
	if p != null:
		paid = p.get_cost(base_cost, "building")
	invested = {"sup": int(paid.get("sup", 0)), "ene": int(paid.get("ene", 0))}
	if hub != null and is_instance_valid(hub):
		rotation.y = hub.facing
	if slot != null and is_instance_valid(slot):
		slot.building = self
		if slot.is_inside_tree():
			position = slot.global_position
		slot.refresh_visual()
	if instant:
		state = State.READY
		build_progress = 1.0
		hp = max_hp
		_last_hp = hp
		if model != null:
			Models.set_visual_tier(model, tier)
			Models.set_construction_look(model, 1.0)
	else:
		state = State.CONSTRUCTING
		build_progress = 0.0
		hp = max_hp * 0.1
		_last_hp = hp
		if model != null:
			Models.set_construction_look(model, 0.0)
		if Building.is_local_owner(self):
			Sfx.play("build_start")


func is_ready() -> bool:
	return state == State.READY


## {"sup": float, "ene": float} por segundo (0 se em construção). Tier 2 usa def.income_t2.
func get_income() -> Dictionary:
	if state != State.READY:
		return {"sup": 0.0, "ene": 0.0}
	var inc: Dictionary = def.get("income", {})
	if tier >= 2 and def.has("income_t2"):
		inc = def.get("income_t2", {})
	return {"sup": float(inc.get("sup", 0.0)), "ene": float(inc.get("ene", 0.0))}


func get_produce_list() -> Array:
	return def.get("produces", [])


func get_research_list() -> Array:
	return def.get("research", [])


func enqueue_unit(unit_id: String, cost: Dictionary, pop: int, build_time: float) -> void:
	var t := maxf(build_time, 0.1)
	queue.append({"unit_id": unit_id, "time_left": t, "total": t, "cost": cost.duplicate(), "pop": pop})


## Remove item da fila e o retorna (para reembolso pelo Commands). {} se índice inválido.
func cancel_queue_item(index: int) -> Dictionary:
	if index < 0 or index >= queue.size():
		return {}
	var item: Dictionary = queue[index]
	queue.remove_at(index)
	return item


## Remove item da fila de pesquisa e o retorna (Commands reembolsa). Libera player.researching.
func cancel_research_item(index: int) -> Dictionary:
	if index < 0 or index >= research_queue.size():
		return {}
	var item: Dictionary = research_queue[index]
	research_queue.remove_at(index)
	var p := get_player()
	if p != null:
		p.researching.erase(str(item.get("upgrade_id", "")))
	return item


## Melhoria de tier possível agora?
func can_upgrade() -> bool:
	if not alive or state != State.READY or upgrading or tier >= 2:
		return false
	var up: Dictionary = def.get("upgrade", {})
	return not up.is_empty()


## Inicia a melhoria para o tier 2 (custo já pago pelo Commands). Pausa produção e pesquisa.
func start_upgrade() -> void:
	if not can_upgrade():
		return
	var up: Dictionary = def.get("upgrade", {})
	upgrading = true
	upgrade_progress = 0.0
	_upgrade_total = maxf(float(up.get("time", 20.0)) * Balance.pace_time(), 0.5)
	var up_cost: Dictionary = up.get("cost", {})
	var p := get_player()
	if p != null:
		up_cost = p.get_cost(up_cost, "building")
	invested["sup"] = int(invested.get("sup", 0)) + int(up_cost.get("sup", 0))
	invested["ene"] = int(invested.get("ene", 0)) + int(up_cost.get("ene", 0))
	if Building.is_local_owner(self):
		Sfx.play("build_start")


func start_research(upgrade_id: String, cost: Dictionary, time: float) -> void:
	var t := maxf(time, 0.1)
	research_queue.append({"upgrade_id": upgrade_id, "time_left": t, "total": t, "cost": cost.duplicate()})
	var p := get_player()
	if p != null:
		p.researching[upgrade_id] = true


## Progresso 0..1 do item atual da fila de produção (0 se vazia).
func get_queue_progress() -> float:
	if queue.is_empty():
		return 0.0
	var it: Dictionary = queue[0]
	var total := float(it.get("total", 1.0))
	return clampf(1.0 - float(it.get("time_left", total)) / maxf(total, 0.01), 0.0, 1.0)


func get_research_progress() -> float:
	if research_queue.is_empty():
		return 0.0
	var it: Dictionary = research_queue[0]
	var total := float(it.get("total", 1.0))
	return clampf(1.0 - float(it.get("time_left", total)) / maxf(total, 0.01), 0.0, 1.0)


## Progresso geral (construção ou melhoria); 1.0 quando estável.
func get_progress() -> float:
	if state == State.CONSTRUCTING:
		return build_progress
	if upgrading:
		return upgrade_progress
	return 1.0


## Direção XZ (unitária) para onde as unidades saem: rumo ao ponto de reunião, sem atravessar a base.
func get_spawn_dir() -> Vector3:
	var rp := _rally_target()
	var d := C.flat(rp - global_position)
	if d.length_squared() < 0.01:
		d = Vector3(sin(facing_yaw()), 0.0, cos(facing_yaw()))
	d = d.normalized()
	if hub != null and is_instance_valid(hub):
		var o := C.flat(global_position - hub.global_position)
		if o.length_squared() > 0.01:
			o = o.normalized()
			if d.dot(o) < 0.0:
				# o ponto de reunião está "atrás" do prédio em relação à base: sai pelo lado de fora
				d = o
	return d


## Ponto de saída das unidades produzidas (borda do prédio voltada para o ponto de reunião).
func get_spawn_point() -> Vector3:
	var d := get_spawn_dir()
	var p := global_position + d * (radius + 1.6)
	p.y = 0.0
	return p


## Yaw do prédio (frente = frente da base).
func facing_yaw() -> float:
	if hub != null and is_instance_valid(hub):
		return hub.facing
	return rotation.y


func refresh_stats() -> void:
	_apply_stats(true)


func get_queue_count() -> int:
	return queue.size()


# --------------------------------------------------------------------- interno

func _rally_target() -> Vector3:
	if hub != null and is_instance_valid(hub):
		hub.ensure_rally()
		return hub.rally_point
	return global_position + Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * 10.0


func _build_speed() -> float:
	var p := get_player()
	if p == null:
		return 1.0
	return maxf(0.1, p.get_mod("build_speed", "building"))


## Recalcula vida/escudo/regeneração a partir da definição, tier e modificadores do jogador.
func _apply_stats(keep_ratio: bool) -> void:
	var ratio := 1.0
	if keep_ratio and max_hp > 0.0:
		ratio = hp / max_hp
	var sh_ratio := 1.0
	if keep_ratio and max_shield > 0.0:
		sh_ratio = shield / max_shield
	var p := get_player()
	var hp_mod := 1.0
	var sh_mod := 1.0
	if p != null:
		hp_mod = p.get_mod("hp", "building")
		sh_mod = p.get_mod("shield", "building")
	var base_hp := float(def.get("hp", 1000.0))
	var base_sh := float(def.get("shield", 0.0))
	if tier >= 2:
		var up: Dictionary = def.get("upgrade", {})
		base_hp += float(up.get("hp_bonus", 0.0))
		base_sh += float(up.get("shield_bonus", 0.0))
	max_hp = maxf(base_hp * hp_mod * Balance.pace_struct_hp(), 1.0)
	hp = max_hp * ratio
	max_shield = base_sh * sh_mod
	shield = max_shield * sh_ratio
	shield_regen = float(def.get("shield_regen", 0.0)) * sh_mod
	if max_shield > 0.0 and shield_regen <= 0.0:
		shield_regen = max_shield * 0.04
	regen_out_of_combat = _field_repair_rate(p, max_hp)


## CET "Reparo de Campo": estruturas regeneram CET_FIELD_REPAIR × vida máxima por segundo.
static func _field_repair_rate(p: PlayerState, hp_max: float) -> float:
	if p == null:
		return 0.0
	var mech: Dictionary = p.faction.get("mechanic", {})
	if str(mech.get("id", "")) == "field_repair" or (mech.is_empty() and p.faction_id == "cet"):
		return Balance.CET_FIELD_REPAIR * hp_max
	return 0.0


func _late_init() -> void:
	_late_inited = true
	if game != null and game.pathfinder != null:
		game.pathfinder.set_blocked_circle(global_position, radius, true)
		_blocked = true


func tick(delta: float) -> void:
	super.tick(delta)
	if not alive:
		return
	if not _late_inited:
		_late_init()
	if _flash_cd > 0.0:
		_flash_cd -= delta
	if hp < _last_hp - 0.05 and _flash_cd <= 0.0 and model != null and visible_to_local:
		Models.flash(model, Color(1, 1, 1), 0.08)
		_flash_cd = 0.18
	_last_hp = hp
	_fx_timer -= delta
	if _fx_timer <= 0.0:
		_fx_timer = 0.5
		Building.damage_fx_update(self, maxf(radius * 0.5, 1.0))
	if state == State.CONSTRUCTING:
		_tick_construction(delta)
		return
	var speed := _build_speed()
	if upgrading:
		upgrade_progress += delta * speed / _upgrade_total
		if upgrade_progress >= 1.0:
			_finish_upgrade()
		return
	if is_stunned():
		return
	if not queue.is_empty():
		var item: Dictionary = queue[0]
		item["time_left"] = float(item["time_left"]) - delta * speed
		if float(item["time_left"]) <= 0.0:
			queue.remove_at(0)
			_finish_unit(item)
	if not research_queue.is_empty():
		var rit: Dictionary = research_queue[0]
		rit["time_left"] = float(rit["time_left"]) - delta * speed
		if float(rit["time_left"]) <= 0.0:
			research_queue.remove_at(0)
			_finish_research(rit)


func _tick_construction(delta: float) -> void:
	var total := maxf(float(def.get("build_time", 20.0)) * Balance.pace_time(), 0.5)
	var dp := delta * _build_speed() / total
	var prev := build_progress
	build_progress = minf(1.0, build_progress + dp)
	# a vida cresce junto com a construção (mantém o dano já sofrido)
	hp = minf(max_hp, hp + max_hp * 0.9 * (build_progress - prev))
	if model != null and (build_progress - _last_look >= 0.02 or build_progress >= 1.0):
		_last_look = build_progress
		Models.set_construction_look(model, build_progress)
	if build_progress >= 1.0:
		_finish_construction()


func _finish_construction() -> void:
	state = State.READY
	build_progress = 1.0
	if model != null:
		Models.set_visual_tier(model, tier)
		Models.set_construction_look(model, 1.0)
	if game != null:
		game.on_building_completed(self)
	var p := get_player()
	if p != null:
		p.recompute_income()
	# o som "build_complete" é tocado pelo Game.on_building_completed (dono local)
	Building.notify_local(self, "%s concluído" % display_name, "good")


func _finish_upgrade() -> void:
	upgrading = false
	upgrade_progress = 1.0
	var old_max := max_hp
	var old_hp := hp
	tier = 2
	_apply_stats(true)
	hp = minf(max_hp, old_hp + (max_hp - old_max))
	if model != null:
		Models.set_visual_tier(model, tier)
	var p := get_player()
	if p != null:
		p.recompute_income()
	EventBus.building_upgraded.emit(self, tier)
	if Building.is_local_owner(self):
		Sfx.play("upgrade_complete")
		var up: Dictionary = def.get("upgrade", {})
		var extra := str(up.get("desc", ""))
		var msg := "%s melhorado para o nível 2" % display_name
		if extra != "":
			msg += " — %s" % extra
		Building.notify_local(self, msg, "good")


func _finish_unit(item: Dictionary) -> void:
	var uid := str(item.get("unit_id", ""))
	var pop_n := int(item.get("pop", 0))
	var p := get_player()
	var dir := get_spawn_dir()
	var u: Unit = null
	if game != null:
		u = game.spawn_unit(owner_id, uid, get_spawn_point(), C.yaw_to(dir))
	if u == null:
		# falha ao gerar: devolve custo e população para não travar o jogador
		if p != null:
			p.refund(item.get("cost", {}), pop_n)
		return
	u.set_meta("pop", pop_n)
	_spawn_count += 1
	var rp := _rally_target()
	var ang := float(_spawn_count) * 2.4
	var off := Vector3(cos(ang), 0.0, sin(ang)) * (1.2 + 0.7 * float(_spawn_count % 4))
	var dest := rp + off
	if C.dist2d(dest, u.global_position) > 2.5:
		u.order_move(dest)
	EventBus.unit_produced.emit(self, u)
	if Building.is_local_owner(self):
		var udef: Dictionary = GameDB.get_unit(faction_id, uid)
		Building.notify_local(self, "Unidade pronta: %s" % str(udef.get("name", uid)), "good")
		Sfx.play("unit_ready")


func _finish_research(item: Dictionary) -> void:
	var uid := str(item.get("upgrade_id", ""))
	var p := get_player()
	if p != null:
		var udef: Dictionary = GameDB.get_upgrade(faction_id, uid)
		p.apply_upgrade(uid, udef)
		p.researching.erase(uid)
		if Building.is_local_owner(self):
			Sfx.play("research_complete")
			Building.notify_local(self, "Pesquisa concluída: %s" % str(udef.get("name", uid)), "good")


func _on_death(_killer: Entity) -> void:
	var p := get_player()
	var recycled := bool(get_meta("recycled", false))
	# fila de produção: pop sempre liberado; custo devolvido para itens não iniciados (ou tudo se reciclado)
	for i in queue.size():
		var it: Dictionary = queue[i]
		var pop_n := int(it.get("pop", 0))
		if p != null:
			if i > 0 or recycled:
				p.refund(it.get("cost", {}), pop_n)
			else:
				p.release_pop(pop_n)
	queue.clear()
	for i in research_queue.size():
		var rit: Dictionary = research_queue[i]
		if p != null:
			p.researching.erase(str(rit.get("upgrade_id", "")))
			if i > 0 or recycled:
				p.refund(rit.get("cost", {}), 0)
	research_queue.clear()
	if _blocked and game != null and game.pathfinder != null:
		game.pathfinder.set_blocked_circle(global_position, radius, false)
		_blocked = false
	if slot != null and is_instance_valid(slot):
		if slot.building == self:
			slot.building = null
		slot.refresh_visual()
	if p != null and game != null and not game.is_over:
		p.recompute_income()
		p.recompute_pop_cap()


# --------------------------------------------------------------- helpers estáticos

## O dono da entidade é o jogador humano local (feedback sonoro/notificações só para ele)?
static func is_local_owner(ent: Entity) -> bool:
	if ent == null or ent.game == null or MatchConfig.spectator:
		return false
	var lp: PlayerState = ent.game.get_local_player()
	return lp != null and lp.id == ent.owner_id


## Notificação para o dono quando ele é o jogador local.
static func notify_local(ent: Entity, text: String, kind: String = "info") -> void:
	if is_local_owner(ent):
		ent.game.notify(ent.owner_id, text, kind, ent.global_position)


static var _fx_smoke_mat: StandardMaterial3D = null
static var _fx_fire_mat: StandardMaterial3D = null


static func _fx_material(fire: bool) -> StandardMaterial3D:
	if fire:
		if _fx_fire_mat == null:
			_fx_fire_mat = StandardMaterial3D.new()
			_fx_fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_fx_fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_fx_fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			_fx_fire_mat.vertex_color_use_as_albedo = true
			_fx_fire_mat.albedo_color = Color(1, 1, 1, 1)
		return _fx_fire_mat
	if _fx_smoke_mat == null:
		_fx_smoke_mat = StandardMaterial3D.new()
		_fx_smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_fx_smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fx_smoke_mat.vertex_color_use_as_albedo = true
		_fx_smoke_mat.vertex_color_is_srgb = true
		_fx_smoke_mat.albedo_color = Color(1, 1, 1, 1)
	return _fx_smoke_mat


static func _make_particles(fire: bool, size: float) -> CPUParticles3D:
	var ps := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = _fx_material(fire)
	ps.mesh = mesh
	ps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ps.local_coords = false
	ps.emitting = false
	ps.direction = Vector3.UP
	ps.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	ps.emission_sphere_radius = size * 0.45
	var g := Gradient.new()
	if fire:
		ps.amount = 10
		ps.lifetime = 0.8
		ps.spread = 25.0
		ps.initial_velocity_min = 0.8
		ps.initial_velocity_max = 2.0
		ps.gravity = Vector3(0, 1.5, 0)
		ps.scale_amount_min = size * 0.35
		ps.scale_amount_max = size * 0.7
		g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		g.colors = PackedColorArray([Color(1.0, 0.85, 0.35, 0.9), Color(1.0, 0.4, 0.1, 0.6), Color(0.6, 0.1, 0.0, 0.0)])
	else:
		ps.amount = 12
		ps.lifetime = 2.4
		ps.spread = 20.0
		ps.initial_velocity_min = 1.0
		ps.initial_velocity_max = 2.2
		ps.gravity = Vector3(0, 1.0, 0)
		ps.scale_amount_min = size * 0.5
		ps.scale_amount_max = size * 1.1
		g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		g.colors = PackedColorArray([Color(0.10, 0.10, 0.10, 0.0), Color(0.16, 0.16, 0.17, 0.7), Color(0.30, 0.30, 0.32, 0.0)])
	ps.color_ramp = g
	return ps


## Fumaça (vida < 50%) e fogo (< 25%) sobre estruturas danificadas. Barato: ~2x/s; não faz nada em headless.
static func damage_fx_update(ent: Entity, size: float) -> void:
	if DisplayServer.get_name() == "headless" or not is_instance_valid(ent) or not ent.alive:
		return
	var ratio := ent.get_hp_ratio()
	var lvl := 0
	if ratio < 0.25:
		lvl = 2
	elif ratio < 0.5:
		lvl = 1
	var fx: Node3D = null
	if ent.has_meta("dmg_fx"):
		fx = ent.get_meta("dmg_fx") as Node3D
		if fx != null and not is_instance_valid(fx):
			fx = null
	if fx == null:
		if lvl == 0:
			return
		fx = Node3D.new()
		fx.name = "DamageFx"
		fx.position = Vector3(0.0, maxf(ent.height * 0.65, 1.5), 0.0)
		var smoke := _make_particles(false, size)
		smoke.name = "Smoke"
		fx.add_child(smoke)
		var fire := _make_particles(true, size)
		fire.name = "Fire"
		fx.add_child(fire)
		ent.add_child(fx)
		ent.set_meta("dmg_fx", fx)
		ent.set_meta("dmg_lvl", -1)
	fx.visible = ent.visible_to_local
	if int(ent.get_meta("dmg_lvl", -1)) == lvl:
		return
	ent.set_meta("dmg_lvl", lvl)
	var sm := fx.get_node_or_null("Smoke") as CPUParticles3D
	var fi := fx.get_node_or_null("Fire") as CPUParticles3D
	if sm != null:
		sm.emitting = lvl >= 1
	if fi != null:
		fi.emitting = lvl >= 2
