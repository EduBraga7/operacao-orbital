extends RefCounted
## Mapa "selva_kaeli" (4 jogadores, 320x320, selva alienígena). OWNER: agente de conteúdo. Esquema: docs/ARCHITECTURE.md §6.11.
## Simetria C4 (rotação de 90 graus). Bases no meio de cada borda; trilhas livres nos eixos e nas diagonais cortam uma
## mata densa de cristais e rochas (gerada de forma determinística num quadrante e rotacionada).
## Ordem das bases: 0 = oeste, 1 = leste (1v1 opostos), 2 = norte, 3 = sul.


static func data() -> Dictionary:
	var sites: Array = []
	var starts: Array = [Vector2(-112, 0), Vector2(112, 0), Vector2(0, -112), Vector2(0, 112)]
	var exps: Array = _rot4([Vector2(-60, 0)])
	var nodes: Array = []
	nodes.append_array(_rot4_typed([
		{"pos": Vector2(-112, 40), "type": "supply"},
		{"pos": Vector2(-112, -40), "type": "energy"},
		{"pos": Vector2(-40, -40), "type": "supply"},
		{"pos": Vector2(-124, -124), "type": "energy"},
	]))
	var ctrl: Array = [{"pos": Vector2(0, 0), "name": "Alfa"}]
	var cn: Array = ["Beta", "Gama", "Delta", "Épsilon"]
	var ci := 0
	for v in _rot4([Vector2(-84, -84)]):
		ctrl.append({"pos": v, "name": cn[ci]})
		ci += 1
	var crates: Array = _rot4([Vector2(-76, -22), Vector2(-36, -100)])
	var waves: Array = _rot4([Vector2(-152, -80)])
	# [posição, folga mínima até a borda do obstáculo]
	for v in starts:
		sites.append([v, 30.0])
	for v in exps:
		sites.append([v, 24.0])
	for n in nodes:
		sites.append([n["pos"], 8.0])
	for c in ctrl:
		sites.append([c["pos"], 8.0])
	for v in crates:
		sites.append([v, 4.0])
	return {
		"id": "selva_kaeli",
		"name": "Selva de Kaeli",
		"desc": "Uma selva alienígena de cristais violeta e raízes gigantes. As bases ficam no meio das bordas; trilhas abertas levam ao centro, mas a mata densa entre elas favorece emboscadas e flancos.",
		"biome": "jungle",
		"size": Vector2(320, 320),
		"max_players": 4,
		"recommended": "todos contra todos",
		"start_sites": _pos_items(starts),
		"expansion_sites": _pos_items(exps),
		"resource_nodes": nodes,
		"control_points": ctrl,
		"crate_spawns": crates,
		"wave_spawns": waves,
		"obstacles": _forest(sites),
		"decor_density": 1.6,
		"seed": 31337,
		"symmetry": "c4",
	}


# ----------------------------------------------------------------- utilitários

## Rotação de 90 graus: (x, z) -> (-z, x).
static func _r90(v: Vector2) -> Vector2:
	return Vector2(-v.y, v.x)


static func _rot4(list: Array) -> Array:
	var out: Array = []
	for v in list:
		var p: Vector2 = v
		for k in 4:
			out.append(p)
			p = _r90(p)
	return out


static func _rot4_typed(list: Array) -> Array:
	var out: Array = []
	for it in list:
		var p: Vector2 = it["pos"]
		for k in 4:
			var c: Dictionary = (it as Dictionary).duplicate()
			c["pos"] = p
			out.append(c)
			p = _r90(p)
	return out


static func _pos_items(list: Array) -> Array:
	var out: Array = []
	for v in list:
		out.append({"pos": v})
	return out


## Distância do ponto à reta que passa pela origem com direção `dir` (normalizada).
static func _line_dist(p: Vector2, dir: Vector2) -> float:
	return absf(p.x * dir.y - p.y * dir.x)


## Mata: candidatos aleatórios no quadrante (x<0, z<0), rotacionados 4x. Mantém trilhas livres nos eixos e diagonais
## e folgas em volta de bases, expansões, nós, pontos e caixas.
static func _forest(sites: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	var types: Array = ["crystal", "crystal", "rock_large", "crystal", "wreck", "spire", "rock_large", "crystal"]
	var radii: Dictionary = {"crystal": 3.5, "rock_large": 5.0, "wreck": 3.2, "spire": 3.0}
	var chosen: Array = []
	var tries := 0
	while chosen.size() < 64 and tries < 12000:
		tries += 1
		var p := Vector2(-rng.randf_range(8.0, 142.0), -rng.randf_range(8.0, 142.0))
		var t: String = types[rng.randi() % types.size()]
		var r: float = float(radii[t]) * rng.randf_range(0.85, 1.3)
		var ok := true
		# trilhas livres: eixos e diagonais (meia largura 8 m além do raio)
		for dir in [Vector2(1, 0), Vector2(0, 1), Vector2(0.7071, 0.7071), Vector2(0.7071, -0.7071)]:
			if _line_dist(p, dir) < r + 6.5:
				ok = false
				break
		if not ok:
			continue
		for k in 4:
			var q: Vector2 = p
			for _i in k:
				q = _r90(q)
			for s in sites:
				if q.distance_to(s[0]) < r + float(s[1]):
					ok = false
					break
			if not ok:
				break
			for o in chosen:
				var oq: Vector2 = o["pos"]
				for k2 in 4:
					var oo: Vector2 = oq
					for _j in k2:
						oo = _r90(oo)
					if q.distance_to(oo) < r + float(o["radius"]) + 4.5:
						ok = false
						break
				if not ok:
					break
			if not ok:
				break
			if absf(q.x) > 142.0 or absf(q.y) > 142.0:
				ok = false
				break
		if ok:
			chosen.append({"type": t, "pos": p, "radius": snappedf(r, 0.1)})
	var out: Array = []
	for o in chosen:
		var q2: Vector2 = o["pos"]
		for k in 4:
			var c: Dictionary = (o as Dictionary).duplicate()
			c["pos"] = q2
			out.append(c)
			q2 = _r90(q2)
	return out
