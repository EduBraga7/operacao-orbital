extends RefCounted
## Mapa "campo_treino" (tutorial, 200x200, lunar). OWNER: agente de conteúdo. Esquema: docs/ARCHITECTURE.md §6.11.
## Espaçoso e simples: o jogador começa a oeste, o posto avançado inimigo (passivo) fica a leste.
## No caminho há pontos de recurso para o passo "capturar" e uma expansão opcional.


static func data() -> Dictionary:
	return {
		"id": "campo_treino",
		"name": "Campo de Treinamento",
		"desc": "Plataforma lunar de instrução da Academia Orbital: terreno aberto, recursos à mão e um posto avançado inimigo parado do outro lado. Ideal para aprender os controles.",
		"biome": "lunar",
		"size": Vector2(200, 200),
		"max_players": 2,
		"recommended": "Tutorial",
		"start_sites": [{"pos": Vector2(-68, 0)}, {"pos": Vector2(68, 0)}],
		"expansion_sites": [{"pos": Vector2(-30, -62)}, {"pos": Vector2(30, 62)}],
		"resource_nodes": [
			{"pos": Vector2(-38, 32), "type": "supply"},
			{"pos": Vector2(-38, -32), "type": "energy"},
			{"pos": Vector2(0, 38), "type": "supply"},
			{"pos": Vector2(38, -32), "type": "supply"},
			{"pos": Vector2(38, 32), "type": "energy"},
			{"pos": Vector2(0, -38), "type": "energy"},
		],
		"control_points": [
			{"pos": Vector2(0, 0), "name": "Alfa"},
			{"pos": Vector2(-30, 0), "name": "Beta"},
			{"pos": Vector2(30, 0), "name": "Gama"},
		],
		"crate_spawns": [Vector2(-52, 40), Vector2(-52, -40), Vector2(-14, -18), Vector2(14, 18), Vector2(52, -40), Vector2(52, 40)],
		"wave_spawns": [Vector2(0, 92), Vector2(0, -92), Vector2(92, 60), Vector2(-92, -60)],
		"obstacles": [
			{"type": "rock_large", "pos": Vector2(0, 58), "radius": 6.0},
			{"type": "rock_large", "pos": Vector2(0, -58), "radius": 6.0},
			{"type": "cliff", "pos": Vector2(-18, 20), "size": Vector2(16, 5), "rot": 0.3},
			{"type": "cliff", "pos": Vector2(18, -20), "size": Vector2(16, 5), "rot": 0.3},
			{"type": "crystal", "pos": Vector2(-60, 60), "radius": 3.0},
			{"type": "crystal", "pos": Vector2(60, -60), "radius": 3.0},
			{"type": "wreck", "pos": Vector2(12, 24), "radius": 3.5},
			{"type": "wreck", "pos": Vector2(-12, -24), "radius": 3.5},
			{"type": "spire", "pos": Vector2(-84, 78), "radius": 3.5},
			{"type": "spire", "pos": Vector2(84, -78), "radius": 3.5},
		],
		"decor_density": 0.8,
		"seed": 4242,
	}
