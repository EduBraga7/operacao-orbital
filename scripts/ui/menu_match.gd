class_name MenuMatch
extends RefCounted
## Monta e valida a configuração de partida (MatchConfig) a partir dos menus. OWNER: agente ui-menus.
## Formato do "cfg" (Dictionary):
##   map_id, mode_id, fog (bool), resources ("low"|"normal"|"high"), spectator (bool),
##   waves (int, só Resistência), horde ("" = aleatória | id de facção),
##   players: [{name, faction ("cet"|"cx"|"vs"|"random"), commander ("" | "random" | id), team, color_idx, is_ai, ai_difficulty}]

const RESOURCE_LEVELS := [["Baixo", "low"], ["Normal", "normal"], ["Alto", "high"]]
const WAVE_OPTIONS := [8, 12, 16]
const SURVIVAL_MAX_PLAYERS := 3


## Lista de erros em pt-BR (vazia = configuração válida).
static func validate(cfg: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var map_id: String = str(cfg.get("map_id", ""))
	var map_def: Dictionary = GameDB.get_map(map_id)
	if map_def.is_empty():
		errs.append("Mapa inválido.")
		return errs
	var mode_id: String = str(cfg.get("mode_id", "annihilation"))
	if GameDB.get_mode(mode_id).is_empty():
		errs.append("Modo de jogo inválido.")
	var players: Array = cfg.get("players", [])
	var max_players: int = int(map_def.get("max_players", 2))
	var survival: bool = mode_id == "survival"
	if players.is_empty():
		errs.append("Adicione ao menos um jogador.")
		return errs
	if players.size() > max_players:
		errs.append("Este mapa comporta no máximo %d jogadores." % max_players)
	if survival and players.size() > SURVIVAL_MAX_PLAYERS:
		errs.append("A Resistência permite até %d jogadores." % SURVIVAL_MAX_PLAYERS)
	var teams := {}
	var humans := 0
	for p in players:
		var d: Dictionary = p
		var fid: String = str(d.get("faction", ""))
		if fid != "random" and GameDB.get_faction(fid).is_empty():
			errs.append("Facção inválida: %s." % fid)
		var cid: String = str(d.get("commander", ""))
		if fid != "random" and cid != "" and cid != "random" and GameDB.get_commander(fid, cid).is_empty():
			errs.append("Comandante inválido: %s." % cid)
		teams[int(d.get("team", 0))] = true
		if not bool(d.get("is_ai", true)):
			humans += 1
	if bool(cfg.get("spectator", false)):
		if humans > 0:
			errs.append("No modo espectador todos os jogadores devem ser IA.")
	elif humans == 0:
		errs.append("É preciso ao menos um jogador humano (ou ative \"Assistir IA vs IA\").")
	elif humans > 1:
		errs.append("Apenas um jogador humano é permitido.")
	if not survival and teams.size() < 2:
		errs.append("São necessárias pelo menos 2 equipes diferentes.")
	return errs


## Preenche o autoload MatchConfig. Não troca de cena. Retorna os erros (vazio = ok; nesse caso MatchConfig foi preenchido).
static func apply(cfg: Dictionary, seed_value: int = -1) -> Array[String]:
	var errs := validate(cfg)
	if not errs.is_empty():
		return errs
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = str(cfg.get("map_id", "cratera_kepler"))
	MatchConfig.mode_id = str(cfg.get("mode_id", "annihilation"))
	var spectator: bool = bool(cfg.get("spectator", false))
	var players: Array = cfg.get("players", [])
	var fids: Array[String] = GameDB.get_faction_ids()
	var local_id := 0
	for i in players.size():
		var d: Dictionary = players[i]
		var fid: String = str(d.get("faction", "cet"))
		var random_faction: bool = fid == "random"
		if random_faction:
			fid = fids[rng.randi() % fids.size()]
		var cid: String = str(d.get("commander", ""))
		if cid == "random" or (random_faction and cid != ""):
			var cmds: Array = GameDB.get_commanders(fid)
			cid = str((cmds[rng.randi() % cmds.size()] as Dictionary).get("id", "")) if not cmds.is_empty() else ""
		var is_ai: bool = bool(d.get("is_ai", true)) or spectator
		var diff: String = str(d.get("ai_difficulty", "normal"))
		if not is_ai:
			local_id = i
		MatchConfig.add_player(str(d.get("name", "Jogador %d" % (i + 1))), fid, cid, int(d.get("team", i)),
			int(d.get("color_idx", i)), is_ai, diff, i)
	MatchConfig.local_player_id = local_id
	MatchConfig.fog_enabled = bool(cfg.get("fog", true))
	MatchConfig.starting_resources = str(cfg.get("resources", "normal"))
	MatchConfig.spectator = spectator
	MatchConfig.is_test = false
	MatchConfig.match_seed = seed_value if seed_value >= 0 else int(rng.randi() & 0x7fffffff)
	if MatchConfig.mode_id == "survival":
		MatchConfig.survival_waves = int(cfg.get("waves", 12))
		MatchConfig.survival_horde_faction = str(cfg.get("horde", ""))
	return errs


## Configuração fixa do Tutorial.
static func tutorial_cfg() -> Dictionary:
	var cmds: Array = GameDB.get_commanders("cet")
	var cid: String = str((cmds[0] as Dictionary).get("id", "")) if not cmds.is_empty() else ""
	return {
		"map_id": "campo_treino", "mode_id": "tutorial", "fog": true, "resources": "normal", "spectator": false,
		"players": [
			{"name": "Comandante", "faction": "cet", "commander": cid, "team": 0, "color_idx": 0, "is_ai": false, "ai_difficulty": "normal"},
			{"name": "Posto Inimigo", "faction": "cx", "commander": "", "team": 1, "color_idx": 1, "is_ai": true, "ai_difficulty": "passivo"},
		],
	}


## Mapas selecionáveis na Escaramuça/Resistência (sem o campo de treino).
static func selectable_maps() -> Array[String]:
	var out: Array[String] = []
	for mid in GameDB.get_map_ids():
		if mid != "campo_treino":
			out.append(mid)
	return out


## Modos de Escaramuça (skirmish = true, exceto Resistência).
static func skirmish_modes() -> Array:
	var out: Array = []
	for m in GameDB.get_modes():
		var d: Dictionary = m
		if bool(d.get("skirmish", false)) and str(d.get("id", "")) != "survival":
			out.append(d)
	return out


## Número padrão de jogadores sugerido pelo mapa ("2v2" => 4).
static func default_player_count(map_def: Dictionary) -> int:
	var maxp: int = int(map_def.get("max_players", 2))
	var rec: String = str(map_def.get("recommended", "1v1")).to_lower()
	if maxp >= 4 and (rec.contains("2v2") or rec.contains("4")):
		return 4
	return mini(2, maxp)


## Equipe padrão do slot i para n jogadores (1v1, 2v2: 0,1,0,1).
static func default_team(i: int, n: int) -> int:
	if n <= 2:
		return i
	return i % 2


static func random_seed() -> int:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return int(rng.randi() & 0x7fffffff)
