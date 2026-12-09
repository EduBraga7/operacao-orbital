extends RefCounted
## Mapa "vale_thule" (4 jogadores, 320x320, gelo). OWNER: agente de conteúdo. Esquema: docs/ARCHITECTURE.md §6.11.
## Simetria D2 (espelhos em X e Z). Bases nos quatro cantos; um lago congelado no centro com anel de cristais e corredores
## nas diagonais. Ordem das bases: 0 = baixo-esq., 1 = cima-dir. (1v1 em diagonal), 2 = cima-esq., 3 = baixo-dir.


static func data() -> Dictionary:
	var q_obs: Array = []
	# Anel de cristais em volta do lago central (8 pontos; as entradas ficam nas diagonais e eixos).
	for deg in [22.5, 67.5]:
		var th: float = deg_to_rad(deg)
		q_obs.append({"type": "crystal", "pos": Vector2(-cos(th), sin(th)) * 27.0, "radius": 4.0})
	# Cristas de gelo que separam as rotas.
	q_obs.append({"type": "cliff", "pos": Vector2(-82, 22), "size": Vector2(30, 7), "rot": -0.5})
	q_obs.append({"type": "cliff", "pos": Vector2(-30, 78), "size": Vector2(26, 7), "rot": 0.9})
	q_obs.append({"type": "cliff", "pos": Vector2(-56, 52), "size": Vector2(7, 22), "rot": 0.0})
	q_obs.append({"type": "rock_large", "pos": Vector2(-20, 52), "radius": 5.5})
	q_obs.append({"type": "spire", "pos": Vector2(-90, 70), "radius": 3.5})
	q_obs.append({"type": "rock_large", "pos": Vector2(-30, 112), "radius": 6.0})
	q_obs.append({"type": "crystal", "pos": Vector2(-112, 26), "radius": 3.5})
	q_obs.append({"type": "wreck", "pos": Vector2(-80, 90), "radius": 3.5})
	q_obs.append({"type": "cliff", "pos": Vector2(-14, 128), "size": Vector2(7, 26), "rot": 0.0})
	q_obs.append({"type": "rock_large", "pos": Vector2(-130, 54), "radius": 5.0})
	q_obs.append({"type": "spire", "pos": Vector2(-44, 22), "radius": 3.0})
	q_obs.append({"type": "wreck", "pos": Vector2(-64, 12), "radius": 3.5})
	return {
		"id": "vale_thule",
		"name": "Vale de Thule",
		"desc": "Quatro bases nos cantos de um vale de gelo. Um lago congelado no centro, cercado de cristais, liga as quatro rotas diagonais; as bordas guardam expansões e pontos disputados por dois vizinhos.",
		"biome": "ice",
		"size": Vector2(320, 320),
		"max_players": 4,
		"recommended": "2v2",
		"start_sites": [{"pos": Vector2(-108, 108)}, {"pos": Vector2(108, -108)}, {"pos": Vector2(-108, -108)}, {"pos": Vector2(108, 108)}],
		"expansion_sites": _pos_items(_d2([Vector2(-58, 134), Vector2(-136, 0)])),
		"resource_nodes": _d2_typed([
			{"pos": Vector2(-66, 82), "type": "supply"},
			{"pos": Vector2(-112, 62), "type": "energy"},
			{"pos": Vector2(-46, 46), "type": "supply"},
			{"pos": Vector2(0, 58), "type": "energy"},
			{"pos": Vector2(58, 0), "type": "energy"},
		]),
		"control_points": [
			{"pos": Vector2(0, 0), "name": "Alfa"},
			{"pos": Vector2(0, -100), "name": "Beta"},
			{"pos": Vector2(0, 100), "name": "Gama"},
			{"pos": Vector2(-90, 0), "name": "Delta"},
			{"pos": Vector2(90, 0), "name": "Épsilon"},
		],
		"crate_spawns": _d2([Vector2(-30, 98), Vector2(-26, 30)]),
		"wave_spawns": _d2([Vector2(-60, 156), Vector2(-156, 60), Vector2(0, 156), Vector2(-156, 0)]),
		"obstacles": _d2_obs(q_obs),
		"decor_density": 1.1,
		"seed": 9001,
		"symmetry": "d2",
	}


# ----------------------------------------------------------------- utilitários

static func _has(out: Array, v: Vector2) -> bool:
	for it in out:
		var p: Vector2 = it["pos"] if it is Dictionary else it
		if p.distance_to(v) < 0.5:
			return true
	return false


## Cópias D2 (espelho em X, em Z e ambos) sem duplicar itens sobre os eixos.
static func _d2(list: Array) -> Array:
	var out: Array = []
	for v in list:
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var p := Vector2((v as Vector2).x * s.x, (v as Vector2).y * s.y)
			if not _has(out, p):
				out.append(p)
	return out


static func _pos_items(list: Array) -> Array:
	var out: Array = []
	for v in list:
		out.append({"pos": v})
	return out


static func _d2_typed(list: Array) -> Array:
	var out: Array = []
	for it in list:
		var base: Vector2 = it["pos"]
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var p := Vector2(base.x * s.x, base.y * s.y)
			var dup := false
			for o in out:
				if o["type"] == it["type"] and (o["pos"] as Vector2).distance_to(p) < 0.5:
					dup = true
			if not dup:
				var c: Dictionary = (it as Dictionary).duplicate()
				c["pos"] = p
				out.append(c)
	return out


## Espelhos invertem o sinal de `rot` (penhascos); espelho duplo mantém.
static func _d2_obs(list: Array) -> Array:
	var out: Array = []
	for it in list:
		var base: Vector2 = it["pos"]
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var p := Vector2(base.x * s.x, base.y * s.y)
			var dup := false
			for o in out:
				if o["type"] == it["type"] and (o["pos"] as Vector2).distance_to(p) < 0.5:
					dup = true
			if dup:
				continue
			var c: Dictionary = (it as Dictionary).duplicate()
			c["pos"] = p
			if c.has("rot"):
				c["rot"] = float(it["rot"]) * s.x * s.y
			out.append(c)
	return out
