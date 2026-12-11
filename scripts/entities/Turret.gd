class_name Turret
extends Entity
## Torreta defensiva num TurretSlot. OWNER: agente buildings.
## kind = C.Kind.TURRET, uclass = C.UClass.BUILDING. Constrói em def.build_time; adquire alvos a cada ~0.25 s
## (game.find_nearest_enemy) e dispara via game.effects.fire. Nó "Head" do visual gira suavemente para o alvo.
## Tier 2 (def.upgrade): troca a arma por def.upgrade.weapon, aumenta a vida e renomeia (def.upgrade.name).

## Velocidade de giro do nó "Head" (rad/s).
const HEAD_TURN_RATE := 5.0

var turret_id: String = ""
var hub: BaseHub = null
var tslot: TurretSlot = null
var tier: int = 1
var constructing: bool = true
var build_progress: float = 0.0
var upgrading: bool = false
var upgrade_progress: float = 0.0
var weapon: Dictionary = {}
var target: Entity = null
var attack_cd: float = 0.0
var invested: Dictionary = {"sup": 0, "ene": 0}

var _head: Node3D = null
var _head_base: Vector3 = Vector3.ZERO
var _recoil: float = 0.0
var _scan_cd: float = 0.0
var _upgrade_total: float = 1.0
var _late_inited: bool = false
var _blocked: bool = false
var _last_look: float = -1.0
var _last_hp: float = 0.0
var _flash_cd: float = 0.0
var _fx_timer: float = 0.0
var _idle_phase: float = 0.0


func setup_turret(p_game: Game, pid: int, p_turret_id: String, p_def: Dictionary, p_hub: BaseHub, p_tslot: TurretSlot, instant: bool = false) -> void:
	turret_id = p_turret_id
	hub = p_hub
	tslot = p_tslot
	init_entity(p_game, pid, p_turret_id, p_def, C.Kind.TURRET, C.UClass.BUILDING)
	radius = float(def.get("radius", 1.8))
	height = float(def.get("height", 3.0))
	vision = float(def.get("vision", 28.0))
	tier = 1
	_apply_stats(false)
	var p := get_player()
	var col: Color = p.color if p != null else Color.WHITE
	model = Models.create_turret_visual(faction_id, def, col)
	if model != null:
		add_child(model)
		_head = model.find_child("Head", true, false) as Node3D
		if _head != null:
			_head_base = _head.position
	var base_cost: Dictionary = def.get("cost", {})
	var paid: Dictionary = base_cost
	if p != null:
		paid = p.get_cost(base_cost, "turret")
	invested = {"sup": int(paid.get("sup", 0)), "ene": int(paid.get("ene", 0))}
	_idle_phase = float(get_instance_id() % 628) * 0.01
	_scan_cd = float(get_instance_id() % 10) * 0.03
	if hub != null and is_instance_valid(hub):
		rotation.y = hub.facing
	if tslot != null and is_instance_valid(tslot):
		tslot.turret = self
		if tslot.is_inside_tree():
			position = tslot.global_position
		tslot.refresh_visual()
	if instant:
		constructing = false
		build_progress = 1.0
		hp = max_hp
		if model != null:
			Models.set_visual_tier(model, tier)
			Models.set_construction_look(model, 1.0)
	else:
		constructing = true
		build_progress = 0.0
		hp = max_hp * 0.1
		if model != null:
			Models.set_construction_look(model, 0.0)
		if Building.is_local_owner(self):
			Sfx.play("build_start")
	_last_hp = hp


func is_ready() -> bool:
	return not constructing


func can_upgrade() -> bool:
	if not alive or constructing or upgrading or tier >= 2:
		return false
	var up: Dictionary = def.get("upgrade", {})
	return not up.is_empty()


## Inicia a melhoria para o tier 2 (custo já pago pelo Commands).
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
		up_cost = p.get_cost(up_cost, "turret")
	invested["sup"] = int(invested.get("sup", 0)) + int(up_cost.get("sup", 0))
	invested["ene"] = int(invested.get("ene", 0)) + int(up_cost.get("ene", 0))
	if Building.is_local_owner(self):
		Sfx.play("build_start")


## Progresso da construção ou da melhoria; 1.0 quando estável.
func get_progress() -> float:
	if constructing:
		return build_progress
	if upgrading:
		return upgrade_progress
	return 1.0


func refresh_stats() -> void:
	_apply_stats(true)


func get_range() -> float:
	return float(weapon.get("range", 20.0))


# --------------------------------------------------------------------- interno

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
	var rng_mod := 1.0
	var cd_mod := 1.0
	if p != null:
		hp_mod = p.get_mod("hp", "turret")
		sh_mod = p.get_mod("shield", "turret")
		rng_mod = p.get_mod("range", "turret")
		cd_mod = p.get_mod("cooldown", "turret")
	var base_hp := float(def.get("hp", 1000.0))
	var base_sh := float(def.get("shield", 0.0))
	var w: Dictionary = def.get("weapon", {})
	if tier >= 2:
		var up: Dictionary = def.get("upgrade", {})
		base_hp += float(up.get("hp_bonus", 0.0))
		var uw: Dictionary = up.get("weapon", {})
		if not uw.is_empty():
			w = uw
	max_hp = maxf(base_hp * hp_mod * Balance.pace_struct_hp(), 1.0)
	hp = max_hp * ratio
	max_shield = base_sh * sh_mod
	shield = max_shield * sh_ratio
	shield_regen = float(def.get("shield_regen", 0.0)) * sh_mod
	if max_shield > 0.0 and shield_regen <= 0.0:
		shield_regen = max_shield * 0.04
	regen_out_of_combat = Building._field_repair_rate(p, max_hp)
	weapon = w.duplicate()
	weapon["range"] = float(w.get("range", 20.0)) * rng_mod
	weapon["cooldown"] = maxf(float(w.get("cooldown", 1.0)) * cd_mod, 0.05)


func _build_speed() -> float:
	var p := get_player()
	if p == null:
		return 1.0
	return maxf(0.1, p.get_mod("build_speed", "building"))


func _late_init() -> void:
	_late_inited = true
	if game != null and game.pathfinder != null:
		game.pathfinder.set_blocked_circle(global_position, radius * 0.9, true)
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
		Building.damage_fx_update(self, 0.9)
	if constructing:
		var total := maxf(float(def.get("build_time", 15.0)) * Balance.pace_time(), 0.5)
		var prev := build_progress
		build_progress = minf(1.0, build_progress + delta * _build_speed() / total)
		hp = minf(max_hp, hp + max_hp * 0.9 * (build_progress - prev))
		if model != null and (build_progress - _last_look >= 0.02 or build_progress >= 1.0):
			_last_look = build_progress
			Models.set_construction_look(model, build_progress)
		if build_progress >= 1.0:
			_finish_construction()
		return
	if upgrading:
		upgrade_progress += delta * _build_speed() / _upgrade_total
		if upgrade_progress >= 1.0:
			_finish_upgrade()
	if is_stunned():
		return
	attack_cd -= delta
	_scan_cd -= delta
	_update_target()
	var aligned := _aim(delta)
	if _recoil > 0.0:
		_recoil = maxf(0.0, _recoil - delta * 6.0)
		if _head != null:
			var yaw := _head.rotation.y
			_head.position = _head_base - Vector3(sin(yaw), 0.0, cos(yaw)) * (0.22 * _recoil)
	if target != null and aligned and attack_cd <= 0.0:
		_fire()


## O alvo ainda pode ser atingido (vivo, no alcance, não abaixo do alcance mínimo)?
func _target_ok(t: Entity) -> bool:
	if t == null or not is_instance_valid(t) or not t.alive:
		return false
	if not CombatRules.can_weapon_hit(weapon, t):
		return false
	var d := t.edge_distance_to(global_position)
	if d > float(weapon.get("range", 20.0)) + 0.5:
		return false
	return d >= float(weapon.get("min_range", 0.0))


func _update_target() -> void:
	if target != null and not _target_ok(target):
		target = null
	if _scan_cd > 0.0 or game == null:
		return
	_scan_cd = 0.25 + float(entity_id % 6) * 0.01
	var best: Entity = game.find_nearest_enemy(owner_id, global_position, float(weapon.get("range", 20.0)), bool(weapon.get("hits_air", true)), bool(weapon.get("hits_ground", true)))
	if best != null and _target_ok(best):
		target = best
	elif target != null and not game.is_visible_to(owner_id, target.global_position):
		target = null


## Gira o nó Head suavemente. Retorna true se está alinhado ao alvo (ou não há Head).
func _aim(delta: float) -> bool:
	if _head == null or not is_instance_valid(_head):
		return true
	var par := _head.get_parent_node_3d()
	var par_yaw := par.global_rotation.y if par != null else 0.0
	var desired_world := 0.0
	if target != null and is_instance_valid(target):
		var d := target.global_position - _head.global_position
		desired_world = atan2(d.x, d.z)
	else:
		# ocioso: varre devagar em torno da frente da base
		var f := hub.facing if hub != null and is_instance_valid(hub) else 0.0
		desired_world = f + sin(game.elapsed * 0.45 + _idle_phase) * 0.7 if game != null else f
	var diff := wrapf(desired_world - par_yaw - _head.rotation.y, -PI, PI)
	var step := HEAD_TURN_RATE * delta
	if target == null:
		step *= 0.25
	_head.rotation.y += clampf(diff, -step, step)
	return target != null and absf(diff) <= step + 0.12


func _muzzle_pos() -> Vector3:
	if _head != null and is_instance_valid(_head):
		var fwd := _head.global_transform.basis * Vector3(0.0, 0.0, 1.0)
		return _head.global_position + fwd.normalized() * 1.3 + Vector3(0.0, 0.25, 0.0)
	return global_position + Vector3(0.0, height * 0.8, 0.0)


func _fire() -> void:
	if game == null or game.effects == null or target == null:
		return
	var p := get_player()
	var dmg_mult := get_status_mult("damage")
	if p != null:
		dmg_mult *= p.get_mod("damage", "turret")
	var dmg := float(weapon.get("damage", 10.0)) * dmg_mult
	game.effects.fire(self, target, weapon, dmg, _muzzle_pos())
	attack_cd = float(weapon.get("cooldown", 1.0)) / maxf(get_status_mult("attack_speed"), 0.1)
	_recoil = 1.0


func _finish_construction() -> void:
	constructing = false
	build_progress = 1.0
	if model != null:
		Models.set_visual_tier(model, tier)
		Models.set_construction_look(model, 1.0)
	if game != null:
		game.on_building_completed(self)
	# o som "build_complete" é tocado pelo Game.on_building_completed (dono local)
	Building.notify_local(self, "%s concluída" % display_name, "good")


func _finish_upgrade() -> void:
	upgrading = false
	upgrade_progress = 1.0
	var old_max := max_hp
	var old_hp := hp
	tier = 2
	var up: Dictionary = def.get("upgrade", {})
	var new_name := str(up.get("name", ""))
	if new_name != "":
		display_name = new_name
	_apply_stats(true)
	hp = minf(max_hp, old_hp + (max_hp - old_max))
	if model != null:
		Models.set_visual_tier(model, tier)
	EventBus.building_upgraded.emit(self, tier)
	if Building.is_local_owner(self):
		Sfx.play("upgrade_complete")
		Building.notify_local(self, "Torreta melhorada: %s" % display_name, "good")


func _on_death(_killer: Entity) -> void:
	target = null
	if _blocked and game != null and game.pathfinder != null:
		game.pathfinder.set_blocked_circle(global_position, radius * 0.9, false)
		_blocked = false
	if tslot != null and is_instance_valid(tslot):
		if tslot.turret == self:
			tslot.turret = null
		tslot.refresh_visual()
