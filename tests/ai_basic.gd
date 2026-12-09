extends Node
## Teste automatizado da IA (agente ai): parâmetros por dificuldade + partida curta passivo x normal.
## Uso: godot --headless --path . --fixed-fps 30 res://tests/ai_basic.tscn
## Saída: linhas "AIB ..." e "AIB_RESULT PASS|FAIL". Código de saída 0 se passou.

const GAME_SCENE := "res://scenes/core/Game.tscn"
const Cfg = preload("res://scripts/ai/ai_config.gd")
const RUN_TIME := 200.0

var game: Game = null
var fails: Array[String] = []
var _done := false


func _check(cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)
		print("AIB FALHA: " + msg)


func _ready() -> void:
	_test_config()
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.match_seed = 5
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	MatchConfig.add_player("Passivo", "cet", "", 0, 0, true, "passivo", 0)
	MatchConfig.add_player("Normal", "cx", "", 1, 1, true, "normal", 1)
	MatchConfig.local_player_id = 0
	game = (load(GAME_SCENE) as PackedScene).instantiate()
	add_child(game)


func _test_config() -> void:
	var f := Cfg.new()
	f.configure("facil")
	var n := Cfg.new()
	n.configure("normal")
	var d := Cfg.new()
	d.configure("dificil")
	var b := Cfg.new()
	b.configure("brutal")
	var p := Cfg.new()
	p.configure("passivo")
	_check(is_equal_approx(f.think, 2.5), "facil pensa a cada 2.5 s")
	_check(f.think > n.think and n.think > d.think and d.think > b.think, "intervalo de pensamento diminui com a dificuldade")
	_check(f.income_mult < 1.0 and is_equal_approx(n.income_mult, 1.0) and b.income_mult > 1.2, "bônus de renda (facil<1, brutal>1.2)")
	_check(f.counter_w == 0.0 and n.counter_w > 0.0 and b.counter_w >= d.counter_w, "counters crescem com a dificuldade")
	_check(not f.expand and n.expand, "facil nao expande, normal expande")
	_check(b.focus_fire and not n.focus_fire and d.retreat and not n.retreat, "foco de fogo (brutal) e recuo (dificil+)")
	_check(p.passive, "passivo marcado como passivo")
	_check(f.wave_first > n.wave_first and n.wave_first > d.wave_first and d.wave_first > b.wave_first, "ondas mais cedo em dificuldades altas")


func _physics_process(_delta: float) -> void:
	if game == null or _done or not game.is_setup_done:
		return
	if game.elapsed < RUN_TIME and not game.is_over:
		return
	_done = true
	_evaluate()


func _evaluate() -> void:
	_check(game.ai_directors.size() == 2, "duas IAs criadas")
	var pas: AIDirector = null
	var nor: AIDirector = null
	for ai in game.ai_directors:
		if ai.difficulty == "passivo":
			pas = ai
		elif ai.difficulty == "normal":
			nor = ai
	_check(pas != null and nor != null, "IAs passivo e normal encontradas")
	if pas != null and nor != null:
		var s0: String = pas.get_debug_state()
		var s1: String = nor.get_debug_state()
		print("AIB " + s0)
		print("AIB " + s1)
		_check(s0.contains("IA ") and s0.contains("fase:") and s0.contains("Passiva"), "debug do passivo em pt-BR")
		_check(s1.contains("renda:") and s1.contains("recursos:"), "debug da IA normal completo")
		_check(is_equal_approx(nor.player.income_mult, 1.0) and is_equal_approx(pas.player.income_mult, 0.6), "income_mult configurado no setup")
		_check(int(nor.player.stats["units_built"]) >= 6, "IA normal produziu unidades (%d)" % int(nor.player.stats["units_built"]))
		_check(int(nor.player.stats["buildings_built"]) >= 3, "IA normal construiu prédios (%d)" % int(nor.player.stats["buildings_built"]))
		_check(int(pas.player.stats["kills"]) == 0, "IA passiva nunca mata (%d)" % int(pas.player.stats["kills"]))
		var pu := 0
		for u in game.get_units(pas.player.id):
			pu += 1
		_check(pu <= pas.cfg.passive_units + 1, "IA passiva mantém poucas unidades (%d)" % pu)
		var tur := 0
		for s in game.get_structures(pas.player.id):
			if s is BaseHub:
				tur += (s as BaseHub).get_turrets().size()
		_check(tur >= 1, "IA passiva construiu torretas (%d)" % tur)
		print("AIB passivo: %d unidades, %d torretas" % [pu, tur])
	var ok := fails.is_empty()
	print("AIB_RESULT " + ("PASS" if ok else "FAIL"))
	get_tree().quit(0 if ok else 1)
