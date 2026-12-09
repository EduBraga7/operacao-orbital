extends Node
## Partida IA x IA com relatório do estado de depuração das IAs (agente ai).
## Uso: godot --headless --path . --fixed-fps 30 res://tests/ai_match.tscn -- --players=cet,cx --diff=normal,dificil
##      --map=cratera_kepler --mode=annihilation --max-time=900 --report=60 --seed=3 --teams=0,1
## Imprime "AIM t=... P#: <debug>" a cada --report s, e "AIM_RESULT {json}" ao final.

const GAME_SCENE := "res://scenes/core/Game.tscn"

var game: Game = null
var max_time := 900.0
var report_every := 60.0
var _next := 60.0
var _done := false
var _winner := -2


func _ready() -> void:
	var args := _parse_args()
	var factions: PackedStringArray = str(args.get("players", "cet,cx")).split(",")
	var diffs: PackedStringArray = str(args.get("diff", "normal")).split(",")
	var teams_arg := str(args.get("teams", ""))
	var teams: PackedStringArray = teams_arg.split(",") if teams_arg != "" else PackedStringArray()
	max_time = float(args.get("max-time", "900"))
	report_every = float(args.get("report", "60"))
	_next = report_every
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = str(args.get("map", "cratera_kepler"))
	MatchConfig.mode_id = str(args.get("mode", "annihilation"))
	MatchConfig.fog_enabled = str(args.get("fog", "1")) == "1"
	MatchConfig.match_seed = int(args.get("seed", "1"))
	MatchConfig.starting_resources = str(args.get("res", "normal"))
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	for i in factions.size():
		var fid := factions[i].strip_edges()
		var team := int(teams[i]) if i < teams.size() else (i % 2)
		var diff := diffs[mini(i, diffs.size() - 1)].strip_edges()
		MatchConfig.add_player("IA%d" % i, fid, str(args.get("cmd%d" % i, "")), team, i, true, diff, i)
	MatchConfig.local_player_id = 0
	EventBus.match_ended.connect(_on_end)
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	add_child(game)


func _physics_process(_d: float) -> void:
	if game == null or _done:
		return
	var t := game.elapsed
	if t >= _next:
		_next += report_every
		for ai in game.ai_directors:
			print("AIM t=%s %s" % [C.fmt_time(t), ai.get_debug_state()])
			print("AIM comp P%d: %s" % [ai.player.id, _comp(ai.player)])
			print("AIM pow P%d: %s" % [ai.player.id, _pows(ai.player)])
			print("AIM perf P%d: pensar medio=%.2f ms pico=%.2f ms (n=%d), micro total=%.1f ms" % [ai.player.id,
				float(ai.prof_think_us) / maxf(1.0, float(ai.prof_thinks)) / 1000.0, float(ai.prof_think_peak_us) / 1000.0, ai.prof_thinks,
				float(ai.prof_micro_us) / 1000.0])
	if t >= max_time:
		_finish("timeout")


func _pows(p: PlayerState) -> String:
	var parts: Array = []
	for id in game.powers.get_player_powers(p.id):
		var st: Dictionary = game.powers.get_power_state(p.id, id)
		parts.append("%s[u=%s cu=%s use=%s %s]" % [id, st["unlocked"], st["can_unlock"], st["can_use"], st["use_reason"] if not st["can_use"] else ""])
	return " ".join(PackedStringArray(parts))


func _comp(p: PlayerState) -> String:
	var uc := {}
	for u in game.get_units(p.id):
		uc[u.def_id] = int(uc.get(u.def_id, 0)) + 1
	var bc := {}
	for s in game.get_structures(p.id):
		var key := s.def_id
		if s is Building:
			key = "%s%s%s" % [(s as Building).building_id, "2" if (s as Building).tier >= 2 else "", "" if (s as Building).is_ready() else "*"]
		elif s is BaseHub:
			key = "hub%d%s" % [(s as BaseHub).level, "M" if (s as BaseHub).is_main else "x"]
		bc[key] = int(bc.get(key, 0)) + 1
	var ups: Array = p.upgrades.keys()
	return "un=%s | pr=%s | pesq=%s" % [JSON.stringify(uc), JSON.stringify(bc), ",".join(PackedStringArray(ups))]


func _on_end(winning_team: int, _s: Dictionary) -> void:
	_winner = winning_team
	_finish("win")


func _finish(res: String) -> void:
	if _done:
		return
	_done = true
	var arr: Array = []
	for p in game.players:
		arr.append({"id": p.id, "f": p.faction_id, "alive": p.alive, "kills": p.stats["kills"], "lost": p.stats["units_lost"],
			"built": p.stats["units_built"], "bld": p.stats["buildings_built"], "caps": p.stats["points_captured"],
			"pw": p.stats["powers_used"], "sup": int(p.stats["supplies_gathered"])})
	print("AIM_RESULT " + JSON.stringify({"result": res, "winner": _winner, "time": snappedf(game.elapsed, 0.1), "players": arr}))
	get_tree().quit(0 if res == "win" else 2)


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out
