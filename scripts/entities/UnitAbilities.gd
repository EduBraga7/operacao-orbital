class_name UnitAbilities
extends RefCounted
## Implementação das 12 habilidades de unidade (docs/ARCHITECTURE.md §6.6). OWNER: agente units.
## Funções estáticas chamadas por Unit.use_ability / Unit.tick. Estado contínuo (cone, salva, aura, canalização)
## fica em Unit.fx_list / Unit.channel. Dano de habilidade NÃO aplica pedra-papel-tesoura (atk_class = -1):
## os números do conteúdo valem como escritos (multiplicados só por get_damage_mult do conjurador).


static func team_color(u: Unit) -> Color:
	var p := u.get_player()
	if p != null:
		return p.color
	return Color(0.4, 0.8, 1.0)


## Cor de brilho da facção (explosões, feixes).
static func fx_color(u: Unit) -> Color:
	var p := u.get_player()
	if p != null:
		var cols: Dictionary = p.faction.get("colors", {})
		if cols.has("glow"):
			var c: Color = cols["glow"]
			return c
	return Color(1.0, 0.7, 0.3)


static func _fx(u: Unit) -> Effects:
	if u.game == null:
		return null
	return u.game.effects


static func _flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if d.length_squared() < 0.0001:
		return Vector3.ZERO
	return d.normalized()


static func _rand(u: Unit) -> float:
	if u.game != null:
		return u.game.rng.randf()
	return randf()


## Converte o nome de projétil dos dados para um "kind" de Effects.launch.
static func launch_kind(proj: String, air: bool, fallback: String) -> String:
	match proj:
		"rocket", "missile":
			return "rocket"
		"plasma", "laser", "beam":
			return "plasma"
		"shell", "artillery", "bomb":
			return "bomb" if air else ("artillery" if proj == "artillery" else ("bomb" if proj == "bomb" else "shell"))
		"grenade":
			return "grenade"
	return fallback


static func _valid_enemy(u: Unit, e: Entity) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	return e.alive and e.targetable and u.is_enemy_of(e)


static func enemies_in(u: Unit, pos: Vector3, r: float) -> Array[Entity]:
	var out: Array[Entity] = []
	if u.game == null:
		return out
	for e in u.game.query_radius(pos, r):
		if e.alive and e.targetable and u.game.are_enemies(u.owner_id, e.owner_id):
			out.append(e)
	return out


static func allies_in(u: Unit, pos: Vector3, r: float) -> Array[Entity]:
	var out: Array[Entity] = []
	if u.game == null:
		return out
	for e in u.game.query_radius(pos, r):
		if e.alive and e.owner_id >= 0 and e.team == u.team:
			out.append(e)
	return out


# ------------------------------------------------------------------ resolução

## Resolve alvo/alcance. Retorna {"ok", "reason", "pos", "ent", "in_range"}.
static func resolve(u: Unit, tpos: Vector3, tent: Entity) -> Dictionary:
	var ab := u.ability
	var typ := str(ab.get("type", ""))
	var tt := str(ab.get("target", "self"))
	var rng := float(ab.get("range", 0.0))
	var res := {"ok": true, "reason": "", "pos": u.global_position, "ent": null, "in_range": true}
	if typ == "deploy_mode" or tt == "self":
		if typ == "heal_pulse" and not _has_heal_need(u):
			return {"ok": false, "reason": "Nenhum aliado ferido por perto", "pos": u.global_position, "ent": null, "in_range": true}
		return res
	if tt == "enemy":
		var e: Entity = null
		if _valid_enemy(u, tent):
			e = tent
		else:
			var origin := tpos if tpos.is_finite() else u.global_position
			var reach := maxf(rng, 8.0) + (10.0 if tpos.is_finite() else 0.0)
			if u.game != null:
				e = u.game.find_nearest_enemy(u.owner_id, origin, reach, true, true)
		if e == null or not is_instance_valid(e) or not e.alive:
			return {"ok": false, "reason": "Alvo inválido", "pos": u.global_position, "ent": null, "in_range": false}
		res["pos"] = e.global_position
		res["ent"] = e
		var d := C.dist2d(u.global_position, e.global_position) - e.radius - u.radius
		res["in_range"] = rng <= 0.0 or d <= rng
		return res
	# "point"
	if rng <= 0.0 and typ != "blink":
		return res
	var pos := Vector3.INF
	if tpos.is_finite():
		pos = tpos
	elif tent != null and is_instance_valid(tent) and tent.alive:
		pos = tent.global_position
	elif u.game != null:
		var e2: Entity = u.game.find_nearest_enemy(u.owner_id, u.global_position, maxf(rng, 8.0), true, true)
		if e2 != null and is_instance_valid(e2):
			pos = e2.global_position
	if not pos.is_finite():
		return {"ok": false, "reason": "Alvo inválido", "pos": u.global_position, "ent": null, "in_range": false}
	res["pos"] = Vector3(pos.x, 0.0, pos.z)
	if typ == "blink":
		res["in_range"] = true
	else:
		res["in_range"] = C.dist2d(u.global_position, pos) <= rng
	return res


static func _has_heal_need(u: Unit) -> bool:
	var ab := u.ability
	var r := float(ab.get("radius", 8.0))
	var affects: Array = ab.get("affects", [])
	for e in allies_in(u, u.global_position, r):
		if not affects.is_empty() and not affects.has(C.uclass_to_string(e.uclass)):
			continue
		if e.is_damaged():
			return true
	return false


## Está dentro do alcance para conjurar? (usado pela ordem ABILITY).
static func is_in_range(u: Unit, pos: Vector3, ent: Entity) -> bool:
	var rng := float(u.ability.get("range", 0.0))
	if rng <= 0.0 or str(u.ability.get("type", "")) == "blink":
		return true
	var d := C.dist2d(u.global_position, pos) - u.radius
	if ent != null and is_instance_valid(ent):
		d -= ent.radius
	return d <= rng


# ---------------------------------------------------------------------- cast

static func cast(u: Unit, pos: Vector3, ent: Entity) -> void:
	var typ := str(u.ability.get("type", ""))
	if pos.is_finite() and C.dist2d(pos, u.global_position) > 0.5:
		u.look_at_pos(pos, 0.45)
	match typ:
		"aoe_damage":
			_cast_aoe(u, pos)
		"single_shot":
			_cast_single(u, pos, ent)
		"dot_cone":
			_cast_cone(u, pos)
		"salvo":
			_cast_salvo(u, pos)
		"self_buff":
			_cast_self_buff(u)
		"emp_pulse":
			_cast_emp(u, pos)
		"aura_buff":
			_cast_aura(u)
		"heal_pulse":
			_cast_heal(u)
		"blink":
			_cast_blink(u, pos)
		"deploy_mode":
			u.toggle_deploy()
		"spawn_drones":
			_cast_drones(u)
		"beam_channel":
			_cast_beam(u, ent)


## --- aoe_damage
static func _cast_aoe(u: Unit, pos: Vector3) -> void:
	var ab := u.ability
	var dmg := float(ab.get("damage", 50.0)) * u.get_damage_mult()
	var radius := float(ab.get("radius", 5.0))
	var delay := maxf(0.05, float(ab.get("delay", 0.6)))
	var col := fx_color(u)
	var fx := _fx(u)
	var wr: WeakRef = weakref(u)
	var g := u.game
	var owner := u.owner_id
	var flags := {"splash": true}
	var impact := func(p: Vector3) -> void:
		var atk: Entity = null
		var r = wr.get_ref()
		if r != null and r.alive:
			atk = r
		CombatRules.damage_area(g, p, radius, dmg, owner, -1, atk, flags)
		var f := g.effects
		if f != null:
			f.explosion(p, clampf(radius * 0.3, 0.8, 4.0), col)
			f.shockwave(p, radius, col, 0.45)
		Sfx.play("explosion_big", p)
	if pos.distance_to(u.global_position) < 0.6 or fx == null:
		# centrada em si mesma (ou sem efeitos): detona quase de imediato; mostra a área antes
		if fx != null:
			fx.zone(pos, radius, Color(col.r, col.g, col.b, 0.35), minf(delay, 0.25) + 0.1)
		if fx == null:
			impact.call(pos)
		else:
			u.get_tree().create_timer(minf(delay, 0.25)).timeout.connect(func() -> void: impact.call(pos))
		return
	var origin := u.get_muzzle(pos)
	var dist := C.dist2d(origin, pos)
	var speed := maxf(6.0, dist / delay)
	var kind := "bomb" if u.is_air else "grenade"
	var arc := 0.0 if u.is_air else clampf(dist * 0.25, 1.5, 6.0)
	fx.launch(origin, Vector3(pos.x, 0.0, pos.z), kind, speed, impact, null, arc, col)
	fx.zone(pos, radius, Color(col.r, col.g, col.b, 0.35), delay + 0.1)


## --- single_shot
static func _cast_single(u: Unit, pos: Vector3, ent: Entity) -> void:
	var ab := u.ability
	if ent == null or not is_instance_valid(ent):
		return
	var dmg := float(ab.get("damage", 100.0)) * u.get_damage_mult()
	var stun := float(ab.get("stun", 0.0))
	var flags := {"ignore_shield": bool(ab.get("ignore_shield", false)), "ignore_armor": bool(ab.get("ignore_armor", false)), "no_rps": true}
	var splash := float(ab.get("radius", 0.0))
	var col := fx_color(u)
	var fx := _fx(u)
	var wr: WeakRef = weakref(u)
	var tr: WeakRef = weakref(ent)
	var g := u.game
	var owner := u.owner_id
	var impact := func(p: Vector3) -> void:
		var atk: Entity = null
		var r = wr.get_ref()
		if r != null and r.alive:
			atk = r
		var t = tr.get_ref()
		if t != null and t.alive:
			t.take_damage(dmg, atk, -1, flags)
			if stun > 0.0 and t.alive:
				t.apply_status("stun", stun, {"stun": true})
				if g.effects != null:
					g.effects.floating_text(t.global_position + Vector3(0, t.height + 1.0, 0), "Atordoado", Color(1, 0.9, 0.3))
		if splash > 0.0:
			CombatRules.damage_area(g, p, splash, dmg * 0.5, owner, -1, atk, flags)
		var f := g.effects
		if f != null:
			f.explosion(p, 1.0 + splash * 0.2, col)
			f.hit_spark(p, col)
		Sfx.play("explosion_small", p)
	if fx == null:
		impact.call(ent.get_aim_point())
		return
	var origin := u.get_muzzle(ent.global_position)
	var kind := launch_kind(str(ab.get("projectile", "")), false, "shell" if u.uclass == C.UClass.VEHICLE else "rocket")
	fx.launch(origin, ent.get_aim_point(), kind, 70.0, impact, ent, 0.0, col)
	fx.muzzle_flash(origin, col)
	Sfx.play("shot_cannon" if kind == "shell" else "shot_rocket", origin)


## --- dot_cone
static func _cast_cone(u: Unit, pos: Vector3) -> void:
	var ab := u.ability
	var dir := _flat_dir(u.global_position, pos)
	if dir == Vector3.ZERO:
		dir = Vector3(sin(u.rotation.y), 0.0, cos(u.rotation.y))
	u.fx_list.append({
		"t": "cone", "left": float(ab.get("duration", 3.0)), "acc": 0.0, "fxacc": 0.0, "dir": dir,
		"range": float(ab.get("range", 10.0)), "angle": float(ab.get("angle", 50.0)),
		"dps": float(ab.get("dps", 30.0)),
	})
	Sfx.play("shot_flame", u.global_position)


static func _tick_cone(u: Unit, eff: Dictionary, delta: float) -> bool:
	eff["left"] = float(eff["left"]) - delta
	eff["acc"] = float(eff["acc"]) + delta
	eff["fxacc"] = float(eff["fxacc"]) + delta
	var dir: Vector3 = eff["dir"]
	var rng: float = eff["range"]
	var ang: float = eff["angle"]
	var origin := u.get_muzzle(u.global_position + dir * 5.0)
	u.look_at_pos(u.global_position + dir * 10.0, 0.25)
	if float(eff["fxacc"]) >= 0.25:
		eff["fxacc"] = 0.0
		var fx := _fx(u)
		if fx != null:
			fx.cone(origin, dir, rng, ang, fx_color(u), 0.3)
	if float(eff["acc"]) >= 0.2 or float(eff["left"]) <= 0.0:
		var dt: float = eff["acc"]
		eff["acc"] = 0.0
		var dmg: float = float(eff["dps"]) * dt * u.get_damage_mult()
		var half := deg_to_rad(ang * 0.5)
		for e in u.game.query_radius(u.global_position, rng):
			if not e.alive or not e.targetable or not u.game.are_enemies(u.owner_id, e.owner_id):
				continue
			var to := Vector3(e.global_position.x - u.global_position.x, 0.0, e.global_position.z - u.global_position.z)
			var dist := to.length()
			if dist - e.radius > rng:
				continue
			if dist > 0.01:
				var a := absf(dir.angle_to(to / dist))
				var slack := atan2(e.radius, maxf(dist, 0.5))
				if a > half + slack:
					continue
			e.take_damage(dmg, u, -1, {"no_rps": true, "is_dot": true})
			if not u.alive:
				return true
	return float(eff["left"]) <= 0.0


## --- salvo
static func _cast_salvo(u: Unit, pos: Vector3) -> void:
	var ab := u.ability
	var count := maxi(1, int(ab.get("count", 6)))
	var dur := maxf(0.1, float(ab.get("duration", 2.0)))
	var wp := str(u.weapon.get("projectile", ""))
	var def_kind := "rocket"
	if wp == "plasma":
		def_kind = "plasma"
	elif u.is_air and not bool(u.weapon.get("hits_air", true)) and wp != "rocket" and wp != "missile":
		def_kind = "bomb"
	var kind := launch_kind(str(ab.get("projectile", "")), u.is_air, def_kind)
	var radius := float(ab.get("radius", 6.0))
	var dir := _flat_dir(u.global_position, pos)
	if dir == Vector3.ZERO:
		dir = Vector3(sin(u.rotation.y), 0.0, cos(u.rotation.y))
	u.fx_list.append({
		"t": "salvo", "count": count, "fired": 0, "interval": dur / float(count), "acc": 0.0,
		"pos": pos, "radius": radius, "dmg": float(ab.get("damage", 40.0)),
		"splash": float(ab.get("splash", maxf(2.5, radius * 0.3))), "kind": kind, "dir": dir,
	})
	Sfx.play("shot_rocket", u.global_position)


static func _tick_salvo(u: Unit, eff: Dictionary, delta: float) -> bool:
	eff["acc"] = float(eff["acc"]) + delta
	var interval: float = eff["interval"]
	var count: int = eff["count"]
	while int(eff["fired"]) < count and float(eff["acc"]) >= 0.0:
		_salvo_shot(u, eff)
		eff["fired"] = int(eff["fired"]) + 1
		eff["acc"] = float(eff["acc"]) - interval
	return int(eff["fired"]) >= count


static func _salvo_shot(u: Unit, eff: Dictionary) -> void:
	var center: Vector3 = eff["pos"]
	var radius: float = eff["radius"]
	var kind: String = eff["kind"]
	var dir: Vector3 = eff["dir"]
	var i: int = eff["fired"]
	var count: int = eff["count"]
	var p := center
	if kind == "bomb" or (u.is_air and kind != "rocket" and kind != "plasma"):
		# tapete: bombas ao longo da direção do voo
		var frac := (float(i) + 0.5) / float(count) * 2.0 - 1.0
		var perp := Vector3(-dir.z, 0.0, dir.x)
		p = center + dir * radius * frac + perp * (_rand(u) - 0.5) * radius * 0.5
	else:
		var ang := _rand(u) * TAU
		var rr := sqrt(_rand(u)) * radius
		p = center + Vector3(cos(ang) * rr, 0.0, sin(ang) * rr)
	p.y = 0.0
	var dmg := float(eff["dmg"]) * u.get_damage_mult()
	var splash: float = eff["splash"]
	var col := fx_color(u)
	var g := u.game
	var owner := u.owner_id
	var wr: WeakRef = weakref(u)
	var impact := func(ip: Vector3) -> void:
		var atk: Entity = null
		var r = wr.get_ref()
		if r != null and r.alive:
			atk = r
		CombatRules.damage_area(g, ip, splash, dmg, owner, -1, atk, {"splash": true})
		var f := g.effects
		if f != null:
			f.explosion(ip, clampf(splash * 0.3, 0.6, 3.0), col)
	var fx := _fx(u)
	if fx == null:
		impact.call(p)
		return
	var origin := u.get_muzzle(p)
	var speed := 22.0 if kind == "bomb" else (40.0 if kind == "plasma" else 50.0)
	fx.launch(origin, p, kind, speed, impact, null, 0.0, col)
	fx.muzzle_flash(origin, col)
	if i % 3 == 0:
		Sfx.play("shot_rocket" if kind != "plasma" else "shot_plasma", origin)


## --- self_buff
static func _cast_self_buff(u: Unit) -> void:
	var ab := u.ability
	var mult: Dictionary = ab.get("mult", {})
	var dur := float(ab.get("duration", 6.0))
	u.apply_status("buff_" + str(ab.get("id", "self")), dur, {"mult": mult, "source": u})
	var fx := _fx(u)
	if fx != null:
		var col := fx_color(u)
		fx.shockwave(u.global_position, maxf(2.5, u.radius * 2.2), col, 0.5)
		fx.floating_text(u.global_position + Vector3(0, u.height + 1.2, 0), str(ab.get("name", "Reforço")), col)


## --- emp_pulse
static func _cast_emp(u: Unit, pos: Vector3) -> void:
	var ab := u.ability
	var radius := float(ab.get("radius", 10.0))
	var stun := float(ab.get("stun", 2.0))
	var drain := float(ab.get("shield_drain", 0.0))
	var affects: Array = ab.get("affects", [])
	var center := pos if (pos.is_finite() and float(ab.get("range", 0.0)) > 0.0) else u.global_position
	var col := Color(0.45, 0.85, 1.0)
	var hit := 0
	for e in enemies_in(u, center, radius):
		if not affects.is_empty() and not affects.has(C.uclass_to_string(e.uclass)):
			continue
		if stun > 0.0:
			e.apply_status("stun", stun, {"stun": true})
		if drain > 0.0 and e.max_shield > 0.0:
			var amt := drain if drain > 1.0 else drain * e.max_shield
			e.shield = maxf(0.0, e.shield - amt)
			e.last_damage_time = u.game.elapsed
		hit += 1
	var fx := _fx(u)
	if fx != null:
		fx.shockwave(center, radius, col, 0.6)
		fx.explosion(center + Vector3(0, 1.0, 0), clampf(radius * 0.2, 1.0, 3.0), col)
		if hit > 0:
			fx.floating_text(center + Vector3(0, 3.0, 0), "PEM x%d" % hit, col)
	Sfx.play("power_emp", center)


## --- aura_buff
static func _cast_aura(u: Unit) -> void:
	var ab := u.ability
	u.fx_list.append({
		"t": "aura", "left": float(ab.get("duration", 8.0)), "acc": 1.0, "pulse": 0.0,
		"radius": float(ab.get("radius", 10.0)), "mult": ab.get("mult", {}), "id": "aura_" + str(ab.get("id", "aura")),
	})
	var fx := _fx(u)
	if fx != null:
		fx.floating_text(u.global_position + Vector3(0, u.height + 1.2, 0), str(ab.get("name", "Aura")), fx_color(u))


static func _tick_aura(u: Unit, eff: Dictionary, delta: float) -> bool:
	eff["left"] = float(eff["left"]) - delta
	eff["acc"] = float(eff["acc"]) + delta
	eff["pulse"] = float(eff["pulse"]) + delta
	var radius: float = eff["radius"]
	if float(eff["acc"]) >= 0.4:
		eff["acc"] = 0.0
		var mult: Dictionary = eff["mult"]
		var sid: String = eff["id"]
		for e in allies_in(u, u.global_position, radius):
			e.apply_status(sid, 0.9, {"mult": mult, "source": u})
	if float(eff["pulse"]) >= 1.4:
		eff["pulse"] = 0.0
		var fx := _fx(u)
		if fx != null:
			fx.shockwave(u.global_position, radius, fx_color(u), 0.8)
	return float(eff["left"]) <= 0.0


## --- heal_pulse
static func _cast_heal(u: Unit) -> void:
	var ab := u.ability
	var r := float(ab.get("radius", 8.0))
	var hp_amt := float(ab.get("heal", 0.0))
	var sh_amt := float(ab.get("shield", 0.0))
	var affects: Array = ab.get("affects", [])
	var total := 0.0
	var col := Color(0.4, 1.0, 0.6)
	var fx := _fx(u)
	for e in allies_in(u, u.global_position, r):
		if not affects.is_empty() and not affects.has(C.uclass_to_string(e.uclass)):
			continue
		var h := hp_amt if hp_amt > 1.0 else hp_amt * e.max_hp
		if h > 0.0:
			var got := e.heal(h)
			total += got
			if got > 0.5 and fx != null:
				fx.hit_spark(e.get_aim_point(), col)
		var s := sh_amt if sh_amt > 1.0 else sh_amt * e.max_shield
		if s > 0.0 and e.max_shield > 0.0:
			var before := e.shield
			e.restore_shield(s)
			total += e.shield - before
	if fx != null:
		fx.shockwave(u.global_position, r, col, 0.6)
		if total > 0.5:
			fx.floating_text(u.global_position + Vector3(0, u.height + 1.2, 0), "+%d" % int(total), col)
	Sfx.play("power_heal", u.global_position)


## --- blink
static func _cast_blink(u: Unit, pos: Vector3) -> void:
	var dist := float(u.ability.get("distance", 14.0))
	var from := u.global_position
	var dir := _flat_dir(from, pos)
	if dir == Vector3.ZERO:
		dir = Vector3(sin(u.rotation.y), 0.0, cos(u.rotation.y))
	var d := minf(dist, C.dist2d(from, pos)) if pos.is_finite() else dist
	d = maxf(d, 2.0)
	var dest := from + dir * d
	var pf := u.game.pathfinder if u.game != null else null
	if not u.is_air and pf != null:
		var n := 0
		while n < 8 and pf.is_blocked(dest) and d > 2.0:
			d = maxf(2.0, d - 2.0)
			dest = from + dir * d
			n += 1
		dest = pf.nearest_free(dest, 8)
	if pf != null:
		dest = pf.clamp_to_bounds(dest, u.radius)
	var fx := _fx(u)
	var col := fx_color(u)
	if fx != null:
		fx.teleport_flash(from, col)
	u.teleport_to(dest)
	if fx != null:
		fx.teleport_flash(u.global_position, col)
	Sfx.play("teleport", u.global_position)


## --- spawn_drones
static func _cast_drones(u: Unit) -> void:
	var ab := u.ability
	var uid := str(ab.get("unit_id", ""))
	var count := maxi(1, int(ab.get("count", 3)))
	var dur := float(ab.get("duration", 20.0))
	var alive_drones: Array = []
	for d in u.drones:
		if is_instance_valid(d) and d.alive:
			alive_drones.append(d)
	u.drones = alive_drones
	var fx := _fx(u)
	var col := fx_color(u)
	for i in count:
		var ang := TAU * float(i) / float(count) + u.rotation.y
		var p := u.global_position + Vector3(cos(ang), 0.0, sin(ang)) * (u.radius + 2.0)
		var dr := u.game.spawn_unit(u.owner_id, uid, p, u.rotation.y, false, dur)
		if dr == null:
			continue
		dr.carrier = u
		dr.temporary_left = dur
		u.drones.append(dr)
		if fx != null:
			fx.teleport_flash(dr.global_position, col)
	Sfx.play("power_spawn", u.global_position)


## --- beam_channel
static func _cast_beam(u: Unit, ent: Entity) -> void:
	if ent == null or not is_instance_valid(ent):
		return
	var ab := u.ability
	u.channel = {
		"target": ent, "left": float(ab.get("duration", 4.0)), "dps": float(ab.get("dps", 60.0)),
		"acc": 0.0, "range": float(ab.get("range", 14.0)), "snd": 0.0,
	}
	u.look_at_pos(ent.global_position, 0.3)


static func _tick_channel(u: Unit, delta: float) -> void:
	var ch := u.channel
	var tv = ch.get("target", null)
	var ok := true
	if tv == null or not is_instance_valid(tv) or not tv.alive:
		ok = false
	elif u.is_stunned():
		ok = false
	else:
		var te: Entity = tv
		var d := C.dist2d(u.global_position, te.global_position) - te.radius - u.radius
		if d > float(ch["range"]) * 1.2:
			ok = false
	ch["left"] = float(ch["left"]) - delta
	if not ok or float(ch["left"]) <= 0.0:
		u.end_channel()
		return
	var t: Entity = tv
	u.look_at_pos(t.global_position, 0.25)
	ch["acc"] = float(ch["acc"]) + delta
	ch["snd"] = float(ch["snd"]) + delta
	if float(ch["acc"]) >= 0.1:
		var dt: float = ch["acc"]
		ch["acc"] = 0.0
		var dmg := float(ch["dps"]) * dt * u.get_damage_mult()
		var origin := u.get_muzzle(t.global_position)
		var fx := _fx(u)
		if fx != null:
			fx.beam(origin, t.get_aim_point(), fx_color(u), 0.14, 0.4)
		t.take_damage(dmg, u, -1, {"no_rps": true, "is_dot": true})
		if float(ch["snd"]) >= 0.6:
			ch["snd"] = 0.0
			Sfx.play("shot_laser", origin)


# ---------------------------------------------------------------------- tick

## Atualiza efeitos contínuos (cone, salva, aura) e a canalização.
static func tick(u: Unit, delta: float) -> void:
	if not u.channel.is_empty():
		_tick_channel(u, delta)
	var i := 0
	while i < u.fx_list.size():
		var eff: Dictionary = u.fx_list[i]
		var done := false
		match str(eff.get("t", "")):
			"cone":
				done = _tick_cone(u, eff, delta)
			"salvo":
				done = _tick_salvo(u, eff, delta)
			"aura":
				done = _tick_aura(u, eff, delta)
			_:
				done = true
		if not u.alive:
			return
		if done:
			u.fx_list.remove_at(i)
		else:
			i += 1
