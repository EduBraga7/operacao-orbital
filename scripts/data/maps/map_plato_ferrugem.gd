extends RefCounted
## Mapa "plato_ferrugem" (2 jogadores, 240x240, vulcânico). OWNER: agente de conteúdo. Esquema: docs/ARCHITECTURE.md §6.11.
## Simetria por rotação de 180 graus. Uma muralha central de penhascos divide o platô em dois lados, com passagens
## centrais (entre pilares) e nos flancos (junto às bordas).


static func data() -> Dictionary:
	var half_obs: Array = []
	# Muralha central (x=0) em dois trechos por lado; pilares no centro.
	half_obs.append({"type": "cliff", "pos": Vector2(0, -60), "size": Vector2(7, 34), "rot": 0.0})
	half_obs.append({"type": "rock_large", "pos": Vector2(0, -26), "radius": 6.0})
	half_obs.append({"type": "spire", "pos": Vector2(0, -97), "radius": 4.0})
	# Cobertura e corredores de cada lado.
	half_obs.append({"type": "cliff", "pos": Vector2(-30, -22), "size": Vector2(20, 6), "rot": 0.8})
	half_obs.append({"type": "rock_large", "pos": Vector2(-22, 34), "radius": 6.0})
	half_obs.append({"type": "cliff", "pos": Vector2(-34, 70), "size": Vector2(26, 6), "rot": -0.3})
	half_obs.append({"type": "rock_large", "pos": Vector2(-20, -66), "radius": 5.5})
	half_obs.append({"type": "wreck", "pos": Vector2(-50, 8), "radius": 3.5})
	half_obs.append({"type": "spire", "pos": Vector2(-104, 30), "radius": 4.0})
	half_obs.append({"type": "cliff", "pos": Vector2(-84, -98), "size": Vector2(24, 6), "rot": 0.2})
	half_obs.append({"type": "rock_large", "pos": Vector2(-64, 96), "radius": 6.0})
	half_obs.append({"type": "crystal", "pos": Vector2(-14, 66), "radius": 3.0})
	half_obs.append({"type": "spire", "pos": Vector2(-110, -62), "radius": 3.5})
	return {
		"id": "plato_ferrugem",
		"name": "Platô Ferrugem",
		"desc": "Um platô vulcânico cortado por uma muralha de penhascos. Há uma passagem larga no centro e duas rotas de flanco junto às bordas: quem controla as passagens controla a batalha.",
		"biome": "volcanic",
		"size": Vector2(240, 240),
		"max_players": 2,
		"recommended": "1v1",
		"start_sites": [{"pos": Vector2(-90, -20)}, {"pos": Vector2(90, 20)}],
		"expansion_sites": _sym2_pos([Vector2(-86, 52), Vector2(-40, -88)]),
		"resource_nodes": _sym2_typed([
			{"pos": Vector2(-60, -58), "type": "supply"},
			{"pos": Vector2(-62, 14), "type": "energy"},
			{"pos": Vector2(-22, 6), "type": "supply"},
			{"pos": Vector2(-24, -52), "type": "energy"},
		]),
		"control_points": [
			{"pos": Vector2(0, 0), "name": "Alfa"},
			{"pos": Vector2(-52, 92), "name": "Beta"},
			{"pos": Vector2(52, -92), "name": "Gama"},
		],
		"crate_spawns": _sym2_vec([Vector2(-44, 34), Vector2(-12, -40), Vector2(-96, -62), Vector2(-14, 98), Vector2(-60, 54)]),
		"wave_spawns": _sym2_vec([Vector2(0, -112), Vector2(114, -70), Vector2(60, 112)]),
		"obstacles": _sym2_obs(half_obs),
		"decor_density": 0.8,
		"seed": 4242,
		"symmetry": "point",
	}


# ----------------------------------------------------------------- utilitários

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
	return _sym2_typed(list)
