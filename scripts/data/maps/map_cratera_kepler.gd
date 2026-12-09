extends RefCounted
## Mapa "cratera_kepler" (2 jogadores, 240x240, deserto). OWNER: agente de conteúdo. Esquema: docs/ARCHITECTURE.md §6.11.
## Simetria por rotação de 180 graus em torno da origem (cópias geradas por _sym2). Um anel de penhascos cerca a cratera central.


static func data() -> Dictionary:
	var half_obs: Array = []
	# Anel da cratera (r=26): quatro arcos separados por quatro entradas (rumo às bases e aos flancos).
	half_obs.append_array(_ring(Vector2.ZERO, 27.0, [85.6, 111.6, 175.6, 201.6], 14.0))
	# Blocos que formam corredores entre a base e a cratera.
	half_obs.append({"type": "cliff", "pos": Vector2(-42, 56), "size": Vector2(22, 6), "rot": 0.6})
	half_obs.append({"type": "rock_large", "pos": Vector2(-16, 62), "radius": 6.0})
	half_obs.append({"type": "rock_large", "pos": Vector2(-62, 2), "radius": 6.0})
	half_obs.append({"type": "cliff", "pos": Vector2(-50, -30), "size": Vector2(24, 6), "rot": 0.4})
	half_obs.append({"type": "spire", "pos": Vector2(-36, -64), "radius": 3.5})
	half_obs.append({"type": "rock_large", "pos": Vector2(6, -50), "radius": 6.5})
	half_obs.append({"type": "rock_large", "pos": Vector2(58, -86), "radius": 5.0})
	half_obs.append({"type": "wreck", "pos": Vector2(-14, 34), "radius": 3.5})
	half_obs.append({"type": "crystal", "pos": Vector2(12, -12), "radius": 2.5})
	half_obs.append({"type": "rock_large", "pos": Vector2(-108, -48), "radius": 6.0})
	half_obs.append({"type": "crystal", "pos": Vector2(4, 104), "radius": 3.0})
	return {
		"id": "cratera_kepler",
		"name": "Cratera Kepler",
		"desc": "Um antigo impacto cercado por penhascos avermelhados. As bases ficam em cantos opostos e a cratera central, com quatro entradas, decide quem controla o mapa.",
		"biome": "desert",
		"size": Vector2(240, 240),
		"max_players": 2,
		"recommended": "1v1",
		"start_sites": [{"pos": Vector2(-84, 62)}, {"pos": Vector2(84, -62)}],
		"expansion_sites": _sym2_pos([Vector2(-92, -14), Vector2(-26, 92)]),
		"resource_nodes": _sym2_typed([
			{"pos": Vector2(-58, 34), "type": "supply"},
			{"pos": Vector2(-106, 28), "type": "energy"},
			{"pos": Vector2(38, 50), "type": "supply"},
			{"pos": Vector2(-70, -58), "type": "energy"},
		]),
		"control_points": [
			{"pos": Vector2(0, 0), "name": "Alfa"},
			{"pos": Vector2(-48, -88), "name": "Beta"},
			{"pos": Vector2(48, 88), "name": "Gama"},
		],
		"crate_spawns": _sym2_vec([Vector2(-66, -8), Vector2(-26, 46), Vector2(0, -64), Vector2(-92, -62), Vector2(30, 76)]),
		"wave_spawns": _sym2_vec([Vector2(84, 112), Vector2(114, 40), Vector2(40, -112)]),
		"obstacles": _sym2_obs(half_obs),
		"decor_density": 1.0,
		"seed": 1337,
	}


# ----------------------------------------------------------------- utilitários

static func _ring(center: Vector2, r: float, angles_deg: Array, length: float) -> Array:
	var out: Array = []
	for a in angles_deg:
		var th: float = deg_to_rad(float(a))
		out.append({"type": "cliff", "pos": center + Vector2(cos(th), sin(th)) * r, "size": Vector2(length, 5.0), "rot": -(th + PI * 0.5)})
	return out


static func _sym2_vec(list: Array) -> Array:
	var out: Array = []
	for v in list:
		out.append(v)
		out.append(-(v as Vector2))
	return out


static func _sym2_pos(list: Array) -> Array:
	var out: Array = []
	for v in list:
		out.append({"pos": v})
		out.append({"pos": -(v as Vector2)})
	return out


static func _sym2_typed(list: Array) -> Array:
	var out: Array = []
	for it in list:
		out.append(it)
		var c: Dictionary = (it as Dictionary).duplicate()
		c["pos"] = -(it["pos"] as Vector2)
		out.append(c)
	return out


## Rotação de 180 graus mantém `rot` dos penhascos.
static func _sym2_obs(list: Array) -> Array:
	var out: Array = []
	for it in list:
		out.append(it)
		var c: Dictionary = (it as Dictionary).duplicate()
		c["pos"] = -(it["pos"] as Vector2)
		out.append(c)
	return out
