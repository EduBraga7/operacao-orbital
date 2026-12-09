class_name Entity
extends Node3D
## Base de toda entidade de simulação: Unit, Building, BaseHub, Turret, CapturePoint, SupplyCrate, ExpansionSite.
## OWNER: arquiteto (implementação completa). Subclasses sobrescrevem tick() chamando super.tick(delta).
##
## Regras:
##  - Entidades são criadas em código (Classe.new()), NÃO por cenas. O Game registra com register_entity().
##  - Toda a simulação roda dentro de Game._physics_process -> entity.tick(delta). Não use _physics_process próprio.
##  - Visual (model) é criado via autoload Models e anexado como filho.
##  - Convenção de frente dos modelos: +Z (use C.yaw_to(dir) para rotation.y).

signal died(entity: Entity, killer: Entity)

var game: Game = null
var entity_id: int = 0
var owner_id: int = C.NEUTRAL
var team: int = -1
var faction_id: String = ""
var def_id: String = ""
var def: Dictionary = {}
var kind: int = C.Kind.UNIT
var uclass: int = C.UClass.INFANTRY
var display_name: String = ""

var max_hp: float = 100.0
var hp: float = 100.0
var max_shield: float = 0.0
var shield: float = 0.0
## Escudo regenerado por segundo após `shield_delay` s sem sofrer dano.
var shield_regen: float = 0.0
var shield_delay: float = 4.0
## Redução percentual de dano (0..0.9) — vem de melhorias.
var armor: float = 0.0
## Vida regenerada por segundo após 6 s sem dano (mecânica CET "Reparo de Campo" e outras).
var regen_out_of_combat: float = 0.0
## Raio da "pegada" no chão (seleção, separação, alcance de ataque mede até a borda).
var radius: float = 1.0
## Altura visual (barra de vida, ponto de mira).
var height: float = 2.0
var vision: float = 20.0
## Valor (sup + ene) usado em recompensas de abate / pontos de líder.
var value: float = 0.0

var alive: bool = true
var selectable: bool = true
var targetable: bool = true
var is_air: bool = false
var selected: bool = false
## Atualizado pelo FogOfWar: entidade visível para o jogador local?
var visible_to_local: bool = true
## Já foi vista alguma vez pelo jogador local (prédios inimigos permanecem "lembrados").
var seen_by_local: bool = false
var last_damage_time: float = -1000.0
## status_id -> { "time": float, "mult": {stat: float}, "stun": bool, "dot": float, "hot": float, "source": Entity }
var statuses: Dictionary = {}
var model: Node3D = null

var _ring: MeshInstance3D = null


## Inicialização comum. Chamar ANTES de add_child (a posição pode ser definida depois).
func init_entity(p_game: Game, p_owner: int, p_def_id: String, p_def: Dictionary, p_kind: int, p_uclass: int) -> void:
	game = p_game
	owner_id = p_owner
	def_id = p_def_id
	def = p_def
	kind = p_kind
	uclass = p_uclass
	var p := get_player()
	if p != null:
		team = p.team
		faction_id = p.faction_id
	else:
		team = -1
	display_name = str(def.get("name", p_def_id))
	var cost: Dictionary = def.get("cost", {})
	value = float(cost.get("sup", 0)) + float(cost.get("ene", 0))
	name = "%s_%s" % [p_def_id, str(get_instance_id())]


func get_player() -> PlayerState:
	if game == null or owner_id < 0:
		return null
	return game.get_player(owner_id)


func is_enemy_of(other: Entity) -> bool:
	if other == null or not is_instance_valid(other):
		return false
	if owner_id < 0 or other.owner_id < 0:
		return false
	return team != other.team


func is_ally_of(other: Entity) -> bool:
	if other == null or not is_instance_valid(other):
		return false
	if owner_id < 0 or other.owner_id < 0:
		return false
	return team == other.team


func is_enemy_pid(pid: int) -> bool:
	if pid < 0 or owner_id < 0 or game == null:
		return false
	return game.are_enemies(pid, owner_id)


## Aplica dano. attacker_class = C.UClass do atacante (-1 = sem multiplicador pedra-papel-tesoura).
## flags: { "ignore_shield": bool, "ignore_armor": bool, "no_rps": bool, "is_dot": bool, "splash": bool }
## Retorna o dano efetivamente causado (escudo + vida).
func take_damage(amount: float, attacker: Entity = null, attacker_class: int = -1, flags: Dictionary = {}) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	var mult := 1.0
	if attacker_class >= 0 and not flags.get("no_rps", false):
		mult *= CombatRules.rps_mult(attacker_class, uclass)
	mult *= get_status_mult("damage_taken")
	var dmg := amount * mult
	if not flags.get("ignore_armor", false):
		dmg *= (1.0 - clampf(armor, 0.0, 0.9))
	var dealt := 0.0
	if shield > 0.0 and not flags.get("ignore_shield", false):
		var absorbed := minf(shield, dmg)
		shield -= absorbed
		dmg -= absorbed
		dealt += absorbed
	var hp_loss := minf(hp, dmg)
	hp -= hp_loss
	dealt += hp_loss
	if game != null:
		last_damage_time = game.elapsed
		if dealt > 0.0:
			game.on_entity_damaged(self, attacker, dealt)
	if hp <= 0.0:
		die(attacker if (attacker != null and is_instance_valid(attacker)) else null)
	return dealt


## Cura vida (não ultrapassa max_hp). Retorna quanto curou.
func heal(amount: float) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	var before := hp
	hp = minf(max_hp, hp + amount)
	return hp - before


func restore_shield(amount: float) -> void:
	if not alive or max_shield <= 0.0:
		return
	shield = minf(max_shield, shield + amount)


func die(killer: Entity = null) -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	if selected:
		set_selected(false)
	if game != null:
		game.on_entity_died(self, killer)
	died.emit(self, killer)
	_on_death(killer)
	queue_free()


## Virtual: limpeza específica da subclasse (liberar slot, reembolsar fila, etc.).
func _on_death(_killer: Entity) -> void:
	pass


## Virtual: chamado no ATACANTE quando ele abate `victim` (veterania).
func on_kill(_victim: Entity) -> void:
	pass


## Virtual: reaplica modificadores do jogador (melhorias concluídas). Preserve a proporção de vida.
func refresh_stats() -> void:
	pass


# ------------------------------------------------------------------- status

## params: { "mult": {"damage": 1.3, "speed": 0.5, "damage_taken": 0.6, "attack_speed": 1.4, "range": 1.2},
##           "stun": true, "dot": dps, "hot": hps, "source": Entity }
## Reaplicar o mesmo id renova a duração (mantém o maior tempo restante).
func apply_status(id: String, duration: float, params: Dictionary = {}) -> void:
	if not alive:
		return
	var s: Dictionary = params.duplicate()
	s["time"] = duration
	if statuses.has(id):
		s["time"] = maxf(duration, float(statuses[id].get("time", 0.0)))
	statuses[id] = s


func remove_status(id: String) -> void:
	statuses.erase(id)


func has_status(id: String) -> bool:
	return statuses.has(id)


## Produto dos multiplicadores de todos os status ativos para `stat`.
func get_status_mult(stat: String) -> float:
	var m := 1.0
	for s in statuses.values():
		var mults: Dictionary = s.get("mult", {})
		if mults.has(stat):
			m *= float(mults[stat])
	return m


func is_stunned() -> bool:
	for s in statuses.values():
		if s.get("stun", false):
			return true
	return false


func get_hp_ratio() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)


func get_shield_ratio() -> float:
	if max_shield <= 0.0:
		return 0.0
	return clampf(shield / max_shield, 0.0, 1.0)


func is_damaged() -> bool:
	return hp < max_hp - 0.5 or (max_shield > 0.0 and shield < max_shield - 0.5)


# ----------------------------------------------------------------- posição

func get_aim_point() -> Vector3:
	return global_position + Vector3(0.0, height * 0.5, 0.0)


func get_ground_pos() -> Vector3:
	return Vector3(global_position.x, 0.0, global_position.z)


## Distância 2D (XZ) de `pos` até a BORDA desta entidade.
func edge_distance_to(pos: Vector3) -> float:
	return maxf(0.0, C.dist2d(global_position, pos) - radius)


# ----------------------------------------------------------------- seleção

func set_selected(v: bool) -> void:
	selected = v
	if v and _ring == null:
		_ring = MeshInstance3D.new()
		_ring.name = "SelectionRing"
		var tm := TorusMesh.new()
		tm.inner_radius = radius * 1.05
		tm.outer_radius = radius * 1.05 + clampf(radius * 0.12, 0.12, 0.45)
		tm.rings = 32
		tm.ring_segments = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = _relation_color()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = false
		tm.material = mat
		_ring.mesh = tm
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.scale = Vector3(1.0, 0.15, 1.0)
		add_child(_ring)
	if _ring != null:
		_ring.visible = v
		if v:
			_ring.global_position = Vector3(global_position.x, 0.08, global_position.z)


func _relation_color() -> Color:
	if game == null or owner_id < 0:
		return Color(1.0, 0.9, 0.3, 0.9)
	var lp := game.get_local_player()
	if lp == null:
		return Color(0.4, 1.0, 0.55, 0.9)
	if owner_id == lp.id:
		return Color(0.35, 1.0, 0.55, 0.95)
	if team == lp.team:
		return Color(0.35, 0.8, 1.0, 0.9)
	return Color(1.0, 0.3, 0.25, 0.95)


# ------------------------------------------------------------------- tick

## Chamado pelo Game a cada frame de física. Subclasses: chame super.tick(delta) primeiro.
func tick(delta: float) -> void:
	if not statuses.is_empty():
		_tick_statuses(delta)
	if not alive:
		return
	var now := game.elapsed if game != null else 0.0
	if max_shield > 0.0 and shield < max_shield and shield_regen > 0.0 and now - last_damage_time >= shield_delay:
		shield = minf(max_shield, shield + shield_regen * delta)
	if regen_out_of_combat > 0.0 and hp < max_hp and now - last_damage_time >= 6.0:
		hp = minf(max_hp, hp + regen_out_of_combat * delta)
	if _ring != null and _ring.visible:
		_ring.global_position = Vector3(global_position.x, 0.08, global_position.z)


func _tick_statuses(delta: float) -> void:
	var expired: Array = []
	for id in statuses.keys():
		var s: Dictionary = statuses[id]
		s["time"] = float(s.get("time", 0.0)) - delta
		var dot := float(s.get("dot", 0.0))
		if dot > 0.0 and alive:
			var src: Entity = null
			var raw_src = s.get("source", null)
			if raw_src != null and is_instance_valid(raw_src):
				src = raw_src
			take_damage(dot * delta, src, -1, {"no_rps": true, "is_dot": true})
			if not alive:
				return
		var hot := float(s.get("hot", 0.0))
		if hot > 0.0:
			heal(hot * delta)
		if s["time"] <= 0.0:
			expired.append(id)
	for id in expired:
		statuses.erase(id)
