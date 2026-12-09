extends RefCounted
## Modos de jogo. OWNER: arquiteto (textos podem ser refinados pelo agente de conteúdo).


static func data() -> Array:
	return [
		{
			"id": "annihilation",
			"name": "Aniquilação",
			"desc": "Destrua todas as bases inimigas. A última equipe de pé vence.",
			"min_players": 2,
			"skirmish": true,
		},
		{
			"id": "domination",
			"name": "Dominação",
			"desc": "Controle os pontos estratégicos para somar pontos. A primeira equipe a atingir a meta vence — ou aniquile o inimigo.",
			"min_players": 2,
			"skirmish": true,
		},
		{
			"id": "survival",
			"name": "Resistência",
			"desc": "Defenda sua base contra ondas cada vez mais fortes de invasores. Jogue sozinho ou com aliados da IA.",
			"min_players": 1,
			"skirmish": true,
			"coop": true,
		},
		{
			"id": "tutorial",
			"name": "Tutorial",
			"desc": "Operação guiada: aprenda câmera, seleção, construção, produção, captura e Poderes de Líder.",
			"min_players": 2,
			"skirmish": false,
			"fixed_map": "campo_treino",
		},
	]
