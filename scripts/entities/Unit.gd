class_name Unit
extends Entity
## Unidade móvel (infantaria em esquadrão, veículo, aeronave). OWNER: agente units.
##
## Movimento: terrestres seguem caminho do game.pathfinder (find_path) com suavização, separação suave entre
## unidades (game.query_radius) e sem entrar em células bloqueadas. Aeronaves voam a fly_height em linha reta
## (sem pathfinding), com separação, e fazem passes de ataque (strafe) ou pairam e orbitam o alvo.
## Rotação suave (C.yaw_to; frente do modelo = +Z).
## Combate: aquisição automática de alvo a cada ~0.3 s (escalonado por entity_id), preferindo alvos que a
## unidade counteia (pedra-papel-tesoura) e ameaças recentes; persegue com "coleira" quando ociosa.
## Dispara via game.effects.fire(...) quando alvo dentro de weapon.range + target.radius (+ próprio raio).
## Dano = weapon.damage * get_damage_mult() (melhorias, veterania, status, sinergia VS) e, para esquadrões,
## * (0.4 + 0.6 * fração de membros vivos).
## Habilidades: ver UnitAbilities.gd (12 tipos). Nunca são acionadas automaticamente por esta classe.

enum Order { IDLE, MOVE, ATTACK_MOVE, ATTACK, HOLD, CAPTURE, ABILITY }

const SCAN_INTERVAL := 0.3
const SEP_INTERVAL := 0.1
const REPATH_BUDGET := 10
## Orçamento de tempo de pathfinding por tick (µs), somado entre todas as unidades.
const REPATH_BUDGET_USEC := 3000
const MAX_QUEUE := 16

var unit_id: String = ""
var speed: float = 6.0
var turn_rate: float = 8.0
var squad_size: int = 1
var fly_height: float = 0.0
var can_capture: bool = false
## Arma (cópia de def.weapon com modificadores aplicados): ver §Esquema de arma.
var weapon: Dictionary = {}
## Habilidade (def.ability, pode ser vazia).
var ability: Dictionary = {}
var ability_cd: float = 0.0
var attack_cd: float = 0.0
var order: int = Order.IDLE
## Ordens enfileiradas (Shift): [{"type": Order, "pos": Vector3, "target": Entity}]
var order_queue: Array[Dictionary] = []
var move_target: Vector3 = Vector3.INF
var path: PackedVector3Array = PackedVector3Array()
var path_index: int = 0
var velocity: Vector3 = Vector3.ZERO
var target: Entity = null
var capture_target: CapturePoint = null
var veterancy: int = 0
var xp: float = 0.0
var kills: int = 0
## Modo de cerco (habilidade deploy_mode) ativo.
var deployed: bool = false
## > 0: tempo restante de vida (unidades temporárias).
var temporary_left: float = -1.0
## Posição de "guarda" quando ociosa (para voltar após perseguir).
var guard_pos: Vector3 = Vector3.INF

# --- extras públicos (ver relatório)
## Unidade que me invocou (drones): sigo e ajudo.
var carrier: Unit = null
## Drones invocados por mim (spawn_drones).
var drones: Array = []
## Efeitos contínuos de habilidade (cone, salva, aura) — ver UnitAbilities.
var fx_list: Array = []
## Canalização ativa (beam_channel) — vazio se não há.
var channel: Dictionary = {}
## > 0: em transição de modo cerco (sem mover/atirar).
var deploy_lock: float = 0.0

# --- estado interno
var _cls: String = "infantry"
var _has_weapon: bool = false
var _w_range: float = 10.0
var _w_min: float = 0.0
var _w_damage: float = 0.0
var _w_cd: float = 1.0
var _cd_mult: float = 1.0
var _adv: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0])
var _hits_air: bool = true
var _hits_ground: bool = true
var _mod_damage: float = 1.0
var _dep_range_mult: float = 1.0
var _dep_dmg_mult: float = 1.0
var _has_synergy: bool = false
var _synergy: float = 0.0
var _syn_t: float = 0.0
var _immobile: bool = false
var _accel: float = 20.0
var _first_tick: bool = true
var _now: float = 0.0

var _scan_t: float = 0.0
var _best_score: float = INF
var _forced: bool = false
var _engaging: bool = false
var _chased: bool = false
var _goal: Vector3 = Vector3.INF
var _last_attacker: Entity = null
var _last_attacked_t: float = -100.0
var _lost_t: float = 0.0

var _repath_cd: float = 0.0
var _path_goal: Vector3 = Vector3.INF
var _path_failed: bool = false
var _path_end: bool = false
var _stuck_t: float = 0.0
var _sidestep_t: float = 0.0
var _sidestep_dir: Vector3 = Vector3.ZERO
var _sep_t: float = 0.0
var _sep_vec: Vector3 = Vector3.ZERO
var _look_pos: Vector3 = Vector3.INF
var _look_t: float = 0.0

var _ab_pos: Vector3 = Vector3.INF
var _ab_ent: Entity = null
var _ab_t: float = 0.0

# aeronaves
var _air_phase: int = 0
var _air_t: float = 0.0
var _air_off: Vector3 = Vector3.ZERO
var _orbit_sign: float = 1.0
var _cur_speed: float = 0.0

# visual
var _members: Array[Node3D] = []
var _member_base: PackedVector3Array = PackedVector3Array()
var _turret: Node3D = null
var _turret_base_pos: Vector3 = Vector3.ZERO
var _turret_err: float = 0.0
var _model_scale: float = 1.0
var _phase: float = 0.0
var _recoil: float = 0.0
var _fire_t: float = 0.0
var _vis_alive: int = -1
var _roll: float = 0.0
var _prev_yaw: float = 0.0
var _deploy_vis: float = 0.0
var _shot_idx: int = 0
var _bob_seed: float = 0.0

## Diagnóstico de desempenho (testes): acumula microssegundos gastos em tick().
static var prof_enabled: bool = false
static var prof_usec: int = 0
static var prof_parts: Dictionary = {}
static var _scratch: Array[Entity] = []
static var _rp_stamp: float = -1.0
static var _rp_count: int = 0
static var _rp_usec: int = 0


func _ready() -> void:
	# Animação puramente visual: desligada em modo headless.
	if DisplayServer.get_name() == "headless":
		set_process(false)


# ======================================================================= setup

## Configura a partir do dicionário da unidade e do jogador (aplica mods de melhorias), cria o visual
## (Models.create_unit_visual) e define radius/height/vision/is_air etc. Chamar antes de add_child.
func setup_unit(p_game: Game, pid: int, p_def: Dictionary) -> void:
	unit_id = str(p_def.get("id", ""))
	init_entity(p_game, pid, unit_id, p_def, C.Kind.UNIT, C.uclass_from_string(str(p_def.get("class", "infantry"))))
	_cls = C.uclass_to_string(uclass)
	radius = float(def.get("radius", 1.0))
	height = float(def.get("height", 1.9))
	is_air = uclass == C.UClass.AIRCRAFT
	fly_height = float(def.get("fly_height", 0.0)) if is_air else 0.0
	if is_air and fly_height <= 0.0:
		fly_height = 8.0
	squad_size = maxi(1, int(def.get("squad_size", 1))) if uclass == C.UClass.INFANTRY else 1
	can_capture = bool(def.get("can_capture", false))
	turn_rate = maxf(1.0, float(def.get("turn_rate", 6.0)))
	var tmp := float(def.get("temporary", 0.0))
	if tmp > 0.0:
		temporary_left = tmp
		set_meta("temporary", true)
	var ab_src: Variant = def.get("ability", {})
	ability = (ab_src as Dictionary).duplicate(true) if ab_src is Dictionary else {}
	if ability.has("range_mult"):
		_dep_range_mult = float(ability["range_mult"])
	if ability.has("damage_mult"):
		_dep_dmg_mult = float(ability["damage_mult"])
	var pl := get_player()
	_has_synergy = faction_id == "vs"
	if pl != null:
		var mech: Dictionary = pl.faction.get("mechanic", {})
		_has_synergy = str(mech.get("id", "")) == "synergy" or faction_id == "vs"
	_orbit_sign = 1.0 if (get_instance_id() % 2) == 0 else -1.0
	_bob_seed = float(get_instance_id() % 1000) * 0.37
	_build_visual(pl)
	_apply_stats(false)
	hp = max_hp
	shield = max_shield
	guard_pos = Vector3.INF


func _build_visual(pl: PlayerState) -> void:
	var col: Color = pl.color if pl != null else Color.WHITE
	_model_scale = float(def.get("model_scale", 1.0))
	model = Models.create_unit_visual(faction_id, def, col)
	if model == null:
		model = Node3D.new()
	model.scale = Vector3.ONE * _model_scale
	add_child(model)
	if model.has_meta("members"):
		var arr: Variant = model.get_meta("members")
		if arr is Array:
			for m in (arr as Array):
				if m is Node3D:
					_members.append(m as Node3D)
					_member_base.append((m as Node3D).position)
	var tn := model.find_child("Turret", true, false)
	if tn is Node3D:
		_turret = tn as Node3D
		_turret_base_pos = _turret.position


## Calcula todos os atributos a partir da definição + mods do jogador + veterania. Preserva a proporção de vida/escudo.
func _apply_stats(keep_ratio: bool) -> void:
	var pl := get_player()
	var hp_ratio := 1.0
	var sh_ratio := 1.0
	if keep_ratio:
		hp_ratio = hp / maxf(max_hp, 1.0)
		sh_ratio = shield / maxf(max_shield, 1.0) if max_shield > 0.0 else 1.0
	var m_hp := 1.0
	var m_speed := 1.0
	var m_range := 1.0
	var m_vision := 1.0
	var m_shield := 1.0
	var m_cd := 1.0
	var m_dmg := 1.0
	var armor_add := 0.0
	if pl != null:
		m_hp = pl.get_mod("hp", _cls)
		m_speed = pl.get_mod("speed", _cls)
		m_range = pl.get_mod("range", _cls)
		m_vision = pl.get_mod("vision", _cls)
		m_shield = pl.get_mod("shield", _cls)
		m_cd = pl.get_mod("cooldown", _cls)
		m_dmg = pl.get_mod("damage", _cls)
		armor_add = _mod_add(pl, "armor_add")
	var vet := clampi(veterancy, 0, Balance.VET_HP.size() - 1)
	max_hp = float(def.get("hp", 100.0)) * m_hp * Balance.VET_HP[vet] * Balance.pace_unit_hp()
	max_shield = float(def.get("shield", 0.0)) * m_shield
	shield_regen = float(def.get("shield_regen", 0.0))
	armor = clampf(float(def.get("armor", 0.0)) + armor_add, 0.0, 0.9)
	speed = float(def.get("speed", 6.0)) * m_speed
	_immobile = speed <= 0.01
	vision = float(def.get("vision", 20.0)) * m_vision
	_cd_mult = m_cd
	_mod_damage = m_dmg
	_accel = speed * (5.0 if uclass == C.UClass.INFANTRY else (2.0 if uclass == C.UClass.AIRCRAFT else 2.4))
	_accel = maxf(_accel, 4.0)
	# Reparo de Campo (CET): veículos regeneram fora de combate
	regen_out_of_combat = 0.0
	if uclass == C.UClass.VEHICLE and pl != null:
		var mech: Dictionary = pl.faction.get("mechanic", {})
		if str(mech.get("id", "")) == "field_repair" or faction_id == "cet":
			regen_out_of_combat = Balance.CET_FIELD_REPAIR * max_hp
	# arma
	var w_src: Variant = def.get("weapon", {})
	weapon = (w_src as Dictionary).duplicate(true) if w_src is Dictionary else {}
	if not weapon.is_empty():
		weapon["range"] = float(weapon.get("range", 10.0)) * m_range
	_has_weapon = not weapon.is_empty() and float(weapon.get("damage", 0.0)) > 0.0
	_w_range = float(weapon.get("range", 0.0))
	_w_min = float(weapon.get("min_range", 0.0))
	_w_damage = float(weapon.get("damage", 0.0))
	_w_cd = maxf(0.05, float(weapon.get("cooldown", 1.0)))
	_hits_air = bool(weapon.get("hits_air", true))
	_hits_ground = bool(weapon.get("hits_ground", true))
	# vantagem por classe do alvo (pedra-papel-tesoura x bonus_vs da arma), usada na pontuação de alvos
	var bvs: Dictionary = weapon.get("bonus_vs", {})
	for k in 4:
		var cm := 1.0
		if not bvs.is_empty():
			cm = float(bvs.get(C.uclass_to_string(k), 1.0))
		_adv[k] = CombatRules.rps_mult(uclass, k) * cm
	if keep_ratio:
		hp = clampf(max_hp * hp_ratio, 1.0, max_hp)
		shield = clampf(max_shield * sh_ratio, 0.0, max_shield)


## Soma aditiva de uma melhoria "armor_add" (tolera PlayerState guardar como fator 1.0 + x ou como x).
func _mod_add(pl: PlayerState, stat: String) -> float:
	var total := 0.0
	for key in [stat + "_all", stat + "_" + _cls]:
		if pl.mods.has(key):
			var v := float(pl.mods[key])
			total += (v - 1.0) if v >= 1.0 else v
	return total


func refresh_stats() -> void:
	_apply_stats(true)


# ================================================================== ordens

func order_move(pos: Vector3, attack_move: bool = false, queue: bool = false) -> void:
	if not alive:
		return
	var t := Order.ATTACK_MOVE if attack_move else Order.MOVE
	if queue and (order != Order.IDLE or not order_queue.is_empty()):
		_enqueue({"type": t, "pos": pos, "target": null})
		return
	order_queue.clear()
	_set_order(t, pos, null)


func order_attack(t: Entity, queue: bool = false) -> void:
	if not alive or t == null or not is_instance_valid(t) or not t.alive:
		return
	if not can_attack(t):
		# não consegue atacar (sem arma / não acerta o tipo): apenas se aproxima
		order_move(t.global_position, false, queue)
		return
	if queue and (order != Order.IDLE or not order_queue.is_empty()):
		_enqueue({"type": Order.ATTACK, "pos": t.global_position, "target": t})
		return
	order_queue.clear()
	_set_order(Order.ATTACK, t.global_position, t)


func order_stop() -> void:
	if not alive:
		return
	order_queue.clear()
	_set_order(Order.IDLE, Vector3.INF, null)
	_chased = false
	guard_pos = C.flat(global_position)


func order_hold() -> void:
	if not alive:
		return
	order_queue.clear()
	_set_order(Order.HOLD, Vector3.INF, null)
	guard_pos = C.flat(global_position)


func order_capture(point: CapturePoint, queue: bool = false) -> void:
	if not alive or point == null or not is_instance_valid(point):
		return
	if not can_capture:
		order_move(point.global_position, false, queue)
		return
	if queue and (order != Order.IDLE or not order_queue.is_empty()):
		_enqueue({"type": Order.CAPTURE, "pos": point.global_position, "target": point})
		return
	order_queue.clear()
	_set_order(Order.CAPTURE, point.global_position, point)


func _enqueue(d: Dictionary) -> void:
	if order_queue.size() < MAX_QUEUE:
		order_queue.append(d)


## Aplica uma ordem (limpa estado de movimento/alvo).
func _set_order(t: int, pos: Vector3, tgt: Entity) -> void:
	order = t
	_goal = C.flat(pos) if pos.is_finite() else Vector3.INF
	target = null
	_forced = false
	capture_target = null
	_ab_ent = null
	_ab_pos = Vector3.INF
	move_target = Vector3.INF
	path = PackedVector3Array()
	path_index = 0
	_path_goal = Vector3.INF
	_path_failed = false
	_path_end = false
	_repath_cd = 0.0
	_stuck_t = 0.0
	_lost_t = 0.0
	_air_phase = 0
	if not channel.is_empty():
		end_channel()
	match t:
		Order.ATTACK:
			target = tgt
			_forced = true
		Order.CAPTURE:
			if tgt is CapturePoint:
				capture_target = tgt as CapturePoint
		Order.MOVE, Order.ATTACK_MOVE:
			if deployed:
				_undeploy()
	_scan_t = 0.0


func _finish_order() -> void:
	capture_target = null
	target = null
	_forced = false
	while not order_queue.is_empty():
		var d: Dictionary = order_queue.pop_front()
		var t: int = d["type"]
		var tg: Variant = d.get("target", null)
		var tgt: Entity = null
		if tg != null and is_instance_valid(tg):
			tgt = tg
		if (t == Order.ATTACK or t == Order.CAPTURE) and (tgt == null or not tgt.alive):
			continue
		var p: Vector3 = d.get("pos", Vector3.INF)
		if tgt != null:
			p = tgt.global_position
		_set_order(t, p, tgt)
		return
	order = Order.IDLE
	move_target = Vector3.INF
	_goal = Vector3.INF
	path = PackedVector3Array()
	_engaging = false
	_chased = false
	guard_pos = C.flat(global_position)


func is_idle() -> bool:
	return order == Order.IDLE


func is_moving() -> bool:
	return velocity.length_squared() > 0.25


func has_ability() -> bool:
	return not ability.is_empty()


func can_use_ability() -> bool:
	return alive and not ability.is_empty() and ability_cd <= 0.0 and deploy_lock <= 0.0 and not is_stunned()


## "point" | "enemy" | "self" (de ability.target).
func ability_target_type() -> String:
	if ability.is_empty():
		return ""
	return str(ability.get("target", "self"))


## Usa a habilidade. Retorna {"ok": bool, "reason": String}.
## Alvo fora do alcance: a unidade anda até o alcance e conjura (Order.ABILITY).
func use_ability(target_pos: Vector3 = Vector3.INF, target_ent: Entity = null) -> Dictionary:
	if not alive:
		return {"ok": false, "reason": "Unidade destruída"}
	if ability.is_empty():
		return {"ok": false, "reason": "Sem habilidade"}
	if ability_cd > 0.0:
		return {"ok": false, "reason": "Habilidade em recarga"}
	if is_stunned():
		return {"ok": false, "reason": "Unidade atordoada"}
	if deploy_lock > 0.0:
		return {"ok": false, "reason": "Ajustando posição"}
	var r: Dictionary = UnitAbilities.resolve(self, target_pos, target_ent)
	if not bool(r["ok"]):
		return {"ok": false, "reason": str(r["reason"])}
	var rpos: Vector3 = r["pos"]
	var rent: Entity = r["ent"]
	if not bool(r["in_range"]):
		if _immobile:
			return {"ok": false, "reason": "Fora de alcance"}
		order_queue.clear()
		_set_order(Order.ABILITY, rpos, null)
		_ab_pos = rpos
		_ab_ent = rent
		_ab_t = 0.0
		return {"ok": true, "reason": ""}
	_cast_now(rpos, rent)
	return {"ok": true, "reason": ""}


func _cast_now(pos: Vector3, ent: Entity) -> void:
	var cd := float(ability.get("cooldown", 10.0))
	if str(ability.get("type", "")) == "deploy_mode":
		cd = minf(cd, 2.5)
	ability_cd = cd
	Sfx.play("ability", global_position)
	UnitAbilities.cast(self, pos, ent)


## Fração de recarga restante (1 = acabou de usar, 0 = pronta).
func get_ability_cooldown_ratio() -> float:
	if ability.is_empty():
		return 0.0
	return clampf(ability_cd / maxf(0.01, float(ability.get("cooldown", 10.0))), 0.0, 1.0)


func end_channel() -> void:
	channel = {}


## Faz a unidade (e a torre) olhar para `pos` por `hold` segundos.
func look_at_pos(pos: Vector3, hold: float = 0.3) -> void:
	_look_pos = pos
	_look_t = hold


## Teletransporte instantâneo (blink): limpa caminho atual.
func teleport_to(dest: Vector3) -> void:
	global_position = Vector3(dest.x, fly_height if is_air else 0.0, dest.z)
	path = PackedVector3Array()
	path_index = 0
	_path_goal = Vector3.INF
	velocity = Vector3.ZERO
	_repath_cd = 0.0


## Alterna o modo cerco (deploy_mode).
func toggle_deploy() -> void:
	if deployed:
		_undeploy()
	else:
		_deploy()


func _deploy() -> void:
	deployed = true
	deploy_lock = 1.1
	velocity = Vector3.ZERO
	move_target = Vector3.INF
	path = PackedVector3Array()
	var fx := _fx()
	if fx != null:
		var col := UnitAbilities.fx_color(self)
		fx.shockwave(global_position, radius * 2.0, col, 0.5)
		fx.floating_text(global_position + Vector3(0, height + 1.0, 0), "Modo Cerco", col)


func _undeploy() -> void:
	if not deployed:
		return
	deployed = false
	deploy_lock = 0.8
	var fx := _fx()
	if fx != null:
		fx.shockwave(global_position, radius * 1.6, Color(0.8, 0.8, 0.8), 0.4)


func _fx() -> Effects:
	if game == null:
		return null
	return game.effects


# ================================================================== combate

func can_attack(t: Entity) -> bool:
	if not _has_weapon or t == null or not is_instance_valid(t):
		return false
	if t == self or not t.alive or not is_enemy_of(t):
		return false
	return CombatRules.can_weapon_hit(weapon, t)


func get_attack_range() -> float:
	var r := _w_range * get_status_mult("range")
	if deployed:
		r *= _dep_range_mult
	return r


## Fração de dano do esquadrão (0.4 + 0.6 * membros vivos / total).
func get_squad_factor() -> float:
	if squad_size <= 1:
		return 1.0
	return 0.4 + 0.6 * float(get_squad_alive()) / float(squad_size)


func get_squad_alive() -> int:
	if squad_size <= 1:
		return 1
	return clampi(ceili(get_hp_ratio() * float(squad_size) - 0.0001), 1, squad_size)


## Multiplicador total de dano do atacante (mods de melhoria, veterania, status "damage", sinergia).
func get_damage_mult() -> float:
	var m := _mod_damage * Balance.VET_DAMAGE[clampi(veterancy, 0, Balance.VET_DAMAGE.size() - 1)] * (1.0 + _synergy)
	if not statuses.is_empty():
		m *= get_status_mult("damage")
	if deployed:
		m *= _dep_dmg_mult
	return m


## Cooldown efetivo entre disparos.
func get_attack_interval() -> float:
	return maxf(0.05, _w_cd * _cd_mult / maxf(0.1, get_status_mult("attack_speed")))


## Dano por segundo estimado contra `t` (para a IA avaliar forças). t == null: genérico (sem pedra-papel-tesoura).
func get_dps_vs(t: Entity) -> float:
	if not _has_weapon:
		return 0.0
	var dps := _w_damage * get_damage_mult() * get_squad_factor() / get_attack_interval()
	if t == null or not is_instance_valid(t):
		return dps
	if not CombatRules.can_weapon_hit(weapon, t):
		return 0.0
	dps *= CombatRules.rps_mult(uclass, t.uclass) * CombatRules.bonus_mult(weapon, t)
	dps *= 1.0 - clampf(t.armor, 0.0, 0.9)
	return dps


## Força de combate aproximada (para IA): (hp+shield) * dps médio / 100 (+10% se tem habilidade).
func get_power_rating() -> float:
	var dps := 0.0
	if _has_weapon:
		dps = _w_damage * get_damage_mult() / get_attack_interval()
	dps = maxf(dps, 1.0)
	var r := (hp + shield) * dps * 0.01
	if not ability.is_empty():
		r *= 1.1
	return r


## Dano sofrido: guarda o agressor recente (revide) e acorda a varredura de alvos.
func take_damage(amount: float, attacker: Entity = null, attacker_class: int = -1, flags: Dictionary = {}) -> float:
	var dealt := super.take_damage(amount, attacker, attacker_class, flags)
	if dealt > 0.0 and alive and attacker != null and is_instance_valid(attacker) and attacker.alive and attacker != self:
		if attacker.owner_id >= 0 and attacker.team != team:
			_last_attacker = attacker
			_last_attacked_t = game.elapsed if game != null else 0.0
			if _scan_t > 0.05:
				_scan_t = 0.05
	return dealt


## O XP é concedido pelo Game (add_xp com o valor abatido); aqui só contamos o abate.
func on_kill(_victim: Entity) -> void:
	kills += 1


func add_xp(amount: float) -> void:
	if amount <= 0.0 or not alive:
		return
	xp += amount
	var max_vet := Balance.VET_XP.size() - 1
	var promoted := false
	while veterancy < max_vet and xp >= Balance.VET_XP[veterancy + 1]:
		veterancy += 1
		promoted = true
	if promoted:
		var before := max_hp
		_apply_stats(true)
		hp = minf(max_hp, hp + (max_hp - before) * 0.5)
		var fx := _fx()
		if fx != null:
			fx.floating_text(global_position + Vector3(0, height + 1.5, 0), "Promovido! Nível %d" % veterancy, Color(1.0, 0.9, 0.3))
			fx.shockwave(global_position, radius * 2.0, Color(1.0, 0.9, 0.3), 0.6)
		Sfx.play("upgrade_complete", global_position)


func _on_death(_killer: Entity) -> void:
	channel = {}
	fx_list.clear()
	target = null
	capture_target = null
	carrier = null
	drones.clear()


# ----------------------------------------------------------- alvos: helpers

func _target_ok() -> bool:
	if target == null:
		return false
	if not is_instance_valid(target):
		target = null
		return false
	if not target.alive or not target.targetable:
		target = null
		return false
	return true


func _attacker_recent() -> bool:
	if _last_attacker == null:
		return false
	if not is_instance_valid(_last_attacker) or not _last_attacker.alive:
		_last_attacker = null
		return false
	return _now - _last_attacked_t < 5.0


## Alvo dentro do alcance da arma (centro-a-centro <= alcance + raio do alvo + meu raio) e fora do alcance mínimo.
func _in_weapon_range(t: Entity) -> bool:
	var d := C.dist2d(global_position, t.global_position)
	if d > get_attack_range() + t.radius + radius:
		return false
	if _w_min > 0.0 and d - t.radius < _w_min:
		return false
	return true


func _score_target(e: Entity) -> float:
	var d := maxf(0.0, C.dist2d(global_position, e.global_position) - e.radius)
	var s := (d + 4.0) / clampf(_adv[e.uclass], 0.5, 2.5)
	if e.kind == C.Kind.BUILDING or e.kind == C.Kind.HUB:
		s *= 2.2
	if e == _last_attacker and _attacker_recent():
		s *= 0.55
	return s


func _prof(label: String, t0: int) -> void:
	prof_parts[label] = int(prof_parts.get(label, 0)) + Time.get_ticks_usec() - t0


func _acquire(search: float) -> Entity:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	var r := _acquire_inner(search)
	if prof_enabled:
		_prof("acquire", t0)
	return r


func _acquire_inner(search: float) -> Entity:
	var best: Entity = null
	var best_s := INF
	var pos := global_position
	_scratch.clear()
	game.spatial.query_into(pos, search, _scratch)
	var fog := game.fog
	var use_fog := fog != null and fog.enabled
	var atk := _last_attacker if _attacker_recent() else null
	for e in _scratch:
		if e.team == team or e.owner_id < 0 or not e.targetable:
			continue
		if e.is_air:
			if not _hits_air:
				continue
		elif not _hits_ground:
			continue
		if use_fog and not fog.is_entity_visible_to_team(team, e):
			continue
		var ep := e.position
		var dx := ep.x - pos.x
		var dz := ep.z - pos.z
		var d := maxf(0.0, sqrt(dx * dx + dz * dz) - e.radius)
		var s := (d + 4.0) / clampf(_adv[e.uclass], 0.5, 2.5)
		if e.kind == C.Kind.BUILDING or e.kind == C.Kind.HUB:
			s *= 2.2
		if e == atk:
			s *= 0.55
		if s < best_s:
			best_s = s
			best = e
	_scratch.clear()
	_best_score = best_s
	return best


## Mantém `target` (ou procura outro) a cada SCAN_INTERVAL. leash > 0: só aceita alvos até `leash` de guard_pos.
func _update_target(search: float, leash: float) -> void:
	if not _has_weapon:
		return
	var valid := _target_ok()
	if _forced:
		return
	if valid and leash > 0.0 and C.dist2d(guard_pos, target.global_position) > leash * 1.4 + target.radius:
		target = null
		valid = false
	if _scan_t > 0.0:
		return
	_scan_t = SCAN_INTERVAL
	if valid and _in_weapon_range(target):
		_scan_t = 0.9  # já está engajado: reavalia menos vezes
	if valid:
		var t_kind := target.kind
		if t_kind != C.Kind.BUILDING and t_kind != C.Kind.HUB and t_kind != C.Kind.TURRET:
			if not game.is_visible_to(owner_id, target.global_position):
				target = null
				valid = false
	var best := _acquire(search)
	if best == null:
		return
	if valid:
		if best != target and _best_score < _score_target(target) * 0.75:
			target = best
		return
	if leash > 0.0 and C.dist2d(guard_pos, best.global_position) > leash and not (best == _last_attacker and _attacker_recent()):
		return
	target = best


## Decide mover/parar para engajar o alvo.
func _engage(t: Entity) -> void:
	_engaging = true
	_chased = true
	if is_air:
		move_target = Vector3.INF
		return
	var d := C.dist2d(global_position, t.global_position)
	var rng := get_attack_range() + t.radius + radius
	if _w_min > 0.0 and d - t.radius < _w_min:
		# muito perto (artilharia): afasta-se
		var away := _flat_dir_from(t.global_position, global_position)
		move_target = global_position + away * (_w_min - (d - t.radius) + 3.0)
	elif d <= rng * 0.95:
		move_target = Vector3.INF
	else:
		move_target = C.flat(t.global_position)


func _flat_dir_from(a: Vector3, b: Vector3) -> Vector3:
	var v := Vector3(b.x - a.x, 0.0, b.z - a.z)
	if v.length_squared() < 0.0001:
		return Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	return v.normalized()


func _try_fire() -> void:
	if not _has_weapon or attack_cd > 0.0 or deploy_lock > 0.0 or not channel.is_empty():
		return
	if not _target_ok() or not _in_weapon_range(target):
		return
	if not _aim_ok(target):
		return
	_do_fire(target)


func _aim_ok(t: Entity) -> bool:
	if _turret != null:
		return _turret_err < 0.4
	var to := Vector3(t.global_position.x - global_position.x, 0.0, t.global_position.z - global_position.z)
	if to.length_squared() < 0.01:
		return true
	var diff := absf(angle_difference(rotation.y, atan2(to.x, to.z)))
	return diff < (0.7 if is_air else 0.45)


func _do_fire(t: Entity) -> void:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	_do_fire_inner(t)
	if prof_enabled:
		_prof("fire", t0)


func _do_fire_inner(t: Entity) -> void:
	var dmg := _w_damage * get_damage_mult() * get_squad_factor()
	attack_cd = get_attack_interval()
	_fire_t = 0.18
	_recoil = 1.0
	_shot_idx += 1
	var fx := _fx()
	if fx != null:
		fx.fire(self, t, weapon, dmg, get_muzzle(t.global_position))


## Ponto de saída dos disparos: membro vivo do esquadrão (peito), frente da torre do veículo, nariz da aeronave.
func get_muzzle(toward: Vector3 = Vector3.INF) -> Vector3:
	var yaw := rotation.y
	if toward.is_finite():
		var dx := toward.x - global_position.x
		var dz := toward.z - global_position.z
		if dx * dx + dz * dz > 0.25:
			yaw = atan2(dx, dz)
	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	match uclass:
		C.UClass.INFANTRY:
			if not _members.is_empty():
				var n := get_squad_alive()
				var m := _members[_shot_idx % mini(n, _members.size())]
				if is_instance_valid(m) and m.is_inside_tree():
					return m.global_position + Vector3(0.0, 1.25 * _model_scale, 0.0) + fwd * 0.45
			return global_position + Vector3(0.0, height * 0.65, 0.0) + fwd * radius * 0.5
		C.UClass.AIRCRAFT:
			return global_position + fwd * radius * 0.8 + Vector3(0.0, -0.3, 0.0)
	var ty := yaw
	if _turret != null:
		ty = rotation.y + _turret.rotation.y
		if toward.is_finite():
			ty = yaw
	var tf := Vector3(sin(ty), 0.0, cos(ty))
	return global_position + tf * radius * 0.9 + Vector3(0.0, height * 0.7, 0.0)


# ================================================================== tick

func tick(delta: float) -> void:
	if prof_enabled:
		var t0 := Time.get_ticks_usec()
		_tick(delta)
		prof_usec += Time.get_ticks_usec() - t0
	else:
		_tick(delta)


func _tick(delta: float) -> void:
	super.tick(delta)
	if not alive or game == null:
		return
	_now = game.elapsed
	if _first_tick:
		_first_tick = false
		_scan_t = float(entity_id % 10) * 0.03
		_syn_t = float(entity_id % 10) * 0.1
		_sep_t = float(entity_id % 7) * 0.02
		_prev_yaw = rotation.y
		if is_air:
			global_position.y = fly_height
	if ability_cd > 0.0:
		ability_cd = maxf(0.0, ability_cd - delta)
	if attack_cd > 0.0:
		attack_cd -= delta
	if deploy_lock > 0.0:
		deploy_lock -= delta
	if _scan_t > 0.0:
		_scan_t -= delta
	if _look_t > 0.0:
		_look_t -= delta
	if temporary_left > 0.0:
		temporary_left -= delta
		if temporary_left <= 0.0:
			set_meta("temporary", true)
			die(null)
			return
	if not fx_list.is_empty() or not channel.is_empty():
		UnitAbilities.tick(self, delta)
		if not alive:
			return
	if _has_synergy:
		_syn_t -= delta
		if _syn_t <= 0.0:
			_syn_t = 1.0
			_update_synergy()
	if is_stunned():
		if not channel.is_empty():
			end_channel()
		_engaging = false
		_move_stunned(delta)
		return
	_engaging = false
	_think(delta)
	if not alive:
		return
	_move(delta)
	_update_turret(delta)


func _update_synergy() -> void:
	var n := 0
	for e in game.query_radius(global_position, Balance.VS_SYNERGY_RADIUS):
		if e == self or e.kind != C.Kind.UNIT or not e.alive or e.team != team or e.faction_id != "vs":
			continue
		n += 1
	_synergy = minf(float(n) * Balance.VS_SYNERGY_PER_ALLY, Balance.VS_SYNERGY_MAX)


# ----------------------------------------------------------- pensamento

func _think(delta: float) -> void:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	_think_inner(delta)
	if prof_enabled:
		_prof("think_total", t0)


func _think_inner(delta: float) -> void:
	match order:
		Order.IDLE:
			_think_idle()
		Order.MOVE:
			_think_move()
		Order.ATTACK_MOVE:
			_think_attack_move()
		Order.ATTACK:
			_think_attack(delta)
		Order.HOLD:
			_think_hold()
		Order.CAPTURE:
			_think_capture()
		Order.ABILITY:
			_think_ability(delta)


func _think_idle() -> void:
	if not guard_pos.is_finite():
		guard_pos = C.flat(global_position)
	if carrier != null:
		_think_follower()
		return
	if _immobile or deployed:
		_think_hold()
		return
	var leash := maxf(vision + 4.0, 22.0)
	var search := maxf(vision, get_attack_range() + radius + 2.0)
	_update_target(search, leash)
	if _target_ok():
		_engage(target)
		_try_fire()
		return
	# sem alvo: se perseguiu alguém, volta ao posto; senão o posto acompanha empurrões leves
	if _chased:
		if C.dist2d(global_position, guard_pos) > 2.0 + radius * 0.5:
			move_target = guard_pos
		else:
			_chased = false
			move_target = Vector3.INF
	else:
		guard_pos = C.flat(global_position)
		move_target = Vector3.INF


## Drones: seguem o portador e ajudam no alvo dele.
func _think_follower() -> void:
	if not is_instance_valid(carrier) or not carrier.alive:
		carrier = null
		return
	var ang := float(entity_id) * 1.7 + _now * 0.5
	var orb := 5.0 + float(entity_id % 3) * 1.5
	guard_pos = C.flat(carrier.global_position) + Vector3(cos(ang), 0.0, sin(ang)) * orb
	if not _target_ok() and carrier._target_ok() and can_attack(carrier.target):
		target = carrier.target
	var search := maxf(vision, get_attack_range() + radius + 2.0)
	_update_target(search, 0.0)
	if _target_ok() and C.dist2d(carrier.global_position, target.global_position) < 40.0:
		_engage(target)
		_try_fire()
		return
	target = null
	if C.dist2d(global_position, guard_pos) > 2.5:
		move_target = guard_pos
	else:
		move_target = Vector3.INF


func _think_move() -> void:
	if _goal_reached(_goal) or (_stuck_t > 2.0 and C.dist2d(global_position, _goal) < 12.0):
		_finish_order()
		return
	if _stuck_t > 3.0:
		_finish_order()
		return
	move_target = _goal
	# veículos com torre atiram em marcha
	if _turret != null and _has_weapon:
		_update_target(get_attack_range() + radius + 2.0, 0.0)
		if _target_ok():
			_try_fire()


func _think_attack_move() -> void:
	if deployed:
		_think_hold()
		return
	var search := maxf(vision, get_attack_range() + radius + 2.0)
	_update_target(search, 0.0)
	if _target_ok():
		_engage(target)
		_try_fire()
		return
	if _goal_reached(_goal) or _stuck_t > 3.0:
		_finish_order()
		return
	move_target = _goal


func _think_attack(delta: float) -> void:
	if not _target_ok():
		_finish_order()
		return
	var t := target
	# alvo móvel fora da névoa: persegue por pouco tempo e desiste
	if t.kind != C.Kind.BUILDING and t.kind != C.Kind.HUB and t.kind != C.Kind.TURRET:
		if _scan_t <= 0.0:
			_scan_t = SCAN_INTERVAL
			if game.is_visible_to(owner_id, t.global_position):
				_lost_t = 0.0
			else:
				_lost_t += SCAN_INTERVAL
		if _lost_t > 4.0:
			_finish_order()
			return
	if deployed and not _in_weapon_range(t):
		_undeploy()
	if deployed:
		_try_fire()
		return
	if _stuck_t > 4.0 and not _in_weapon_range(t):
		_finish_order()
		return
	_engage(t)
	_try_fire()


func _think_hold() -> void:
	move_target = Vector3.INF
	if not _has_weapon:
		return
	_update_target(get_attack_range() + radius + 2.0, 0.0)
	if _target_ok():
		if is_air:
			_engaging = true
		_try_fire()


func _think_capture() -> void:
	if capture_target == null or not is_instance_valid(capture_target):
		capture_target = null
		_finish_order()
		return
	var cp := capture_target
	var owned := cp.owner_id >= 0 and game.are_allies(owner_id, cp.owner_id) and (cp.capturing_team == -1 or cp.capturing_team == team) and not cp.contested
	var spot := _capture_spot(cp)
	var d := C.dist2d(global_position, cp.global_position)
	var inside := d <= cp.capture_radius * 0.8
	if owned and inside:
		_finish_order()
		return
	if owned and not inside and _stuck_t > 0.0:
		_finish_order()
		return
	# luta de dentro do ponto
	if _has_weapon:
		_update_target(get_attack_range() + radius + 2.0, 0.0)
		if _target_ok():
			_try_fire()
	if inside and C.dist2d(global_position, spot) < 2.5 + radius * 0.5:
		move_target = Vector3.INF
	elif inside and _stuck_t > 0.6:
		move_target = Vector3.INF
	else:
		move_target = spot
	if is_air:
		_engaging = false


func _capture_spot(cp: CapturePoint) -> Vector3:
	var ang := float(entity_id) * 2.399
	var rr := cp.capture_radius * (0.2 + 0.12 * float(entity_id % 3))
	return C.flat(cp.global_position) + Vector3(cos(ang), 0.0, sin(ang)) * rr


func _think_ability(delta: float) -> void:
	_ab_t += delta
	if _ab_t > 15.0 or ability_cd > 0.0 or ability.is_empty():
		_finish_order()
		return
	var pos := _ab_pos
	var ent: Entity = null
	if _ab_ent != null:
		if is_instance_valid(_ab_ent) and _ab_ent.alive:
			ent = _ab_ent
			pos = ent.global_position
		else:
			_ab_ent = null
			_finish_order()
			return
	if UnitAbilities.is_in_range(self, pos, ent):
		move_target = Vector3.INF
		_cast_now(pos, ent)
		_finish_order()
		return
	move_target = C.flat(pos)


func _goal_reached(goal: Vector3) -> bool:
	if not goal.is_finite():
		return true
	var d := C.dist2d(global_position, goal)
	var tol := _arrive_tol()
	if d <= tol or (_path_end and C.dist2d_sq(_path_goal, goal) < 1.0):
		return true
	# congestionado perto do destino (outros já ocupam o lugar)
	if _stuck_t > 0.7 and d <= tol + radius * 3.0 + 2.0:
		return true
	return false


func _arrive_tol() -> float:
	if is_air:
		return 1.5
	return 0.7 + radius * 0.25


# ================================================================ movimento

func _can_move() -> bool:
	return not _immobile and not deployed and deploy_lock <= 0.0 and channel.is_empty()


func _move_stunned(delta: float) -> void:
	velocity = velocity.move_toward(Vector3.ZERO, _accel * 2.0 * delta)
	_apply_position(delta, 0.0)


func _move(delta: float) -> void:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	_move_inner(delta)
	if prof_enabled:
		_prof("move_total", t0)


func _move_inner(delta: float) -> void:
	if _immobile:
		_face_only(delta)
		return
	_sep_t -= delta
	if _sep_t <= 0.0:
		_compute_separation()
	var can := _can_move()
	if is_air:
		_move_air(delta, can)
	else:
		_move_ground(delta, can)


## Só gira (unidade imóvel, ex. torre fantasma).
func _face_only(delta: float) -> void:
	var dir := _facing_dir_wanted()
	if dir != Vector3.ZERO:
		_turn_to(atan2(dir.x, dir.z), delta)


## Direção para onde olhar quando parada: ponto de mira temporário, ou o alvo (corpo sem torre).
func _facing_dir_wanted() -> Vector3:
	if _look_t > 0.0 and _look_pos.is_finite():
		var v := Vector3(_look_pos.x - global_position.x, 0.0, _look_pos.z - global_position.z)
		if v.length_squared() > 0.04:
			return v.normalized()
	if (_engaging or order == Order.HOLD or order == Order.CAPTURE or (deployed and order != Order.MOVE)) and _target_ok() and _has_weapon:
		if _turret == null or is_air:
			var v2 := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
			if v2.length_squared() > 0.04:
				return v2.normalized()
	elif channel.is_empty() == false and channel.get("target", null) != null:
		var ct = channel["target"]
		if is_instance_valid(ct):
			var v3 := Vector3(ct.global_position.x - global_position.x, 0.0, ct.global_position.z - global_position.z)
			if v3.length_squared() > 0.04:
				return v3.normalized()
	return Vector3.ZERO


func _turn_to(yaw_goal: float, delta: float) -> void:
	var step := turn_rate * delta
	rotation.y += clampf(angle_difference(rotation.y, yaw_goal), -step, step)


func _move_ground(delta: float, can: bool) -> void:
	var spd_max := speed * get_status_mult("speed") if not statuses.is_empty() else speed
	var desired := Vector3.ZERO
	if can and move_target.is_finite():
		desired = _ground_desired(delta, spd_max)
		if _sidestep_t > 0.0:
			_sidestep_t -= delta
			desired += _sidestep_dir * spd_max * 0.7
	var dlen := desired.length()
	if dlen > 0.05:
		var dyaw := atan2(desired.x, desired.z)
		var err := absf(angle_difference(rotation.y, dyaw))
		if uclass == C.UClass.VEHICLE:
			desired *= clampf(1.25 - err, 0.12, 1.0)
		else:
			desired *= clampf(1.6 - err * 0.8, 0.45, 1.0)
		_turn_to(dyaw, delta)
	else:
		var fd := _facing_dir_wanted()
		if fd != Vector3.ZERO:
			_turn_to(atan2(fd.x, fd.z), delta)
	velocity = velocity.move_toward(desired, _accel * delta)
	_apply_position(delta, dlen)


func _ground_desired(delta: float, spd_max: float) -> Vector3:
	var pos := global_position
	var goal := move_target
	var to_goal := C.dist2d(pos, goal)
	var tol := _arrive_tol()
	if to_goal <= tol:
		return Vector3.ZERO
	_repath_cd -= delta
	var pf := game.pathfinder
	var wp := goal
	if pf != null:
		var need := path.is_empty() and not _path_failed
		if not need and C.dist2d_sq(_path_goal, goal) > 9.0:
			need = true
		if _stuck_t > 0.5 and _repath_cd <= 0.0:
			need = true
		if need and _repath_cd <= 0.0:
			_request_path(goal, pf)
		if not path.is_empty() and path_index < path.size():
			wp = path[path_index]
			while path_index < path.size() - 1 and C.dist2d_sq(pos, wp) < 1.2:
				path_index += 1
				wp = path[path_index]
	var dx := wp.x - pos.x
	var dz := wp.z - pos.z
	var dl := sqrt(dx * dx + dz * dz)
	var last_leg := path.is_empty() or path_index >= path.size() - 1
	if last_leg and dl <= tol and not path.is_empty():
		_path_end = true  # fim do caminho (destino bloqueado: parou na célula livre mais próxima)
	if dl < 0.001:
		return Vector3.ZERO
	var s := spd_max
	if last_leg:
		# última perna: desacelera ao chegar
		s = minf(s, maxf(0.0, to_goal - tol) * 4.0 + spd_max * 0.3)
	return Vector3(dx / dl, 0.0, dz / dl) * s


func _request_path(goal: Vector3, pf: Pathfinder) -> void:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	_request_path_inner(goal, pf)
	if prof_enabled:
		_prof("path", t0)


func _request_path_inner(goal: Vector3, pf: Pathfinder) -> void:
	_repath_cd = 0.45 + float(entity_id % 5) * 0.05
	if game.elapsed != _rp_stamp:
		_rp_stamp = game.elapsed
		_rp_count = 0
		_rp_usec = 0
	if _rp_count >= REPATH_BUDGET or _rp_usec >= REPATH_BUDGET_USEC:
		_repath_cd = 0.04 + float(entity_id % 4) * 0.02
		return
	_rp_count += 1
	var t_pf := Time.get_ticks_usec()
	var p := pf.find_path(global_position, goal)
	_rp_usec += Time.get_ticks_usec() - t_pf
	_path_goal = goal
	path_index = 0
	_path_end = false
	if p.is_empty():
		_path_failed = true
		path = PackedVector3Array()
		return
	_path_failed = false
	path = p
	# pula pontos inicial já alcançado
	while path_index < path.size() - 1 and C.dist2d_sq(global_position, path[path_index]) < 1.2:
		path_index += 1


## Separação suave: empurra para fora de unidades sobrepostas (aliados forte, inimigos leve).
func _compute_separation() -> void:
	var t0 := Time.get_ticks_usec() if prof_enabled else 0
	_compute_separation_inner()
	if prof_enabled:
		_prof("separation", t0)


func _compute_separation_inner() -> void:
	_sep_t = SEP_INTERVAL + float(entity_id % 5) * 0.01
	if deployed:
		_sep_vec = Vector3.ZERO
		return
	var px := 0.0
	var pz := 0.0
	var me_moving := velocity.length_squared() > 1.0
	var cnt := 0
	var pos := global_position
	_scratch.clear()
	game.spatial.query_into(pos, radius + 1.0, _scratch)
	for e in _scratch:
		if e == self or e.kind != C.Kind.UNIT or e.is_air != is_air:
			continue
		var dx := pos.x - e.position.x
		var dz := pos.z - e.position.z
		var min_d := (radius + e.radius) * (1.1 if is_air else 0.9)
		var d2 := dx * dx + dz * dz
		if d2 >= min_d * min_d:
			continue
		var d := sqrt(d2)
		var overlap := min_d - d
		if d < 0.01:
			var a := float(entity_id) * 2.399
			dx = cos(a)
			dz = sin(a)
			d = 1.0
		var w := 1.0 if e.team == team else 0.3
		if e.team == team:
			var o := e as Unit
			var o_moving := o.velocity.length_squared() > 1.0
			if me_moving and not o_moving:
				w = 0.45
			elif not me_moving and o_moving:
				w = 1.3
			elif o._immobile or o.deployed:
				w = 1.6
		px += dx / d * overlap * w
		pz += dz / d * overlap * w
		cnt += 1
	_scratch.clear()
	if cnt == 0:
		_sep_vec = _sep_vec * 0.3 if _sep_vec.length_squared() > 0.04 else Vector3.ZERO
		if not me_moving and _sep_vec == Vector3.ZERO:
			_sep_t = 0.3 + float(entity_id % 5) * 0.03  # parado e sem vizinhos: verifica menos vezes
		return
	var v := Vector3(px, 0.0, pz) * 3.5
	var vmax := maxf(2.0, speed * 0.6)
	if v.length_squared() > vmax * vmax:
		v = v.normalized() * vmax
	_sep_vec = _sep_vec.lerp(v, 0.6)


## Aplica velocidade + separação à posição, respeitando células bloqueadas e limites do mapa.
func _apply_position(delta: float, desired_len: float) -> void:
	var cur := global_position
	var v := velocity + _sep_vec
	var nx := cur.x + v.x * delta
	var nz := cur.z + v.z * delta
	var pf := game.pathfinder
	var y := fly_height if is_air else 0.0
	if not is_air and pf != null and (v.x != 0.0 or v.z != 0.0):
		var np := Vector3(nx, 0.0, nz)
		if pf.is_blocked(np) and not pf.is_blocked(Vector3(cur.x, 0.0, cur.z)):
			if not pf.is_blocked(Vector3(nx, 0.0, cur.z)):
				nz = cur.z
				velocity.z *= 0.3
			elif not pf.is_blocked(Vector3(cur.x, 0.0, nz)):
				nx = cur.x
				velocity.x *= 0.3
			else:
				nx = cur.x
				nz = cur.z
				velocity = Vector3.ZERO
	var newp := Vector3(nx, y, nz)
	if pf != null and (v.x != 0.0 or v.z != 0.0):
		var bd := pf.bounds
		newp.x = clampf(nx, bd.position.x + radius, bd.end.x - radius)
		newp.z = clampf(nz, bd.position.y + radius, bd.end.y - radius)
	if v.x != 0.0 or v.z != 0.0:
		global_position = newp
	elif is_air and absf(cur.y - y) > 0.01:
		global_position = Vector3(cur.x, y, cur.z)
	# detecção de travamento
	if desired_len > 0.5 and move_target.is_finite():
		var moved := sqrt((newp.x - cur.x) * (newp.x - cur.x) + (newp.z - cur.z) * (newp.z - cur.z))
		if moved < desired_len * delta * 0.25:
			_stuck_t += delta
			if _stuck_t > 1.1 and _sidestep_t <= 0.0:
				var side := 1.0 if game.rng.randf() < 0.5 else -1.0
				var dir := Vector3(velocity.z, 0.0, -velocity.x)
				if dir.length_squared() < 0.01:
					dir = Vector3(cos(float(entity_id)), 0.0, sin(float(entity_id)))
				_sidestep_dir = dir.normalized() * side
				_sidestep_t = 0.45
		else:
			_stuck_t = maxf(0.0, _stuck_t - delta * 2.0)
	else:
		_stuck_t = maxf(0.0, _stuck_t - delta * 2.0)


# --------------------------------------------------------------- aeronaves

func _move_air(delta: float, can: bool) -> void:
	var spd_max := speed * get_status_mult("speed") if not statuses.is_empty() else speed
	var pos := global_position
	var engage := _engaging and _target_ok() and can
	var desired := Vector3.ZERO
	var heading_mode := false
	var face_target := false
	if can and engage:
		var t := target
		var tp := C.flat(t.global_position)
		var d := C.dist2d(pos, tp)
		var rng := get_attack_range() + t.radius + radius
		if rng >= 14.0:
			# paira e orbita devagar mantendo a distância ideal
			face_target = true
			var to := Vector3(tp.x - pos.x, 0.0, tp.z - pos.z)
			var dir := to / maxf(d, 0.01)
			if d > rng * 0.85:
				desired = dir * spd_max
			elif d < rng * 0.5:
				desired = -dir * spd_max * 0.5
			else:
				var tang := Vector3(-dir.z, 0.0, dir.x) * _orbit_sign
				desired = tang * spd_max * 0.3 + dir * (d - rng * 0.7) * 0.5
		else:
			# passes de ataque: aproxima, atravessa, sai e volta
			heading_mode = true
			_air_t += delta
			if _air_phase == 0:
				if _air_off == Vector3.ZERO or _air_t > 6.0:
					var a := float(entity_id) * 1.9 + game.elapsed
					_air_off = Vector3(cos(a), 0.0, sin(a)) * (1.5 + float(entity_id % 3))
					_air_t = 0.0
				var ap := tp + _air_off
				var dd := Vector3(ap.x - pos.x, 0.0, ap.z - pos.z)
				if dd.length_squared() > 0.01:
					desired = dd.normalized() * spd_max
				if d < maxf(t.radius + 3.0, 4.5):
					_air_phase = 1
					_air_t = 0.0
			else:
				desired = Vector3(sin(rotation.y), 0.0, cos(rotation.y)) * spd_max
				if d > rng * 0.8 + 8.0 or _air_t > 3.5:
					_air_phase = 0
					_air_t = 0.0
					_air_off = Vector3.ZERO
	elif can and move_target.is_finite():
		var to2 := Vector3(move_target.x - pos.x, 0.0, move_target.z - pos.z)
		var dl := to2.length()
		if dl > _arrive_tol():
			desired = to2 / dl * minf(spd_max, dl * 2.5 + 1.0)
		_air_phase = 0
	else:
		_air_phase = 0
	if heading_mode:
		var dyaw := atan2(desired.x, desired.z)
		_turn_to(dyaw, delta)
		var err := absf(angle_difference(rotation.y, dyaw))
		var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
		var want := spd_max * clampf(1.4 - err * 0.7, 0.35, 1.0)
		_cur_speed = move_toward(_cur_speed, want, _accel * delta)
		velocity = fwd * _cur_speed
	else:
		velocity = velocity.move_toward(desired, _accel * delta)
		_cur_speed = velocity.length()
		if desired.length_squared() > 0.25 and not face_target:
			_turn_to(atan2(desired.x, desired.z), delta)
		else:
			var fd := _facing_dir_wanted()
			if fd == Vector3.ZERO and face_target and _target_ok():
				fd = _flat_dir_from(pos, target.global_position)
			if fd != Vector3.ZERO:
				_turn_to(atan2(fd.x, fd.z), delta)
	_apply_position(delta, desired.length())


# ------------------------------------------------------------------ torre

func _update_turret(delta: float) -> void:
	if _turret == null:
		return
	var wanted := 0.0
	if _look_t > 0.0 and _look_pos.is_finite():
		wanted = angle_difference(rotation.y, atan2(_look_pos.x - global_position.x, _look_pos.z - global_position.z))
	elif _target_ok() and (_engaging or order == Order.MOVE or order == Order.HOLD or order == Order.CAPTURE or deployed or order == Order.IDLE):
		var t := target
		wanted = angle_difference(rotation.y, atan2(t.global_position.x - global_position.x, t.global_position.z - global_position.z))
	var cur := _turret.rotation.y
	var diff := angle_difference(cur, wanted)
	var step := maxf(turn_rate * 1.6, 3.0) * delta
	_turret.rotation.y = cur + clampf(diff, -step, step)
	_turret_err = absf(diff) if absf(diff) > step else 0.0


# ================================================================== visual

func _process(delta: float) -> void:
	if not alive or not visible_to_local or model == null or game == null:
		return
	if _fire_t > 0.0:
		_fire_t -= delta
	_recoil = maxf(0.0, _recoil - delta * 6.0)
	var spd := Vector2(velocity.x, velocity.z).length()
	_phase += delta * (4.0 + spd * 1.3)
	var stunned := not statuses.is_empty() and is_stunned()
	match uclass:
		C.UClass.INFANTRY:
			_anim_squad(delta, spd)
		C.UClass.VEHICLE:
			_anim_vehicle(delta, spd)
		C.UClass.AIRCRAFT:
			_anim_air(delta, spd)
	if stunned:
		model.rotation.z = sin(_phase * 5.0) * 0.1
		model.rotation.x = cos(_phase * 4.3) * 0.06
	elif uclass != C.UClass.AIRCRAFT:
		model.rotation.z = lerpf(model.rotation.z, 0.0, minf(1.0, delta * 8.0))
	# animação de cerco (veículos): achata e levanta a torre
	var dtarget := 1.0 if deployed else 0.0
	_deploy_vis = move_toward(_deploy_vis, dtarget, delta * 1.2)
	if _deploy_vis > 0.0 or dtarget > 0.0 or model.scale.y < _model_scale * 0.999:
		model.scale = Vector3(1.0 + 0.06 * _deploy_vis, 1.0 - 0.12 * _deploy_vis, 1.0 + 0.06 * _deploy_vis) * _model_scale
		if _turret != null:
			_turret.rotation.x = -0.35 * _deploy_vis


func _anim_squad(delta: float, spd: float) -> void:
	if _members.is_empty():
		var bounce := absf(sin(_phase)) * 0.05 * minf(spd, 4.0)
		model.position.y = bounce
		return
	var alive_n := mini(get_squad_alive(), _members.size())
	if _vis_alive < 0:
		_vis_alive = alive_n
	if alive_n < _vis_alive:
		var fx := _fx()
		for i in range(alive_n, mini(_vis_alive, _members.size())):
			if fx != null and is_instance_valid(_members[i]):
				fx.hit_spark(_members[i].global_position + Vector3(0, 1.0, 0), Color(1.0, 0.7, 0.3))
	_vis_alive = alive_n
	var moving := spd > 0.6
	var firing := _fire_t > 0.0
	for i in _members.size():
		var m := _members[i]
		if not is_instance_valid(m):
			continue
		m.visible = i < alive_n
		if i >= alive_n:
			continue
		var b := _member_base[i]
		var ph := _phase + float(i) * 1.7
		var y := b.y
		var z := b.z
		var x := b.x
		if moving:
			y += absf(sin(ph)) * 0.12
			x += sin(ph * 0.5) * 0.04
			m.rotation.x = lerpf(m.rotation.x, 0.12, minf(1.0, delta * 8.0))
		else:
			y += sin(_bob_seed + game.elapsed * 1.5 + float(i)) * 0.012
			m.rotation.x = lerpf(m.rotation.x, 0.0, minf(1.0, delta * 8.0))
		if firing:
			z -= 0.07 * (1.0 if (i + _shot_idx) % 2 == 0 else 0.4)
		m.position = Vector3(x, y, z)


func _anim_vehicle(delta: float, spd: float) -> void:
	var moving := spd > 0.5
	var by := 0.0
	if moving:
		by = sin(_phase * 1.3) * 0.025
	# inclinação por aceleração
	var fwd := Vector3(sin(rotation.y), 0.0, cos(rotation.y))
	var sp_f := velocity.dot(fwd)
	var pitch := clampf(-sp_f * 0.006, -0.05, 0.05)
	model.rotation.x = lerpf(model.rotation.x, pitch + (0.0 if _turret == null else 0.0), minf(1.0, delta * 6.0))
	model.position.y = by
	if _recoil > 0.0:
		if _turret != null:
			var tf := Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, _turret.rotation.y)
			_turret.position = _turret_base_pos + tf * _recoil * 0.22
		else:
			model.position.z = -_recoil * 0.12
	else:
		if _turret != null:
			_turret.position = _turret.position.lerp(_turret_base_pos, minf(1.0, delta * 10.0))
		model.position.z = lerpf(model.position.z, 0.0, minf(1.0, delta * 10.0))


func _anim_air(delta: float, spd: float) -> void:
	# inclinação lateral conforme a curva e arfagem conforme a velocidade; flutuação suave
	var yaw_rate := angle_difference(_prev_yaw, rotation.y) / maxf(delta, 0.0001)
	_prev_yaw = rotation.y
	var roll_t := clampf(-yaw_rate * 0.22, -0.55, 0.55) * clampf(spd / maxf(speed, 1.0), 0.2, 1.0)
	_roll = lerpf(_roll, roll_t, minf(1.0, delta * 5.0))
	model.rotation.z = _roll
	var pitch_t := clampf(spd / maxf(speed, 1.0), 0.0, 1.0) * 0.14
	model.rotation.x = lerpf(model.rotation.x, pitch_t, minf(1.0, delta * 4.0))
	model.position.y = sin(_bob_seed + game.elapsed * 1.8) * 0.22
