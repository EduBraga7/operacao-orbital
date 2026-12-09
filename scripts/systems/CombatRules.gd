class_name CombatRules
extends RefCounted
## Regras de combate (pedra-papel-tesoura, aplicação de acertos e dano em área). OWNER: arquiteto.
##
## Triângulo: Infantaria > Aeronaves (e cumpre papel anti-tanque com unidades específicas),
##            Veículos > Infantaria, Aeronaves > Veículos.
## Estruturas recebem dano normal; veículos causam bônus em estruturas.

const RPS_ADV := 1.5
const RPS_DIS := 0.7
const VEHICLE_VS_BUILDING := 1.25


static func rps_mult(attacker_class: int, target_class: int) -> float:
	if attacker_class < 0:
		return 1.0
	if target_class == C.UClass.BUILDING:
		return VEHICLE_VS_BUILDING if attacker_class == C.UClass.VEHICLE else 1.0
	match attacker_class:
		C.UClass.INFANTRY:
			if target_class == C.UClass.AIRCRAFT:
				return RPS_ADV
			if target_class == C.UClass.VEHICLE:
				return RPS_DIS
		C.UClass.VEHICLE:
			if target_class == C.UClass.INFANTRY:
				return RPS_ADV
			if target_class == C.UClass.AIRCRAFT:
				return RPS_DIS
		C.UClass.AIRCRAFT:
			if target_class == C.UClass.VEHICLE:
				return RPS_ADV
			if target_class == C.UClass.INFANTRY:
				return RPS_DIS
	return 1.0


## A arma consegue atingir este alvo (ar/terra)?
static func can_weapon_hit(weapon: Dictionary, target: Entity) -> bool:
	if target == null or not is_instance_valid(target) or not target.alive or not target.targetable:
		return false
	if target.is_air:
		return bool(weapon.get("hits_air", true))
	return bool(weapon.get("hits_ground", true))


## Multiplicador extra da arma por classe do alvo: weapon.bonus_vs = {"vehicle": 1.3, "building": 1.5}
static func bonus_mult(weapon: Dictionary, target: Entity) -> float:
	var b: Dictionary = weapon.get("bonus_vs", {})
	if b.is_empty() or target == null:
		return 1.0
	return float(b.get(C.uclass_to_string(target.uclass), 1.0))


## Aplica um acerto de arma no impacto. Chamado pelo Effects (imediato para armas hitscan,
## na chegada para projéteis). `attacker` pode ter morrido: passe atk_owner/atk_class separadamente.
## `damage` já deve conter os multiplicadores do atacante (melhorias, veterania, buffs).
## weapon pode conter: splash (raio), ignore_shield, stun (s), dot ({"dps": x, "time": t}), slow ({"mult": 0.6, "time": t})
static func apply_hit(game: Game, attacker: Entity, target: Entity, pos: Vector3, damage: float, weapon: Dictionary, atk_owner: int, atk_class: int) -> void:
	if game == null:
		return
	var atk: Entity = attacker if (attacker != null and is_instance_valid(attacker)) else null
	var flags := {"ignore_shield": bool(weapon.get("ignore_shield", false)), "ignore_armor": bool(weapon.get("ignore_armor", false))}
	var direct_hit := false
	if target != null and is_instance_valid(target) and target.alive:
		direct_hit = true
		target.take_damage(damage * bonus_mult(weapon, target), atk, atk_class, flags)
		_apply_on_hit_status(weapon, target, atk)
	var splash := float(weapon.get("splash", 0.0))
	if splash > 0.0:
		var sflags := flags.duplicate()
		sflags["splash"] = true
		for e in game.query_radius(pos, splash):
			if e == target and direct_hit:
				continue
			if not e.alive or not e.targetable or not game.are_enemies(atk_owner, e.owner_id):
				continue
			if e.is_air and not bool(weapon.get("hits_air", true)):
				continue
			if not e.is_air and not bool(weapon.get("hits_ground", true)):
				continue
			var d := C.dist2d(e.global_position, pos)
			var falloff := clampf(1.0 - 0.5 * (d / maxf(splash, 0.01)), 0.5, 1.0)
			e.take_damage(damage * 0.75 * falloff * bonus_mult(weapon, e), atk, atk_class, sflags)


static func _apply_on_hit_status(weapon: Dictionary, target: Entity, atk: Entity) -> void:
	if not target.alive:
		return
	var stun := float(weapon.get("stun", 0.0))
	if stun > 0.0:
		target.apply_status("stun", stun, {"stun": true})
	var dot: Dictionary = weapon.get("dot", {})
	if not dot.is_empty():
		target.apply_status("burn", float(dot.get("time", 3.0)), {"dot": float(dot.get("dps", 5.0)), "source": atk})
	var slow: Dictionary = weapon.get("slow", {})
	if not slow.is_empty():
		target.apply_status("slow", float(slow.get("time", 2.0)), {"mult": {"speed": float(slow.get("mult", 0.6))}})


## Dano em área genérico (habilidades e poderes). Atinge apenas inimigos de atk_owner.
## affects: [] = todos; ou lista de "infantry"/"vehicle"/"aircraft"/"building".
## Retorna quantas entidades foram atingidas.
static func damage_area(game: Game, pos: Vector3, radius: float, damage: float, atk_owner: int, atk_class: int, attacker: Entity = null, flags: Dictionary = {}, affects: Array = []) -> int:
	if game == null:
		return 0
	var atk: Entity = attacker if (attacker != null and is_instance_valid(attacker)) else null
	var hits := 0
	for e in game.query_radius(pos, radius):
		if not e.alive or not e.targetable or not game.are_enemies(atk_owner, e.owner_id):
			continue
		if not affects.is_empty() and not affects.has(C.uclass_to_string(e.uclass)):
			continue
		var d := C.dist2d(e.global_position, pos)
		var falloff := clampf(1.0 - 0.4 * (d / maxf(radius, 0.01)), 0.6, 1.0)
		e.take_damage(damage * falloff, atk, atk_class, flags)
		hits += 1
	return hits
