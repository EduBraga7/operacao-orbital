extends Node
## Capturas de tela de partidas reais para verificação visual (REQUER renderização — NÃO use --headless).
## Uso (partida IA x IA, câmera em pontos de interesse):
##   godot --path . --fixed-fps 30 res://tests/Shots.tscn -- --players=cet,cx --map=cratera_kepler \
##         --mode=annihilation --times=15,120,300 --out=docs/shots/kepler --diff=normal --fog=1
## Vitrine de uma facção (jogador 0 humano parado; todas as unidades e prédios criados na base):
##   godot --path . --fixed-fps 30 res://tests/Shots.tscn -- --showcase=cet --map=cratera_kepler --out=docs/shots/cet
## Saída: <out>_<t>s_<vista>.png. Sai com 0 ao terminar, 3 se a cena falhar, 4 em tempo esgotado.

const GAME_SCENE := "res://scenes/core/Game.tscn"

var game: Game = null
var times: Array[float] = []
var out_prefix: String = "docs/shots/shot"
var showcase: String = ""
var _busy: bool = false
var _idx: int = 0
var _staged: bool = false
var _wall_start: int = 0
var _wall_limit_ms: int = 600000


func _ready() -> void:
	var args := _parse_args()
	out_prefix = str(args.get("out", "docs/shots/shot"))
	showcase = str(args.get("showcase", ""))
	_wall_limit_ms = int(float(str(args.get("wall", "600"))) * 1000.0)
	var ts: PackedStringArray = str(args.get("times", "15,120,300" if showcase == "" else "4")).split(",")
	for t in ts:
		times.append(float(t))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out_prefix.get_base_dir()))

	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = str(args.get("map", "cratera_kepler"))
	MatchConfig.mode_id = str(args.get("mode", "annihilation"))
	MatchConfig.fog_enabled = str(args.get("fog", "1")) == "1"
	MatchConfig.match_seed = int(str(args.get("seed", "3")))
	MatchConfig.is_test = true
	if showcase != "":
		# Jogador 0 humano (fica parado) e inimigo passivo: a base do jogador 0 vira vitrine.
		MatchConfig.spectator = false
		var enemy := "cx" if showcase != "cx" else "vs"
		MatchConfig.add_player("Vitrine", showcase, "", 0, 0, false, "normal", 0)
		MatchConfig.add_player("Alvo", enemy, "", 1, 1, true, "passivo", 1)
		MatchConfig.local_player_id = 0
		MatchConfig.fog_enabled = false
	else:
		MatchConfig.spectator = true
		var factions: PackedStringArray = str(args.get("players", "cet,cx")).split(",")
		var diffs: PackedStringArray = str(args.get("diff", "normal")).split(",")
		for i in factions.size():
			var fid := factions[i].strip_edges()
			var diff := diffs[mini(i, diffs.size() - 1)].strip_edges()
			MatchConfig.add_player("IA %d" % i, fid, "", i % 2, i, true, diff, i)
		MatchConfig.local_player_id = 0
	var scene: PackedScene = load(GAME_SCENE)
	if scene == null:
		printerr("Shots: não foi possível carregar ", GAME_SCENE)
		get_tree().quit(3)
		return
	game = scene.instantiate()
	# O nó Shots processa sempre (para capturar com a árvore pausada); a partida não.
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game)
	_wall_start = Time.get_ticks_msec()
	print("Shots: mapa=%s showcase=%s tempos=%s" % [MatchConfig.map_id, showcase, str(times)])


func _process(_delta: float) -> void:
	if game == null or _busy:
		return
	if Time.get_ticks_msec() - _wall_start > _wall_limit_ms:
		printerr("Shots: tempo esgotado")
		get_tree().quit(4)
		return
	if showcase != "" and not _staged and game.elapsed > 1.0:
		_staged = true
		_stage_showcase()
	if _idx >= times.size():
		print("Shots: concluído")
		get_tree().quit(0)
		return
	if game.elapsed >= times[_idx]:
		_busy = true
		_capture_set(times[_idx])


func _capture_set(t: float) -> void:
	get_tree().paused = true
	var views := _views()
	for v in views:
		var pos: Vector3 = v["pos"]
		var zoom: float = v["zoom"]
		_set_camera(pos, zoom)
		for _i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "%s_%ds_%s.png" % [out_prefix, int(t), str(v["name"])]
		img.save_png("res://" + path)
		print("Shots: salvo ", path)
	get_tree().paused = false
	_idx += 1
	_busy = false


## Vistas: base do jogador 0, maior aglomerado de unidades (batalha) e visão geral.
func _views() -> Array:
	var out: Array = []
	var hub: Entity = game.get_main_hub(0) if game.players.size() > 0 else null
	var base_pos := hub.global_position if hub != null and is_instance_valid(hub) else Vector3.ZERO
	out.append({"name": "base", "pos": base_pos, "zoom": 0.35})
	if showcase != "":
		out.append({"name": "base_perto", "pos": base_pos + Vector3(0, 0, 4), "zoom": 0.12})
		out.append({"name": "unidades", "pos": _showcase_row_center(), "zoom": 0.12})
		out.append({"name": "unidades_media", "pos": _showcase_row_center(), "zoom": 0.3})
		return out
	var best := _densest_cluster()
	if best != Vector3.INF:
		out.append({"name": "combate", "pos": best, "zoom": 0.25})
	out.append({"name": "geral", "pos": Vector3.ZERO, "zoom": 1.0})
	return out


func _densest_cluster() -> Vector3:
	var units: Array = game.get_units(-2)
	var best_pos := Vector3.INF
	var best_n := 0
	for u in units:
		if not is_instance_valid(u):
			continue
		var n := 0
		for o in units:
			if is_instance_valid(o) and C.dist2d(u.global_position, o.global_position) < 18.0:
				n += 1
		if n > best_n:
			best_n = n
			best_pos = u.global_position
	return best_pos


## zoom: 0 = mais perto, 1 = mais longe. Tenta as propriedades usuais da câmera (implementação do agente input).
func _set_camera(pos: Vector3, zoom: float) -> void:
	var rig: RTSCamera = game.camera_rig
	if rig == null:
		return
	rig.focus_on(Vector3(pos.x, 0.0, pos.z), true)
	for m in ["set_zoom", "set_zoom_ratio"]:
		if rig.has_method(m):
			rig.call(m, zoom, true)
			return
	for prop in ["zoom", "target_zoom", "_zoom", "_target_zoom", "zoom_t", "_zoom_t"]:
		if prop in rig:
			rig.set(prop, zoom)
	for prop in ["height", "target_height", "_height", "_target_height", "cam_height", "_cam_height"]:
		if prop in rig:
			rig.set(prop, lerpf(18.0, 80.0, zoom))


var _row_center: Vector3 = Vector3.INF


func _showcase_row_center() -> Vector3:
	return _row_center if _row_center != Vector3.INF else Vector3.ZERO


## Preenche a base do jogador 0 com todos os prédios (instantâneos) e cria uma fileira com todas as unidades.
func _stage_showcase() -> void:
	var p: PlayerState = game.get_player(0)
	if p == null:
		return
	var hub: BaseHub = game.get_main_hub(0) as BaseHub
	if hub == null:
		return
	# Nível máximo da base para mostrar as peças T2/T3.
	if "level" in hub:
		hub.level = hub.get_max_level() if hub.has_method("get_max_level") else 3
		if hub.has_method("refresh_stats"):
			hub.refresh_stats()
		if hub.model != null:
			Models.set_visual_tier(hub.model, hub.level)
		for s in hub.slots:
			if s is BuildSlot:
				(s as BuildSlot).set_unlocked(true)
	var bids := ["supply", "power", "barracks", "garage", "hangar", "armory"]
	var i := 0
	for s in hub.slots:
		if i >= bids.size():
			break
		if s is BuildSlot and (s as BuildSlot).is_empty():
			var b: Building = game.create_building(0, s, bids[i], true)
			if b != null and i % 2 == 0 and b.has_method("refresh_stats"):
				b.tier = 2
				if b.model != null:
					Models.set_visual_tier(b.model, 2)
			i += 1
	for ts in hub.turret_slots:
		if ts is TurretSlot and (ts as TurretSlot).is_empty():
			game.create_turret(0, ts, "turret", true)
	# Fileira de unidades à frente da base.
	var units: Dictionary = p.faction.get("units", {})
	var fwd := Vector3(sin(hub.facing), 0, cos(hub.facing))
	var right := Vector3(fwd.z, 0, -fwd.x)
	var origin := hub.global_position + fwd * 34.0
	_row_center = origin
	var ids: Array = units.keys()
	var n := ids.size()
	for k in n:
		var pos: Vector3 = origin + right * ((float(k) - float(n - 1) * 0.5) * 7.0)
		game.spawn_unit(0, str(ids[k]), pos, hub.facing + PI, false)


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "1"
	return out
