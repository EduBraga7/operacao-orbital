extends Node
## Autoload "MatchConfig": configuração da próxima partida (preenchida pelos menus / testes).
## OWNER: arquiteto. Lido por Game.setup_match().

## Esquema de cada jogador em `players`:
## {
##   "id": int,                 # 0..N-1 (índice em players)
##   "name": String,
##   "faction": String,         # "cet" | "cx" | "vs"
##   "commander": String,       # id do comandante (GameDB.get_commanders(faction))
##   "team": int,               # jogadores com mesmo team são aliados
##   "color_idx": int,          # índice em C.PLAYER_COLORS
##   "is_ai": bool,
##   "ai_difficulty": String,   # "facil" | "normal" | "dificil" | "brutal" | "passivo"
##   "start_index": int,        # índice em map.start_sites
## }

var map_id: String = "cratera_kepler"
var mode_id: String = "annihilation" # "annihilation" | "domination" | "survival" | "tutorial"
var players: Array[Dictionary] = []
var local_player_id: int = 0
var fog_enabled: bool = true
var starting_resources: String = "normal" # "low" | "normal" | "high"
var game_speed: float = 1.0
var match_seed: int = 0
## Partida sem humano (IA vs IA). A câmera fica livre e a névoa não é desenhada.
var spectator: bool = false
## Execução automatizada (testes headless): sem música, sem pausas, encerra o processo no fim.
var is_test: bool = false
## Modo Resistência: número de ondas (0 = usar Balance.SURVIVAL_WAVES).
var survival_waves: int = 0
## Facção da horda no modo Resistência ("" = aleatória por onda).
var survival_horde_faction: String = ""


func _ready() -> void:
	reset_default()


func reset_default() -> void:
	map_id = "cratera_kepler"
	mode_id = "annihilation"
	players.clear()
	local_player_id = 0
	fog_enabled = true
	starting_resources = "normal"
	game_speed = 1.0
	match_seed = 0
	spectator = false
	is_test = false
	survival_waves = 0
	survival_horde_faction = ""
	add_player("Comandante", "cet", "", 0, 0, false, "normal")
	add_player("IA Coletivo", "cx", "", 1, 1, true, "normal")


## Adiciona um jogador. commander "" = primeiro comandante da facção.
func add_player(p_name: String, faction: String, commander: String, team: int, color_idx: int, is_ai: bool, ai_difficulty: String = "normal", start_index: int = -1) -> Dictionary:
	var cmd := commander
	if cmd == "":
		var cmds: Array = GameDB.get_commanders(faction)
		if not cmds.is_empty():
			cmd = str(cmds[0].get("id", ""))
	var p := {
		"id": players.size(),
		"name": p_name,
		"faction": faction,
		"commander": cmd,
		"team": team,
		"color_idx": color_idx,
		"is_ai": is_ai,
		"ai_difficulty": ai_difficulty,
		"start_index": start_index if start_index >= 0 else players.size(),
	}
	players.append(p)
	return p


func get_player_cfg(pid: int) -> Dictionary:
	if pid >= 0 and pid < players.size():
		return players[pid]
	return {}


func has_human() -> bool:
	for p in players:
		if not p.get("is_ai", true):
			return true
	return false
