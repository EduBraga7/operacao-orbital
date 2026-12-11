class_name BaseHub
extends Entity
## Base Central (principal ou expansão) com slots fixos de construção e slots de torreta.
## OWNER: agente buildings.
## Dados: GameDB.get_hub(faction) -> {"name", "hp", "shield", "vision", "radius", "levels": [...],
##   "expansion": {...}, "turret_slots": 2, "model"}  (ver §Esquemas).
## Layout: BuildSlots em arco ao redor da base (anel ~13 m principal / ~11 m expansão) com uma abertura na frente
## (faixa de saída/reunião) e TurretSlots nos flancos dianteiros (~10 / ~9 m), orientados por `facing`
## (direção ao centro do mapa). Os slots são filhos do nó da base (que NÃO é rotacionado; só o modelo gira).
## Slots desbloqueados = levels[level-1].slots. Expansões: max_level = expansion.max_level, slots = expansion.slots[level-1].
## Índices dos slots: ordenados por proximidade da frente, alternando direita/esquerda (nível 1 = 4 slots simétricos).
## Ao morrer: destrói prédios e torretas dos slots, libera o ExpansionSite (se houver), recalcula renda/pop.

## Ângulo (relativo à frente) do primeiro slot — define a largura da abertura frontal.
const FRONT_GAP := deg_to_rad(68.0)
const MAIN_RING := 13.0
const EXP_RING := 11.0
const MAIN_TURRET_RING := 10.0
const EXP_TURRET_RING := 9.0
const RALLY_DISTANCE := 18.0

var hub_def: Dictionary = {}
var level: int = 1
var is_main: bool = false
var facing: float = 0.0
var slots: Array[BuildSlot] = []
var turret_slots: Array[TurretSlot] = []
var rally_point: Vector3 = Vector3.ZERO
var site: ExpansionSite = null
var constructing: bool = false
var build_progress: float = 1.0
var upgrading: bool = false
var upgrade_progress: float = 0.0

var _xdef: Dictionary = {}
var _slot_angles: Array[float] = []
var _turret_angles: Array[float] = []
var _slot_ring: float = MAIN_RING
var _t_ring: float = MAIN_TURRET_RING
var _upgrade_total: float = 1.0
var _late_inited: bool = false
var _rally_ready: bool = false
var _blocked: bool = false
var _last_look: float = -1.0
var _last_hp: float = 0.0
var _flash_cd: float = 0.0
var _fx_timer: float = 0.0


## facing: yaw (rad) da frente da base. constructing=true para expansões recém-pedidas.
func setup_hub(p_game: Game, pid: int, p_hub_def: Dictionary, p_is_main: bool, p_facing: float, p_site: ExpansionSite = null, p_constructing: bool = false) -> void:
	hub_def = p_hub_def
	is_main = p_is_main
	facing = p_facing
	site = p_site
	level = 1
	constructing = p_constructing and not p_is_main
	build_progress = 0.0 if constructing else 1.0
	_xdef = hub_def.get("expansion", {})
	var d: Dictionary = hub_def.duplicate()
	if not is_main:
		d["name"] = str(_xdef.get("name", "Base de Expansão"))
		d["hp"] = _xdef.get("hp", hub_def.get("hp", 2500))
		d["cost"] = _xdef.get("cost", {})
	init_entity(p_game, pid, "hub" if is_main else "expansion", d, C.Kind.HUB, C.UClass.BUILDING)
	if value <= 0.0:
		value = 800.0
	radius = float(hub_def.get("radius", 7.0))
	if not is_main:
		radius = float(_xdef.get("radius", radius * 0.8))
	height = float(hub_def.get("height", 7.0 if is_main else 5.5))
	vision = float(hub_def.get("vision", 32.0))
	_slot_ring = MAIN_RING if is_main else EXP_RING
	_t_ring = MAIN_TURRET_RING if is_main else EXP_TURRET_RING
	_apply_stats(false)
	if constructing:
		hp = max_hp * 0.1
	_last_hp = hp

	var p := get_player()
	var col: Color = p.color if p != null else Color.WHITE
	model = Models.create_hub_visual(faction_id, hub_def, col, is_main)
	if model != null:
		add_child(model)
		model.rotation.y = facing
		Models.set_visual_tier(model, level)
		if constructing:
			Models.set_construction_look(model, 0.0)

	_build_layout()
	if site != null and is_instance_valid(site):
		site.set_hub(self)
	if constructing and Building.is_local_owner(self):
		Sfx.play("build_start")


func is_ready() -> bool:
	return not constructing


func get_max_level() -> int:
	if is_main:
		var lv: Array = hub_def.get("levels", [])
		return maxi(lv.size(), 1)
	return maxi(int(_xdef.get("max_level", 2)), 1)


func get_unlocked_slot_count() -> int:
	if constructing:
		return 0
	var n := 0
	if is_main:
		n = int(_level_data(level).get("slots", 4))
	else:
		var arr: Array = _xdef.get("slots", [3, 4])
		if arr.is_empty():
			n = 3
		else:
			n = int(arr[clampi(level - 1, 0, arr.size() - 1)])
	return mini(n, slots.size())


func get_free_slots() -> Array[BuildSlot]:
	var out: Array[BuildSlot] = []
	var n := get_unlocked_slot_count()
	for s in slots:
		if is_instance_valid(s) and s.index < n and s.is_empty():
			out.append(s)
	return out


## Prédios prontos/construindo nos slots.
func get_buildings() -> Array[Building]:
	var out: Array[Building] = []
	for s in slots:
		if is_instance_valid(s) and not s.is_empty() and s.building.alive:
			out.append(s.building)
	return out


func get_turrets() -> Array[Turret]:
	var out: Array[Turret] = []
	for ts in turret_slots:
		if is_instance_valid(ts) and not ts.is_empty() and ts.turret.alive:
			out.append(ts.turret)
	return out


## {"level": int, "cost": Dictionary, "time": float, "slots": int, "pop": int, "desc": String} ou {} se no máximo.
func get_next_level_info() -> Dictionary:
	if level >= get_max_level():
		return {}
	var nl := level + 1
	var info: Dictionary = {}
	if is_main:
		var ld := _level_data(nl)
		var cur := _level_data(level)
		var inc: Dictionary = ld.get("income", {})
		var cinc: Dictionary = cur.get("income", {})
		info = {
			"level": nl,
			"cost": ld.get("cost", {}),
			"time": float(ld.get("time", 45.0)) * Balance.pace_time(),
			"slots": int(ld.get("slots", 4)),
			"pop": int(ld.get("pop", 40)),
		}
		var parts: Array[String] = []
		var dslots := int(ld.get("slots", 4)) - int(cur.get("slots", 4))
		if dslots > 0:
			parts.append("+%d slot%s de construção (%d no total)" % [dslots, "s" if dslots > 1 else "", int(ld.get("slots", 4))])
		parts.append("população máxima %d" % int(ld.get("pop", 40)))
		var dsup := float(inc.get("sup", 0.0)) - float(cinc.get("sup", 0.0))
		var dene := float(inc.get("ene", 0.0)) - float(cinc.get("ene", 0.0))
		if dsup > 0.0 or dene > 0.0:
			var rent: Array[String] = []
			if dsup > 0.0:
				rent.append("+%s S/s" % _fmt_num(dsup))
			if dene > 0.0:
				rent.append("+%s E/s" % _fmt_num(dene))
			parts.append("renda " + " ".join(rent))
		parts.append("+%d Ponto de Líder" % Balance.LP_HUB_LEVEL_BONUS)
		var tier_unlock := str(ld.get("desc", ""))
		if tier_unlock == "":
			tier_unlock = _tier_unlock_text(nl)
		if tier_unlock != "":
			parts.append(tier_unlock)
		info["desc"] = "Nível %d: %s" % [nl, ", ".join(parts)]
	else:
		var arr: Array = _xdef.get("slots", [3, 4])
		var ns := int(arr[clampi(nl - 1, 0, arr.size() - 1)]) if not arr.is_empty() else 4
		var cs := int(arr[clampi(level - 1, 0, arr.size() - 1)]) if not arr.is_empty() else 3
		var ninc := _expansion_income(nl)
		info = {
			"level": nl,
			"cost": _xdef.get("upgrade_cost", {}),
			"time": float(_xdef.get("upgrade_time", 40.0)) * Balance.pace_time(),
			"slots": ns,
			"pop": Balance.POP_PER_EXPANSION,
		}
		var parts2: Array[String] = []
		if ns > cs:
			parts2.append("+%d slot de construção (%d no total)" % [ns - cs, ns])
		parts2.append("renda %s S/s e %s E/s" % [_fmt_num(float(ninc.get("sup", 0.0))), _fmt_num(float(ninc.get("ene", 0.0)))])
		info["desc"] = "Nível %d: %s" % [nl, ", ".join(parts2)]
	return info


func can_upgrade() -> bool:
	return alive and not constructing and not upgrading and level < get_max_level()


## Inicia a melhoria de nível (custo já pago pelo Commands). Slots novos liberam ao concluir.
func start_upgrade() -> void:
	if not can_upgrade():
		return
	var info := get_next_level_info()
	if info.is_empty():
		return
	upgrading = true
	upgrade_progress = 0.0
	_upgrade_total = maxf(float(info.get("time", 40.0)), 1.0)
	if Building.is_local_owner(self):
		Sfx.play("build_start")


## Renda própria da base: levels[level-1].income (expansões: expansion.income) — 0 se em construção.
func get_income() -> Dictionary:
	if constructing:
		return {"sup": 0.0, "ene": 0.0}
	var inc: Dictionary
	if is_main:
		inc = _level_data(level).get("income", {})
	else:
		inc = _expansion_income(level)
	return {"sup": float(inc.get("sup", 0.0)), "ene": float(inc.get("ene", 0.0))}


## Contribuição para o limite de população.
func get_pop_contribution() -> int:
	if constructing:
		return 0
	if is_main:
		return int(_level_data(level).get("pop", 40))
	return Balance.POP_PER_EXPANSION


## Progresso da construção (expansão) ou da melhoria de nível; 1.0 quando estável.
func get_progress() -> float:
	if constructing:
		return build_progress
	if upgrading:
		return upgrade_progress
	return 1.0


# ----------------------------------------------------------------- geometria

## Frente da base (vetor unitário XZ).
func get_forward() -> Vector3:
	return Vector3(sin(facing), 0.0, cos(facing))


## Posição local (relativa à base) do slot de construção `i`.
func get_slot_local_pos(i: int) -> Vector3:
	var a := facing + (_slot_angles[i] if i >= 0 and i < _slot_angles.size() else 0.0)
	return Vector3(sin(a), 0.0, cos(a)) * _slot_ring


func get_turret_slot_local_pos(i: int) -> Vector3:
	var a := facing + (_turret_angles[i] if i >= 0 and i < _turret_angles.size() else 0.0)
	return Vector3(sin(a), 0.0, cos(a)) * _t_ring


## Nível da base exigido para liberar o slot de índice i (1 = já no início).
func get_slot_required_level(i: int) -> int:
	if is_main:
		var arr: Array = hub_def.get("levels", [])
		for k in arr.size():
			var ld: Dictionary = arr[k]
			if int(ld.get("slots", 4)) > i:
				return k + 1
	else:
		var sarr: Array = _xdef.get("slots", [3, 4])
		for k in sarr.size():
			if int(sarr[k]) > i:
				return k + 1
	return 1


## Ponto de reunião padrão (18 m à frente) — definido de forma preguiçosa porque a posição só existe após o spawn.
func ensure_rally() -> void:
	if _rally_ready:
		return
	_rally_ready = true
	if rally_point == Vector3.ZERO:
		rally_point = C.flat(global_position) + get_forward() * RALLY_DISTANCE


## Define o ponto de reunião manualmente.
func set_rally_point(pos: Vector3) -> void:
	_rally_ready = true
	rally_point = Vector3(pos.x, 0.0, pos.z)


## Slot de construção mais próximo (distância 2D) de uma posição do mundo dentro de max_dist (ou null).
func get_slot_near(world_pos: Vector3, max_dist: float = 99.0) -> BuildSlot:
	var best: BuildSlot = null
	var bd := max_dist * max_dist
	for s in slots:
		if not is_instance_valid(s):
			continue
		var d2 := C.dist2d_sq(s.global_position, world_pos)
		if d2 < bd:
			bd = d2
			best = s
	return best


# ------------------------------------------------------------------ interno

func _level_data(lv: int) -> Dictionary:
	var arr: Array = hub_def.get("levels", [])
	if arr.is_empty():
		return {}
	return arr[clampi(lv - 1, 0, arr.size() - 1)]


## Renda da expansão no nível lv: expansion.income (nível 1), +50% por nível extra (ou expansion.income_levels[lv-1]).
func _expansion_income(lv: int) -> Dictionary:
	var levels: Array = _xdef.get("income_levels", [])
	if not levels.is_empty():
		return levels[clampi(lv - 1, 0, levels.size() - 1)]
	var base: Dictionary = _xdef.get("income", {})
	var m := 1.0 + 0.5 * float(maxi(lv - 1, 0))
	return {"sup": float(base.get("sup", 0.0)) * m, "ene": float(base.get("ene", 0.0)) * m}


static func _fmt_num(v: float) -> String:
	if absf(v - roundf(v)) < 0.05:
		return str(int(roundf(v)))
	return "%.1f" % v


func _tier_unlock_text(nl: int) -> String:
	if not is_main:
		return ""
	if nl == 2:
		return "libera unidades e prédios avançados"
	if nl >= 3:
		return "libera as unidades de elite"
	return ""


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
	var base_hp := float(hub_def.get("hp", 4000.0))
	var base_sh := float(hub_def.get("shield", 0.0))
	var base_reg := float(hub_def.get("shield_regen", 0.0))
	if not is_main:
		base_hp = float(_xdef.get("hp", base_hp * 0.6))
		base_sh = float(_xdef.get("shield", base_sh * 0.6))
		base_reg = float(_xdef.get("shield_regen", base_reg * 0.6))
	max_hp = maxf(base_hp * hp_mod * Balance.pace_struct_hp(), 1.0)
	hp = max_hp * ratio
	max_shield = base_sh * sh_mod
	shield = max_shield * sh_ratio
	shield_regen = base_reg * sh_mod
	if max_shield > 0.0 and shield_regen <= 0.0:
		shield_regen = max_shield * 0.03
	regen_out_of_combat = Building._field_repair_rate(p, max_hp)


func refresh_stats() -> void:
	_apply_stats(true)


## Cria os BuildSlots (máximo de slots) e TurretSlots ao redor da base.
func _build_layout() -> void:
	var n := 0
	if is_main:
		for i in range(1, get_max_level() + 1):
			n = maxi(n, int(_level_data(i).get("slots", 4)))
	else:
		var arr: Array = _xdef.get("slots", [3, 4])
		for v in arr:
			n = maxi(n, int(v))
	n = clampi(n, 1, 8)
	_slot_angles = _ordered_angles(n)
	var tn := clampi(int(hub_def.get("turret_slots", 2)), 0, 4)
	_turret_angles.clear()
	var ta: Array[float] = [deg_to_rad(38.0), deg_to_rad(-38.0), deg_to_rad(64.0), deg_to_rad(-64.0)]
	for i in tn:
		_turret_angles.append(ta[i])
	for i in n:
		var s := BuildSlot.new()
		slots.append(s)
		add_child(s)
		s.setup_slot(self, i)
	for i in tn:
		var ts := TurretSlot.new()
		turret_slots.append(ts)
		add_child(ts)
		ts.setup_slot(self, i)


static func _cmp_angle(a: float, b: float) -> bool:
	var da := minf(a, TAU - a)
	var db := minf(b, TAU - b)
	if absf(da - db) > 0.001:
		return da < db
	return a < b


## Ângulos relativos à frente (0..2π) para n slots, ordenados por proximidade da frente (direita primeiro).
static func _ordered_angles(n: int) -> Array[float]:
	var raw: Array[float] = []
	if n == 1:
		raw.append(PI)
	else:
		var span := TAU - 2.0 * FRONT_GAP
		for i in n:
			raw.append(FRONT_GAP + span * float(i) / float(n - 1))
	raw.sort_custom(_cmp_angle)
	return raw


func _refresh_slot_visuals() -> void:
	var n := get_unlocked_slot_count()
	for s in slots:
		if is_instance_valid(s):
			s.set_unlocked(s.index < n)
			s.refresh_visual()
	for ts in turret_slots:
		if is_instance_valid(ts):
			ts.set_unlocked(not constructing)
			ts.refresh_visual()


func _late_init() -> void:
	_late_inited = true
	ensure_rally()
	if game != null and game.pathfinder != null:
		game.pathfinder.set_blocked_circle(global_position, radius, true)
		_blocked = true
	_refresh_slot_visuals()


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
		Building.damage_fx_update(self, maxf(radius * 0.45, 1.0))
	var speed := 1.0
	var p := get_player()
	if p != null:
		speed = maxf(0.1, p.get_mod("build_speed", "building"))
	if constructing:
		var total := maxf(float(_xdef.get("build_time", 50.0)) * Balance.pace_time(), 1.0)
		var prev := build_progress
		build_progress = minf(1.0, build_progress + delta * speed / total)
		hp = minf(max_hp, hp + max_hp * 0.9 * (build_progress - prev))
		if model != null and (build_progress - _last_look >= 0.02 or build_progress >= 1.0):
			_last_look = build_progress
			Models.set_construction_look(model, build_progress)
		if build_progress >= 1.0:
			_finish_construction()
		return
	if upgrading:
		upgrade_progress += delta * speed / _upgrade_total
		if upgrade_progress >= 1.0:
			_finish_upgrade()


func _finish_construction() -> void:
	constructing = false
	build_progress = 1.0
	if model != null:
		Models.set_construction_look(model, 1.0)
		Models.set_visual_tier(model, level)
	if site != null and is_instance_valid(site):
		site.set_hub(self)
	_refresh_slot_visuals()
	if game != null:
		game.on_building_completed(self)
	var p := get_player()
	if p != null:
		p.recompute_income()
		p.recompute_pop_cap()
	# o som "build_complete" é tocado pelo Game.on_building_completed (dono local)
	Building.notify_local(self, "Nova base operacional", "good")


func _finish_upgrade() -> void:
	upgrading = false
	upgrade_progress = 1.0
	level += 1
	if model != null:
		Models.set_visual_tier(model, level)
	_refresh_slot_visuals()
	var p := get_player()
	if p != null:
		# +LP ao subir a base principal: concedido pelo Game via EventBus.building_upgraded (não duplicar aqui)
		p.recompute_income()
		p.recompute_pop_cap()
	EventBus.building_upgraded.emit(self, level)
	if Building.is_local_owner(self):
		Sfx.play("upgrade_complete")
		Building.notify_local(self, "Base melhorada para o nível %d" % level, "good")


func _on_death(_killer: Entity) -> void:
	for s in slots:
		if is_instance_valid(s) and not s.is_empty() and s.building.alive:
			s.building.die()
	for ts in turret_slots:
		if is_instance_valid(ts) and not ts.is_empty() and ts.turret.alive:
			ts.turret.die()
	if _blocked and game != null and game.pathfinder != null:
		game.pathfinder.set_blocked_circle(global_position, radius, false)
		_blocked = false
	if site != null and is_instance_valid(site) and site.hub == self:
		site.set_hub(null)
	var p := get_player()
	if p != null and game != null and not game.is_over:
		p.recompute_income()
		p.recompute_pop_cap()
