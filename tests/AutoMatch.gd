extends Node
## Partida automática IA vs IA (headless) para testes de integração e balanceamento.
## Uso:
##   godot --headless --path . --fixed-fps 30 res://tests/AutoMatch.tscn -- --players=cet,cx --diff=normal \
##         --map=cratera_kepler --mode=annihilation --max-time=1800 --seed=7 --fog=1
## --players: lista de facções (uma por jogador; equipes alternadas 0,1,0,1... ou --teams=0,1,1,0)
## --diff: dificuldade de todas as IAs (ou lista: --diff=normal,dificil)
## Imprime "STATUS ..." periodicamente e "RESULT {json}" no fim. Código de saída: 0 vitória, 2 tempo esgotado.

const GAME_SCENE := "res://scenes/core/Game.tscn"

var game: Game = null
var max_time := 1800.0
var report_every := 120.0
var _next_report := 120.0
var _done := false
## Métricas de desempenho (ms de física por frame; pico de entidades).
var _phys_sum := 0.0
var _phys_n := 0
var _phys_peak := 0.0
var _ents_peak := 0


func _ready() -> void:
	var args := _parse_args()
	var factions: PackedStringArray = str(args.get("players", "cet,cx")).split(",")
	var diffs: PackedStringArray = str(args.get("diff", "normal")).split(",")
	var teams_arg := str(args.get("teams", ""))
	var teams: PackedStringArray = teams_arg.split(",") if teams_arg != "" else PackedStringArray()
	max_time = float(args.get("max-time", "1800"))
	report_every = float(args.get("report", "120"))
	_next_report = report_every

	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = str(args.get("map", "cratera_kepler"))
	MatchConfig.mode_id = str(args.get("mode", "annihilation"))
	MatchConfig.fog_enabled = str(args.get("fog", "1")) == "1"
	MatchConfig.match_seed = int(args.get("seed", "1"))
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	for i in factions.size():
		var fid := factions[i].strip_edges()
		var team := int(teams[i]) if i < teams.size() else (i % 2)
		var diff := diffs[mini(i, diffs.size() - 1)].strip_edges()
		MatchConfig.add_player("IA %d (%s)" % [i, fid.to_upper()], fid, str(args.get("cmd%d" % i, "")), team, i, true, diff, i)
	MatchConfig.local_player_id = 0
	EventBus.match_ended.connect(_on_match_ended)
	print("AutoMatch: mapa=%s modo=%s jogadores=%s" % [MatchConfig.map_id, MatchConfig.mode_id, ",".join(factions)])
	var scene: PackedScene = load(GAME_SCENE)
	if scene == null:
		printerr("AutoMatch: não foi possível carregar ", GAME_SCENE)
		get_tree().quit(3)
		return
	game = scene.instantiate()
	game.perf_enabled = true
	add_child(game)


func _physics_process(_delta: float) -> void:
	if game == null or _done:
		return
	var t := game.elapsed
	var pm := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_phys_sum += pm
	_phys_n += 1
	if t > 5.0:
		_phys_peak = maxf(_phys_peak, pm)
	_ents_peak = maxi(_ents_peak, game.entities.size())
	if t >= _next_report:
		_next_report += report_every
		print("STATUS t=%s %s" % [C.fmt_time(t), _status_line()])
	if t >= max_time:
		_done = true
		print("RESULT " + JSON.stringify({"result": "timeout", "time": t, "players": _player_summaries()}))
		get_tree().quit(2)


func _on_match_ended(winning_team: int, _stats: Dictionary) -> void:
	if _done:
		return
	_done = true
	print("RESULT " + JSON.stringify({"result": "win", "winning_team": winning_team, "time": game.elapsed, "players": _player_summaries()}))
	get_tree().quit(0)


func _status_line() -> String:
	var parts := PackedStringArray()
	for p in game.players:
		parts.append("[P%d %s %s u=%d s=%d sup=%d ene=%d pop=%d/%d lp=%d]" % [
			p.id, p.faction_id, "vivo" if p.alive else "morto", game.get_units(p.id).size(), game.get_structures(p.id).size(),
			int(p.supplies), int(p.energy), p.pop, p.pop_cap, p.leader_points])
	var avg := _phys_sum / maxf(1.0, float(_phys_n))
	_phys_sum = 0.0
	_phys_n = 0
	parts.append("perf: ents=%d fisica_ms_media=%.2f pico=%.2f" % [game.entities.size(), avg, _phys_peak])
	return " ".join(parts)


func _player_summaries() -> Array:
	var out: Array = []
	for p in game.players:
		out.append({"id": p.id, "faction": p.faction_id, "team": p.team, "alive": p.alive, "stats": p.stats,
			"units": game.get_units(p.id).size(), "structures": game.get_structures(p.id).size()})
	out.append({"perf": {"physics_ms_peak": snappedf(_phys_peak, 0.01), "entities_peak": _ents_peak, "sections_ms_peak": game.perf_peaks}})
	return out


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out
