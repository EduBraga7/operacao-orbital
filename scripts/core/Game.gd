class_name Game
extends Node3D
## Controlador da partida: registro de entidades, jogadores, consultas espaciais, spawn, fim de jogo.
## OWNER: agente core-game.
##
## Cena: res://scenes/core/Game.tscn (criada pelo core-game) com a árvore:
##   Game (Node3D, este script)
##   ├─ WorldEnvironment, Sun (DirectionalLight3D)
##   ├─ Map (Node3D, MapBuilder.gd)
##   ├─ Entities (Node3D) ─ Neutral / Buildings / Units (Node3D)
##   ├─ Effects (Node3D, Effects.gd)
##   ├─ RTSCamera (instância de res://scenes/core/RTSCamera.tscn)
##   ├─ FogOfWar (Node3D, FogOfWar.gd)
##   ├─ Players (Node)          # PlayerState e AIDirector criados em código
##   ├─ Powers (Node, PowersSystem.gd)
##   ├─ Mode (Node, ModeController.gd)
##   ├─ PlayerController (Node, PlayerController.gd)
##   └─ HUD (CanvasLayer, HUD.gd)
## Outros sistemas devem usar os CAMPOS abaixo (game.effects, game.fog...), nunca caminhos de nó.
##
## Ordem do frame de física (Game._physics_process, process_physics_priority = -10):
##   if is_over or paused: return
##   elapsed += delta; spatial.rebuild(entities)
##   players[i].tick(delta); ai_directors[i].tick(delta)
##   for e in entities: if e.alive: e.tick(delta)   (cópia da lista; entidades podem morrer no meio)
##   powers.tick(delta); mode.tick(delta); fog.tick(delta)

signal match_started
signal match_over(winning_team: int)

static var current: Game = null

var map: MapBuilder = null
var effects: Effects = null
var camera_rig: RTSCamera = null
var fog: FogOfWar = null
var powers: PowersSystem = null
var mode: ModeController = null
var controller: PlayerController = null
var hud: HUD = null
## Ambiente e sol (a cena os fornece; MapBuilder.apply_environment os configura).
var world_env: WorldEnvironment = null
var sun: DirectionalLight3D = null

var pathfinder: Pathfinder = null
var spatial: SpatialGrid = null
var map_def: Dictionary = {}
var players: Array[PlayerState] = []
var ai_directors: Array[AIDirector] = []
## Todas as entidades vivas registradas (inclui neutras).
var entities: Array[Entity] = []
var elapsed: float = 0.0
var is_over: bool = false
var winning_team: int = -1
var rng := RandomNumberGenerator.new()
## Nós-pai para entidades (atribuídos no _ready a partir da cena).
var units_root: Node3D = null
var buildings_root: Node3D = null
var neutral_root: Node3D = null
## Nó-pai de PlayerState/AIDirector.
var players_node: Node = null
## Game concede +LP ao subir a base principal (nível 2 e 3) via EventBus.building_upgraded. BaseHub NÃO deve duplicar.
var grant_hub_level_lp: bool = true
## true depois que setup_match() terminou (a simulação só roda a partir daí).
var is_setup_done: bool = false

# Índices do registro (mantidos em register/unregister; getters devolvem CÓPIAS seguras para iterar).
var _next_entity_id: int = 0
var _units_all: Array[Unit] = []
var _structs_all: Array[Entity] = []
var _hubs_all: Array[BaseHub] = []
var _points: Array[CapturePoint] = []
var _sites: Array[ExpansionSite] = []
var _crates: Array[SupplyCrate] = []
var _units_by_pid: Dictionary = {}
var _structs_by_pid: Dictionary = {}
var _hubs_by_pid: Dictionary = {}
var _local_player: PlayerState = null
## "<pid>:<tipo>" -> instante (elapsed) do último alerta "sob ataque".
var _last_alert: Dictionary = {}
var _prune_timer: float = 0.0
## Buffer reaproveitado pelas consultas de alvo (evita alocação por chamada).
var _scratch: Array[Entity] = []
var _game_speed: float = 1.0


# ------------------------------------------------------------- ciclo de vida

func _ready() -> void:
	Game.current = self
	process_physics_priority = -10
	_bind_nodes()
	pathfinder = Pathfinder.new()
	spatial = SpatialGrid.new()
	if MatchConfig.players.is_empty():
		MatchConfig.reset_default()
	if not EventBus.building_upgraded.is_connected(_on_building_upgraded):
		EventBus.building_upgraded.connect(_on_building_upgraded)
	call_deferred("setup_match")


func _exit_tree() -> void:
	if Game.current == self:
		Game.current = null
	if EventBus.building_upgraded.is_connected(_on_building_upgraded):
		EventBus.building_upgraded.disconnect(_on_building_upgraded)
	Engine.time_scale = 1.0
	if is_inside_tree():
		get_tree().paused = false


## Obtém (ou cria, se a cena estiver incompleta) os nós do sistema.
func _bind_nodes() -> void:
	world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	if world_env == null:
		world_env = WorldEnvironment.new()
		world_env.environment = Environment.new()
		_adopt("WorldEnvironment", world_env)
	sun = get_node_or_null("Sun") as DirectionalLight3D
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.shadow_enabled = true
		_adopt("Sun", sun)
	map = get_node_or_null("Map") as MapBuilder
	if map == null:
		map = MapBuilder.new()
		_adopt("Map", map)
	var ents := get_node_or_null("Entities") as Node3D
	if ents == null:
		ents = Node3D.new()
		_adopt("Entities", ents)
	neutral_root = ents.get_node_or_null("Neutral") as Node3D
	if neutral_root == null:
		neutral_root = Node3D.new()
		neutral_root.name = "Neutral"
		ents.add_child(neutral_root)
	buildings_root = ents.get_node_or_null("Buildings") as Node3D
	if buildings_root == null:
		buildings_root = Node3D.new()
		buildings_root.name = "Buildings"
		ents.add_child(buildings_root)
	units_root = ents.get_node_or_null("Units") as Node3D
	if units_root == null:
		units_root = Node3D.new()
		units_root.name = "Units"
		ents.add_child(units_root)
	effects = get_node_or_null("Effects") as Effects
	if effects == null:
		effects = Effects.new()
		_adopt("Effects", effects)
	camera_rig = get_node_or_null("RTSCamera") as RTSCamera
	if camera_rig == null:
		var cam_scene: PackedScene = load("res://scenes/core/RTSCamera.tscn")
		if cam_scene != null:
			camera_rig = cam_scene.instantiate() as RTSCamera
			_adopt("RTSCamera", camera_rig)
	fog = get_node_or_null("FogOfWar") as FogOfWar
	if fog == null:
		fog = FogOfWar.new()
		_adopt("FogOfWar", fog)
	players_node = get_node_or_null("Players")
	if players_node == null:
		players_node = Node.new()
		_adopt("Players", players_node)
	powers = get_node_or_null("Powers") as PowersSystem
	if powers == null:
		powers = PowersSystem.new()
		_adopt("Powers", powers)
	mode = get_node_or_null("Mode") as ModeController
	if mode == null:
		mode = ModeController.new()
		_adopt("Mode", mode)
	controller = get_node_or_null("PlayerController") as PlayerController
	if controller == null:
		controller = PlayerController.new()
		_adopt("PlayerController", controller)
	hud = get_node_or_null("HUD") as HUD
	if hud == null:
		hud = HUD.new()
		hud.process_mode = Node.PROCESS_MODE_ALWAYS
		_adopt("HUD", hud)


func _adopt(node_name: String, n: Node) -> void:
	n.name = node_name
	add_child(n)


## Monta a partida a partir de MatchConfig: mapa, jogadores, bases iniciais, unidades iniciais,
## pontos de captura, locais de expansão, sistemas (fog, poderes, modo, IA, controle local, HUD).
func setup_match() -> void:
	if is_setup_done:
		return
	# --- mapa
	var map_id: String = MatchConfig.map_id
	map_def = GameDB.get_map(map_id)
	if map_def.is_empty():
		var ids := GameDB.get_map_ids()
		if ids.is_empty():
			push_error("Game: nenhum mapa disponível (%s)" % map_id)
			return
		map_def = GameDB.get_map(ids[0])
		push_warning("Game: mapa '%s' inválido; usando '%s'" % [map_id, ids[0]])
	if MatchConfig.match_seed != 0:
		rng.seed = MatchConfig.match_seed
	else:
		rng.randomize()
	var map_size: Vector2 = map_def.get("size", Vector2(240, 240))
	get_tree().paused = false
	effects.setup(self)
	pathfinder.setup(map_size)
	map.build(self, map_def)

	# --- jogadores
	_create_players()
	if players.is_empty():
		push_error("Game: nenhum jogador configurado")
		return
	var sites: Array = map_def.get("start_sites", [])
	var site_for: Array[int] = _assign_start_sites(sites)
	for i in players.size():
		var p := players[i]
		if p.team == C.HORDE_TEAM:
			continue
		var sidx: int = site_for[i] if i < site_for.size() else -1
		p.start_index = sidx
		if sidx >= 0 and sidx < sites.size():
			var sd: Dictionary = sites[sidx]
			var sp: Vector2 = sd.get("pos", Vector2.ZERO)
			p.start_pos = C.v3(sp)
		else:
			# mais jogadores que locais: posição sintética num anel dentro do mapa
			var ang := TAU * float(i) / float(maxi(players.size(), 1)) + 0.4
			var rad := minf(map_size.x, map_size.y) * 0.36
			p.start_pos = Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
			push_warning("Game: mapa sem local de partida livre para o jogador %d" % i)
		var to_center := Vector3.ZERO - p.start_pos
		p.start_facing = C.yaw_to(to_center) if to_center.length() > 0.5 else 0.0

	# --- bases e unidades iniciais
	for p in players:
		if p.team == C.HORDE_TEAM:
			continue
		var hub := create_base(p.id, p.start_pos, p.start_facing, true)
		_spawn_start_units(p, hub)
		p.recompute_income()
		p.recompute_pop_cap()

	# --- neutros
	_create_capture_points()
	_create_expansion_sites()

	# --- sistemas
	var lp := get_local_player()
	fog.setup(self, map_size, MatchConfig.fog_enabled and not MatchConfig.spectator)
	fog.local_team = lp.team if (lp != null and lp.is_local) else -1
	powers.setup(self)
	mode.setup(self, MatchConfig.mode_id)
	for p in players:
		if p.is_ai and p.team != C.HORDE_TEAM:
			var ai := AIDirector.new()
			ai.name = "AI_%d" % p.id
			players_node.add_child(ai)
			ai.setup(self, p)
			ai_directors.append(ai)
	controller.setup(self, lp)
	hud.setup(self)

	# --- câmera, ambiente, música
	if camera_rig != null:
		camera_rig.set_bounds(map.bounds)
		var focus := Vector3.ZERO
		if lp != null and lp.is_local:
			var mh := get_main_hub(lp.id)
			focus = mh.global_position if mh != null else lp.start_pos
		camera_rig.focus_on(focus, true)
	map.apply_environment(world_env, sun)
	if not MatchConfig.is_test:
		Sfx.play_music("battle")
		set_game_speed(MatchConfig.game_speed)
	is_setup_done = true
	for p in players:
		p.recompute_income()
		p.recompute_pop_cap()
	match_started.emit()


## Cria PlayerState para cada jogador de MatchConfig (+ a horda no modo "survival").
func _create_players() -> void:
	var fallback_faction := ""
	var fids := GameDB.get_faction_ids()
	if not fids.is_empty():
		fallback_faction = fids[0]
	var local_id := _resolve_local_id()
	for i in MatchConfig.players.size():
		var cfg: Dictionary = MatchConfig.players[i].duplicate()
		cfg["id"] = i
		if GameDB.get_faction(str(cfg.get("faction", ""))).is_empty() and fallback_faction != "":
			push_warning("Game: facção '%s' inválida; usando '%s'" % [cfg.get("faction", ""), fallback_faction])
			cfg["faction"] = fallback_faction
			cfg["commander"] = ""
		var p := PlayerState.new()
		players_node.add_child(p)
		p.setup(self, cfg)
		p.is_local = (i == local_id)
		players.append(p)
	if MatchConfig.mode_id == "survival":
		_create_horde_player()
	_local_player = null
	for p in players:
		if p.is_local:
			_local_player = p
			break
	if _local_player == null and not players.is_empty():
		_local_player = players[0]


func _resolve_local_id() -> int:
	if MatchConfig.spectator or not MatchConfig.has_human():
		return -1
	var cfg := MatchConfig.get_player_cfg(MatchConfig.local_player_id)
	if not cfg.is_empty() and not bool(cfg.get("is_ai", true)):
		return MatchConfig.local_player_id
	for i in MatchConfig.players.size():
		if not bool(MatchConfig.players[i].get("is_ai", true)):
			return i
	return -1


## Jogador-horda do modo Resistência: sem base, sem AIDirector (o ModeController o conduz).
func _create_horde_player() -> void:
	var faction := MatchConfig.survival_horde_faction
	if faction == "" or GameDB.get_faction(faction).is_empty():
		var used := {}
		for cfg in MatchConfig.players:
			if not bool(cfg.get("is_ai", true)):
				used[str(cfg.get("faction", ""))] = true
		faction = ""
		for fid in GameDB.get_faction_ids():
			if not used.has(fid):
				faction = fid
				break
		if faction == "":
			faction = "cx"
	var cmd := ""
	var cmds: Array = GameDB.get_commanders(faction)
	if not cmds.is_empty():
		cmd = str((cmds[0] as Dictionary).get("id", ""))
	var cfg := {
		"id": players.size(), "name": "Horda", "faction": faction, "commander": cmd,
		"team": C.HORDE_TEAM, "color_idx": 1, "is_ai": true, "ai_difficulty": "normal", "start_index": -1,
	}
	var p := PlayerState.new()
	players_node.add_child(p)
	p.setup(self, cfg)
	p.color = Color(0.9, 0.15, 0.12)
	p.is_local = false
	players.append(p)


## Escolhe o local de partida de cada jogador (índice em start_sites; -1 = sem local).
func _assign_start_sites(sites: Array) -> Array[int]:
	var n := players.size()
	var result: Array[int] = []
	result.resize(n)
	result.fill(-1)
	if sites.is_empty():
		return result
	var real: Array[int] = []
	for i in n:
		if players[i].team != C.HORDE_TEAM:
			real.append(i)
	# Índices padrão sequenciais (0..n-1) em partidas por equipes: aliados em locais vizinhos.
	var sequential := true
	for i in real:
		if int(MatchConfig.players[i].get("start_index", -1)) != i:
			sequential = false
	var has_team_pair := false
	var team_count := {}
	for i in real:
		team_count[players[i].team] = int(team_count.get(players[i].team, 0)) + 1
	for t in team_count.keys():
		if int(team_count[t]) >= 2 and team_count.size() >= 2:
			has_team_pair = true
	if sequential and has_team_pair and real.size() >= 3 and real.size() <= sites.size():
		return _assign_neighbour_sites(sites, real, result)
	var used := {}
	# 1) índices explícitos e válidos
	for i in real:
		var si: int = int(MatchConfig.players[i].get("start_index", -1))
		if si >= 0 and si < sites.size() and not used.has(si):
			result[i] = si
			used[si] = true
	# 2) o resto: perto de aliados / longe de inimigos
	for i in real:
		if result[i] >= 0:
			continue
		var best := -1
		var best_score := -INF
		for s in sites.size():
			if used.has(s):
				continue
			var sp := _site_pos(sites, s)
			var score := 0.0
			var ally_d := INF
			var enemy_d := INF
			for j in real:
				if j == i or result[j] < 0:
					continue
				var d := sp.distance_to(_site_pos(sites, result[j]))
				if players[j].team == players[i].team:
					ally_d = minf(ally_d, d)
				else:
					enemy_d = minf(enemy_d, d)
			if ally_d < INF:
				score = 100000.0 - ally_d
			elif enemy_d < INF:
				score = enemy_d
			else:
				score = -float(s)
			if score > best_score:
				best_score = score
				best = s
		result[i] = best
		if best >= 0:
			used[best] = true
	return result


func _site_pos(sites: Array, idx: int) -> Vector2:
	var d: Dictionary = sites[idx]
	return d.get("pos", Vector2.ZERO)


## Distribui as equipes pelos primeiros `real.size()` locais: aliados o mais próximos possível entre si
## e inimigos o mais distantes possível (força bruta sobre permutações; poucos jogadores).
func _assign_neighbour_sites(sites: Array, real: Array[int], result: Array[int]) -> Array[int]:
	var n := real.size()
	var sp: Array[Vector2] = []
	for s in n:
		sp.append(_site_pos(sites, s))
	var perm: Array[int] = []
	for s in n:
		perm.append(s)
	var best_perm: Array[int] = perm.duplicate()
	var best_ally := INF
	var best_enemy := -INF
	var stack: Array = [[perm.duplicate(), 0]]
	if n > 6:
		# muitos jogadores: mantém a ordem sequencial
		for k in n:
			result[real[k]] = k
		return result
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var cur: Array[int] = item[0]
		var k: int = item[1]
		if k >= n - 1:
			var ally := 0.0
			var enemy := 0.0
			for i in n:
				for j in range(i + 1, n):
					var d := sp[cur[i]].distance_to(sp[cur[j]])
					if players[real[i]].team == players[real[j]].team:
						ally += d
					else:
						enemy += d
			if ally < best_ally - 0.01 or (absf(ally - best_ally) <= 0.01 and enemy > best_enemy):
				best_ally = ally
				best_enemy = enemy
				best_perm = cur.duplicate()
			continue
		for i in range(k, n):
			var nxt: Array[int] = cur.duplicate()
			var tmp := nxt[k]
			nxt[k] = nxt[i]
			nxt[i] = tmp
			stack.append([nxt, k + 1])
	for k in n:
		result[real[k]] = best_perm[k]
	return result


## Unidades iniciais da facção, em grade à frente da base principal, perto do ponto de reunião.
func _spawn_start_units(p: PlayerState, hub: BaseHub) -> void:
	var list: Array = p.faction.get("start_units", [])
	if list.is_empty():
		return
	var fwd := Vector3(sin(p.start_facing), 0.0, cos(p.start_facing))
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	var hub_r: float = hub.radius if hub != null else 7.0
	if hub != null:
		hub.ensure_rally()
	var anchor :=p.start_pos + fwd * (maxf(hub_r, 5.0) + 10.0)
	if hub != null and hub.rally_point != Vector3.ZERO and C.dist2d(hub.rally_point, p.start_pos) > hub_r + 3.0:
		anchor = C.flat(hub.rally_point)
	var cols := 4
	var spacing := 5.0
	for i in list.size():
		var row := i / cols
		var col := i % cols
		var cnt := mini(cols, list.size() - row * cols)
		var pos := anchor + fwd * (float(row) * spacing) + side * ((float(col) - float(cnt - 1) * 0.5) * spacing)
		var u := spawn_unit(p.id, str(list[i]), pos, p.start_facing, false)
		if u != null:
			var upop: int = int(u.def.get("pop", 0))
			if upop == 0:
				upop = int(p.faction.get("units", {}).get(str(list[i]), {}).get("pop", 0))
			p.pop += upop
			u.set_meta("pop", upop)


func _create_capture_points() -> void:
	var rn: Array = map_def.get("resource_nodes", [])
	var n_sup := 0
	var n_ene := 0
	for d in rn:
		var dd: Dictionary = d
		var ptype := str(dd.get("type", "supply"))
		var pname := str(dd.get("name", ""))
		if pname == "":
			if ptype == "energy":
				n_ene += 1
				pname = "Nó de Energia %d" % n_ene
			else:
				n_sup += 1
				pname = "Extrator de Suprimentos %d" % n_sup
		var pp: Vector2 = dd.get("pos", Vector2.ZERO)
		_make_point(ptype, pname, C.v3(pp))
	if MatchConfig.mode_id == "domination":
		var cps: Array = map_def.get("control_points", [])
		for d in cps:
			var dd: Dictionary = d
			var pp: Vector2 = dd.get("pos", Vector2.ZERO)
			_make_point("control", str(dd.get("name", "Ponto")), C.v3(pp))


func _make_point(ptype: String, pname: String, pos: Vector3) -> CapturePoint:
	var cp := CapturePoint.new()
	cp.setup_point(self, ptype, pname, pos)
	cp.position = pos
	neutral_root.add_child(cp)
	register_entity(cp)
	return cp


func _create_expansion_sites() -> void:
	var list: Array = map_def.get("expansion_sites", [])
	for i in list.size():
		var dd: Dictionary = list[i]
		var sp: Vector2 = dd.get("pos", Vector2.ZERO)
		var pos := C.v3(sp)
		var to_center := Vector3.ZERO - pos
		var facing := C.yaw_to(to_center) if to_center.length() > 0.5 else 0.0
		var site := ExpansionSite.new()
		site.setup_site(self, i, pos, facing)
		site.position = pos
		neutral_root.add_child(site)
		register_entity(site)


func get_local_player() -> PlayerState:
	if _local_player != null:
		return _local_player
	for p in players:
		if p.is_local:
			return p
	return players[0] if not players.is_empty() else null


func get_player(pid: int) -> PlayerState:
	if pid < 0 or pid >= players.size():
		return null
	return players[pid]


## Jogadores de equipes diferentes são inimigos. Neutro (-1) nunca é inimigo nem aliado.
func are_enemies(pid_a: int, pid_b: int) -> bool:
	if pid_a < 0 or pid_b < 0 or pid_a >= players.size() or pid_b >= players.size():
		return false
	return players[pid_a].team != players[pid_b].team


func are_allies(pid_a: int, pid_b: int) -> bool:
	if pid_a < 0 or pid_b < 0 or pid_a >= players.size() or pid_b >= players.size():
		return false
	return players[pid_a].team == players[pid_b].team


## Equipes ainda vivas (com pelo menos um jogador não derrotado). Inclui a equipe da horda (Resistência).
func get_alive_teams() -> Array[int]:
	var out: Array[int] = []
	for p in players:
		if p.alive and not out.has(p.team):
			out.append(p.team)
	return out


# ----------------------------------------------------------------- frame

func _physics_process(delta: float) -> void:
	if is_over or not is_setup_done or get_tree().paused:
		return
	elapsed += delta
	var _t := Time.get_ticks_usec()
	spatial.rebuild(entities)
	_t = _perf_mark("spatial", _t)
	for p in players:
		p.tick(delta)
	_t = _perf_mark("players", _t)
	for ai in ai_directors:
		if ai.player != null and ai.player.alive:
			ai.tick(delta)
	_t = _perf_mark("ai", _t)
	var list: Array[Entity] = entities.duplicate()
	for e in list:
		if is_instance_valid(e) and e.alive:
			e.tick(delta)
	_t = _perf_mark("entities", _t)
	if perf_enabled:
		Unit.prof_enabled = true
		for k in Unit.prof_parts.keys():
			var ms := float(Unit.prof_parts[k]) / 1000.0
			perf_peaks["u_" + str(k)] = maxf(float(perf_peaks.get("u_" + str(k), 0.0)), ms)
		Unit.prof_parts.clear()
	powers.tick(delta)
	_t = _perf_mark("powers", _t)
	mode.tick(delta)
	_t = _perf_mark("mode", _t)
	fog.tick(delta)
	_t = _perf_mark("fog", _t)
	_prune_timer += delta
	if _prune_timer >= 2.0:
		_prune_timer = 0.0
		_prune_invalid()


## Perfil por etapa (só quando perf_enabled): pico em ms de cada etapa do tick.
var perf_enabled := false
var perf_peaks: Dictionary = {}


func _perf_mark(key: String, t0: int) -> int:
	var now := Time.get_ticks_usec()
	if perf_enabled:
		perf_peaks[key] = maxf(float(perf_peaks.get(key, 0.0)), float(now - t0) / 1000.0)
	return now


## Remove do registro referências a entidades liberadas sem passar por die() (defesa em profundidade).
func _prune_invalid() -> void:
	var dirty := false
	for i in entities.size():
		var raw: Variant = entities[i]
		if not is_instance_valid(raw) or not (raw as Entity).alive:
			dirty = true
			break
	if not dirty:
		return
	var keep: Array[Entity] = []
	for i in entities.size():
		var raw: Variant = entities[i]
		if is_instance_valid(raw) and (raw as Entity).alive:
			keep.append(raw)
	entities = keep
	_units_all.clear()
	_structs_all.clear()
	_hubs_all.clear()
	_points.clear()
	_sites.clear()
	_crates.clear()
	_units_by_pid.clear()
	_structs_by_pid.clear()
	_hubs_by_pid.clear()
	for e in entities:
		_index_add(e)


# ------------------------------------------------------------ registro

## Atribui entity_id, adiciona a `entities` e à grade espacial, emite EventBus.entity_spawned.
func register_entity(e: Entity) -> void:
	if e == null or e.entity_id != 0:
		return
	_next_entity_id += 1
	e.entity_id = _next_entity_id
	entities.append(e)
	spatial.insert(e)
	_index_add(e)
	EventBus.entity_spawned.emit(e)


func unregister_entity(e: Entity) -> void:
	if e == null:
		return
	var idx := entities.find(e)
	if idx < 0:
		return
	entities.remove_at(idx)
	spatial.remove(e)
	_index_remove(e)


func _index_add(e: Entity) -> void:
	if e is Unit:
		_units_all.append(e)
		_pid_list(_units_by_pid, e.owner_id).append(e)
	elif e is BaseHub:
		_hubs_all.append(e)
		_structs_all.append(e)
		_pid_list(_hubs_by_pid, e.owner_id).append(e)
		_pid_list(_structs_by_pid, e.owner_id).append(e)
	elif e is Building or e is Turret:
		_structs_all.append(e)
		_pid_list(_structs_by_pid, e.owner_id).append(e)
	elif e is CapturePoint:
		_points.append(e)
	elif e is ExpansionSite:
		_sites.append(e)
	elif e is SupplyCrate:
		_crates.append(e)


func _index_remove(e: Entity) -> void:
	if e is Unit:
		_units_all.erase(e)
		_pid_list(_units_by_pid, e.owner_id).erase(e)
	elif e is BaseHub:
		_hubs_all.erase(e)
		_structs_all.erase(e)
		_pid_list(_hubs_by_pid, e.owner_id).erase(e)
		_pid_list(_structs_by_pid, e.owner_id).erase(e)
	elif e is Building or e is Turret:
		_structs_all.erase(e)
		_pid_list(_structs_by_pid, e.owner_id).erase(e)
	elif e is CapturePoint:
		_points.erase(e)
	elif e is ExpansionSite:
		_sites.erase(e)
	elif e is SupplyCrate:
		_crates.erase(e)


## Lista (criada sob demanda) do jogador `pid` dentro de um dicionário de índices.
func _pid_list(dict: Dictionary, pid: int) -> Array:
	var arr: Variant = dict.get(pid, null)
	if arr == null:
		arr = []
		dict[pid] = arr
	return arr


func _is_temporary(e: Entity) -> bool:
	if e.has_meta("temporary"):
		return true
	if e is Unit and (e as Unit).temporary_left > 0.0:
		return true
	return false


## Chamado por Entity.take_damage quando há dano > 0: estatísticas, alertas "sob ataque"
## (Balance.UNDER_ATTACK_ALERT_COOLDOWN), EventBus.entity_damaged.
func on_entity_damaged(e: Entity, attacker: Entity, amount: float) -> void:
	if e == null:
		return
	var atk: Entity = attacker if (attacker != null and is_instance_valid(attacker)) else null
	if atk != null and atk.owner_id >= 0:
		var ap := get_player(atk.owner_id)
		if ap != null and (e.owner_id < 0 or are_enemies(atk.owner_id, e.owner_id)):
			ap.stats["damage_dealt"] = float(ap.stats["damage_dealt"]) + amount
	EventBus.entity_damaged.emit(e, amount, atk)
	if e.owner_id < 0:
		return
	var victim := get_player(e.owner_id)
	if victim == null or victim.team == C.HORDE_TEAM or not victim.alive:
		return
	if atk != null and atk.owner_id >= 0 and not are_enemies(atk.owner_id, e.owner_id):
		return
	if e is Unit and _is_temporary(e):
		return
	var is_struct := e.kind == C.Kind.BUILDING or e.kind == C.Kind.HUB or e.kind == C.Kind.TURRET
	var shown := victim.is_local or victim == get_local_player()
	if victim.is_ai and not shown:
		return
	var key := "%d:%d" % [victim.id, 1 if is_struct else 0]
	var last: float = _last_alert.get(key, -1000.0)
	if elapsed - last < Balance.UNDER_ATTACK_ALERT_COOLDOWN:
		return
	_last_alert[key] = elapsed
	var text := "Sua base está sob ataque!" if is_struct else "Suas tropas estão sob ataque!"
	notify(victim.id, text, "alert", e.global_position)
	if shown:
		EventBus.minimap_ping.emit(e.global_position, Color(1.0, 0.25, 0.2))
		Sfx.play_ui("alert_attack")


## Chamado por Entity.die ANTES do queue_free: unregister, estatísticas (kills/perdas), LP por abate
## (Balance.LP_PER_KILL_VALUE), killer.on_kill(e), liberação de população (Unit), reembolso VS
## (Balance.VS_RECYCLE), efeitos de morte (effects.death_effect), notificações, EventBus.entity_died.
func on_entity_died(e: Entity, killer: Entity) -> void:
	if e == null:
		return
	unregister_entity(e)
	var temporary := _is_temporary(e)
	var recycled := bool(e.get_meta("recycled", false))
	var owner_p := get_player(e.owner_id)
	var k: Entity = killer if (killer != null and is_instance_valid(killer)) else null
	var is_struct := e.kind == C.Kind.BUILDING or e.kind == C.Kind.HUB or e.kind == C.Kind.TURRET
	var owner_alive := owner_p != null and owner_p.alive
	# perdas do dono
	if owner_p != null and not temporary and not recycled:
		if e.kind == C.Kind.UNIT:
			owner_p.stats["units_lost"] = int(owner_p.stats["units_lost"]) + 1
		elif is_struct:
			owner_p.stats["buildings_lost"] = int(owner_p.stats["buildings_lost"]) + 1
	# abates do matador
	if k != null and k.owner_id >= 0 and e.owner_id >= 0 and not temporary and not recycled and are_enemies(k.owner_id, e.owner_id):
		var kp := get_player(k.owner_id)
		if kp != null:
			kp.stats["kills"] = int(kp.stats["kills"]) + 1
			kp.add_kill_value(e.value)
		if k is Unit:
			(k as Unit).add_xp(e.value)
		k.on_kill(e)
	# população
	if e is Unit and owner_p != null and not temporary:
		var upop := int(e.get_meta("pop", 0))
		if upop > 0:
			e.set_meta("pop", 0)
			owner_p.release_pop(upop)
	# VS "Reciclagem"
	if e is Unit and owner_p != null and owner_alive and not temporary and owner_p.faction_id == "vs" and owner_p.team != C.HORDE_TEAM:
		var ucost: Dictionary = e.def.get("cost", {})
		var rs := float(ucost.get("sup", 0)) * Balance.VS_RECYCLE
		var re := float(ucost.get("ene", 0)) * Balance.VS_RECYCLE
		if rs + re > 0.0:
			owner_p.add_resources(rs, re, false)
			if effects != null and e.visible_to_local:
				var txt := "+%d S" % int(rs) if re < 1.0 else "+%d S +%d E" % [int(rs), int(re)]
				effects.floating_text(e.global_position + Vector3(0, e.height, 0), txt, Color(0.6, 1.0, 0.7))
	if effects != null:
		effects.death_effect(e)
	# estrutura perdida
	if is_struct and owner_p != null and not recycled:
		if owner_alive:
			var shown := owner_p.is_local or owner_p == get_local_player()
			if shown or not owner_p.is_ai:
				notify(owner_p.id, "Estrutura perdida: %s" % e.display_name, "alert", e.global_position)
		if e is BaseHub and camera_rig != null and (owner_p.is_local or owner_p == get_local_player()):
			camera_rig.shake(0.9, 0.7)
	EventBus.entity_died.emit(e, k)
	if is_struct and owner_p != null:
		owner_p.recompute_income()
		owner_p.recompute_pop_cap()


## Chamado por Building/BaseHub/Turret ao terminar a construção: renda, estatística, EventBus.building_completed.
func on_building_completed(e: Entity) -> void:
	if e == null:
		return
	var p := get_player(e.owner_id)
	if p != null:
		var count := true
		if e is BaseHub and (e as BaseHub).is_main:
			count = false
		if count:
			p.stats["buildings_built"] = int(p.stats["buildings_built"]) + 1
		p.recompute_income()
		p.recompute_pop_cap()
		if p.is_local and is_setup_done:
			Sfx.play("build_complete", e.global_position)
	EventBus.building_completed.emit(e)


## Melhoria de tier/nível concluída: renda, população e bônus de LP da base principal.
func _on_building_upgraded(e: Entity, new_level: int) -> void:
	if e == null or not is_instance_valid(e) or e.game != self:
		return
	var p := get_player(e.owner_id)
	if p == null:
		return
	if e is BaseHub and (e as BaseHub).is_main and new_level >= 2:
		var meta_key := "lp_level_%d" % new_level
		if not e.has_meta(meta_key):
			e.set_meta(meta_key, true)
			if grant_hub_level_lp:
				p.add_leader_points(Balance.LP_HUB_LEVEL_BONUS)
	p.recompute_income()
	p.recompute_pop_cap()


## Reaplica modificadores do jogador em todas as suas entidades (e.refresh_stats()).
func on_mods_changed(pid: int) -> void:
	var list: Array[Entity] = entities.duplicate()
	for e in list:
		if is_instance_valid(e) and e.alive and e.owner_id == pid:
			e.refresh_stats()
	var p := get_player(pid)
	if p != null:
		p.recompute_income()
		p.recompute_pop_cap()


# ------------------------------------------------------------- consultas

func get_entities() -> Array[Entity]:
	return entities


## pid = -2 => todos os jogadores. Retorna uma CÓPIA (seguro iterar enquanto unidades morrem).
func get_units(pid: int = -2) -> Array[Unit]:
	var out: Array[Unit] = []
	if pid == -2:
		out.assign(_units_all)
	else:
		var arr: Variant = _units_by_pid.get(pid, null)
		if arr != null:
			out.assign(arr)
	return out


## Building + BaseHub + Turret do jogador (pid = -2 => todos). Retorna uma CÓPIA.
func get_structures(pid: int = -2) -> Array[Entity]:
	var out: Array[Entity] = []
	if pid == -2:
		out.assign(_structs_all)
	else:
		var arr: Variant = _structs_by_pid.get(pid, null)
		if arr != null:
			out.assign(arr)
	return out


func get_hubs(pid: int = -2) -> Array[BaseHub]:
	var out: Array[BaseHub] = []
	if pid == -2:
		out.assign(_hubs_all)
	else:
		var arr: Variant = _hubs_by_pid.get(pid, null)
		if arr != null:
			out.assign(arr)
	return out


func get_main_hub(pid: int) -> BaseHub:
	var arr: Variant = _hubs_by_pid.get(pid, null)
	if arr == null:
		return null
	for h in (arr as Array):
		var hub: BaseHub = h
		if hub.is_main and hub.alive:
			return hub
	return null


func get_buildings_of_type(pid: int, building_id: String) -> Array[Building]:
	var out: Array[Building] = []
	var arr: Variant = _structs_by_pid.get(pid, null) if pid != -2 else _structs_all
	if arr == null:
		return out
	for s in (arr as Array):
		if s is Building and (s as Building).building_id == building_id and (s as Building).alive:
			out.append(s)
	return out


func get_capture_points() -> Array[CapturePoint]:
	var out: Array[CapturePoint] = []
	out.assign(_points)
	return out


func get_expansion_sites() -> Array[ExpansionSite]:
	var out: Array[ExpansionSite] = []
	out.assign(_sites)
	return out


func get_crates() -> Array[SupplyCrate]:
	var out: Array[SupplyCrate] = []
	out.assign(_crates)
	return out


## Entidades vivas cuja distância 2D até pos <= radius + e.radius (usa SpatialGrid).
func query_radius(pos: Vector3, radius: float) -> Array[Entity]:
	var out: Array[Entity] = []
	spatial.query_into(pos, radius, out)
	var w := 0
	for i in out.size():
		var e: Entity = out[i]
		if e.alive and C.dist2d(e.global_position, pos) - e.radius <= radius:
			out[w] = e
			w += 1
	out.resize(w)
	return out


func _team_of(pid: int) -> int:
	if pid < 0 or pid >= players.size():
		return -999
	return players[pid].team


func _fog_sees(team: int, e: Entity) -> bool:
	return fog == null or not fog.enabled or fog.is_entity_visible_to_team(team, e)


## Inimigo válido mais próximo de `from_pos` (até `max_dist`, medido até a borda).
## Considera somente entidades targetable, vivas, visíveis para a equipe de pid (névoa) e que a arma atinge.
func find_nearest_enemy(pid: int, from_pos: Vector3, max_dist: float, hits_air: bool = true, hits_ground: bool = true) -> Entity:
	var team := _team_of(pid)
	if team == -999:
		return null
	var best: Entity = null
	var best_d := INF
	_scratch.clear()
	spatial.query_into(from_pos, max_dist, _scratch)
	for e in _scratch:
		if not e.alive or not e.targetable:
			continue
		if e.owner_id < 0 or e.team == team:
			continue
		if e.is_air:
			if not hits_air:
				continue
		elif not hits_ground:
			continue
		var d := C.dist2d(e.global_position, from_pos) - e.radius
		if d > max_dist or d >= best_d:
			continue
		if not _fog_sees(team, e):
			continue
		best_d = d
		best = e
	_scratch.clear()
	return best


## Inimigos de pid dentro do raio (vivos, targetable, visíveis para a equipe de pid).
func enemies_in_radius(pid: int, pos: Vector3, radius: float) -> Array[Entity]:
	var out: Array[Entity] = []
	var team := _team_of(pid)
	if team == -999:
		return out
	var raw: Array[Entity] = []
	spatial.query_into(pos, radius, raw)
	for e in raw:
		if not e.alive or not e.targetable:
			continue
		if e.owner_id < 0 or e.team == team:
			continue
		if C.dist2d(e.global_position, pos) - e.radius > radius:
			continue
		if _fog_sees(team, e):
			out.append(e)
	return out


## Aliados (mesma equipe, inclui os próprios) dentro do raio.
func allies_in_radius(pid: int, pos: Vector3, radius: float) -> Array[Entity]:
	var out: Array[Entity] = []
	var team := _team_of(pid)
	if team == -999:
		return out
	var raw: Array[Entity] = []
	spatial.query_into(pos, radius, raw)
	for e in raw:
		if not e.alive:
			continue
		if e.owner_id < 0 or e.team != team:
			continue
		if C.dist2d(e.global_position, pos) - e.radius <= radius:
			out.append(e)
	return out


## Visibilidade de uma posição para a equipe do jogador (true se névoa desativada).
func is_visible_to(pid: int, pos: Vector3) -> bool:
	if fog == null or not fog.enabled:
		return true
	var team := _team_of(pid)
	if team == -999:
		return true
	return fog.is_visible_to_team(team, pos)


# ------------------------------------------------------------- spawn

## Cria e registra uma unidade. pos é ajustada para célula livre (terrestres).
## count_stat=false para invocações/hordas (não conta "unidades produzidas").
## temporary > 0 => unidade expira após X segundos (drones, invocações). Unidades temporárias não contam perdas,
## não liberam pop e não ativam a Reciclagem VS ao morrer.
## POPULAÇÃO: spawn_unit NÃO altera pop. Quem reserva pop (Commands.train -> Building ao concluir; unidades iniciais)
## marca a unidade com u.set_meta("pop", n); on_entity_died libera int(e.get_meta("pop", 0)).
## Estruturas recicladas (Commands.recycle) recebem set_meta("recycled", true) antes de die(): sem perdas/alertas.
func spawn_unit(pid: int, unit_id: String, pos: Vector3, facing: float = 0.0, count_stat: bool = true, temporary: float = 0.0) -> Unit:
	var p := get_player(pid)
	var def: Dictionary = {}
	if p != null:
		var udefs: Dictionary = p.faction.get("units", {})
		def = udefs.get(unit_id, {})
	if def.is_empty():
		def = GameDB.find_unit_any(unit_id)
	if def.is_empty():
		push_warning("Game.spawn_unit: unidade desconhecida '%s'" % unit_id)
		return null
	var u := Unit.new()
	u.setup_unit(self, pid, def)
	var spawn_pos := Vector3(pos.x, 0.0, pos.z)
	if not u.is_air:
		spawn_pos = pathfinder.nearest_free(spawn_pos)
		spawn_pos.y = 0.0
	else:
		spawn_pos.y = u.fly_height
	u.position = spawn_pos
	u.rotation.y = facing
	units_root.add_child(u)
	if temporary > 0.0:
		u.temporary_left = temporary
		u.set_meta("temporary", true)
	register_entity(u)
	if count_stat and p != null:
		p.stats["units_built"] = int(p.stats["units_built"]) + 1
	return u


## Cria uma base (BaseHub). is_main=true para a base inicial. site = ExpansionSite (expansões) ou null.
## constructing=true => começa em construção (expansões).
## Assume-se que BaseHub.setup_hub aplica `facing` (rotação/layout dos slots); aqui só posicionamos.
func create_base(pid: int, pos: Vector3, facing: float, is_main: bool, site: ExpansionSite = null, constructing: bool = false) -> BaseHub:
	var p := get_player(pid)
	if p == null:
		return null
	var hub_def: Dictionary = p.faction.get("hub", {})
	var hub := BaseHub.new()
	hub.setup_hub(self, pid, hub_def, is_main, facing, site, constructing)
	hub.position = Vector3(pos.x, 0.0, pos.z)
	buildings_root.add_child(hub)
	register_entity(hub)
	if site != null and is_instance_valid(site) and site.hub != hub:
		site.set_hub(hub)
	p.recompute_income()
	p.recompute_pop_cap()
	return hub


## Cria e registra um prédio num slot (usado por Commands.build; também por cenários/tutorial).
## instant=true => já pronto. Assume-se que setup_building NÃO vincula slot.building; vinculamos aqui se faltar.
func create_building(pid: int, slot: BuildSlot, building_id: String, instant: bool = false) -> Building:
	var p := get_player(pid)
	if p == null or slot == null or not is_instance_valid(slot) or slot.hub == null:
		return null
	var bdefs: Dictionary = p.faction.get("buildings", {})
	var def: Dictionary = bdefs.get(building_id, {})
	if def.is_empty():
		push_warning("Game.create_building: prédio desconhecido '%s'" % building_id)
		return null
	var b := Building.new()
	b.setup_building(self, pid, building_id, def, slot.hub, slot, instant)
	b.position = Vector3(slot.global_position.x, 0.0, slot.global_position.z)
	b.rotation.y = slot.hub.facing
	buildings_root.add_child(b)
	slot.building = b
	register_entity(b)
	p.recompute_income()
	p.recompute_pop_cap()
	return b


func create_turret(pid: int, tslot: TurretSlot, turret_id: String, instant: bool = false) -> Turret:
	var p := get_player(pid)
	if p == null or tslot == null or not is_instance_valid(tslot) or tslot.hub == null:
		return null
	var tdefs: Dictionary = p.faction.get("turrets", {})
	var def: Dictionary = tdefs.get(turret_id, {})
	if def.is_empty():
		push_warning("Game.create_turret: torreta desconhecida '%s'" % turret_id)
		return null
	var t := Turret.new()
	t.setup_turret(self, pid, turret_id, def, tslot.hub, tslot, instant)
	t.position = Vector3(tslot.global_position.x, 0.0, tslot.global_position.z)
	t.rotation.y = tslot.hub.facing
	buildings_root.add_child(t)
	tslot.turret = t
	register_entity(t)
	return t


func spawn_crate(pos: Vector3) -> SupplyCrate:
	var c := SupplyCrate.new()
	var reward: Dictionary = Balance.CRATE_VALUE.duplicate()
	for k in reward.keys():
		reward[k] = int(round(float(reward[k]) * Balance.pace_income()))
	c.setup_crate(self, pos, reward)
	c.position = Vector3(pos.x, 0.0, pos.z)
	neutral_root.add_child(c)
	register_entity(c)
	return c


# ------------------------------------------------------------- notificações

## Envia notificação (EventBus.notify). pid -1 = todos. kind: "info" | "good" | "warn" | "alert".
func notify(pid: int, text: String, kind: String = "info", world_pos: Vector3 = Vector3.INF) -> void:
	EventBus.notify.emit(pid, text, kind, world_pos)


# ------------------------------------------------------------- fim

## Jogador derrotado: alive=false, destrói (com efeito) todas as entidades dele, EventBus.player_defeated, notificações.
func defeat_player(pid: int) -> void:
	var p := get_player(pid)
	if p == null or not p.alive or p.team == C.HORDE_TEAM:
		return
	p.alive = false
	var list: Array[Entity] = entities.duplicate()
	for e in list:
		if not is_instance_valid(e) or not e.alive or e.owner_id != pid:
			continue
		if e.kind == C.Kind.NEUTRAL:
			# pontos de captura do derrotado voltam a ser neutros (não são destruídos)
			e.owner_id = C.NEUTRAL
			e.team = -1
			continue
		e.die(null)
	p.recompute_income()
	p.recompute_pop_cap()
	EventBus.player_defeated.emit(pid)
	notify(-1, "%s foi derrotado" % p.player_name, "warn")


## Encerra a partida: is_over=true, EventBus.match_ended(winning_team, stats), match_over.
## stats = {"duration": float (s), "mode": String, "map": String, "winning_team": int,
##          "players": [{"id", "name", "faction", "commander", "team", "color": Color, "is_ai", "alive", "local": bool,
##                       "stats": PlayerState.stats (cópia)}]}
func end_match(p_winning_team: int) -> void:
	if is_over:
		return
	is_over = true
	winning_team = p_winning_team
	Engine.time_scale = 1.0
	var plist: Array = []
	for p in players:
		plist.append({
			"id": p.id, "name": p.player_name, "faction": p.faction_id, "commander": p.commander_id,
			"team": p.team, "color": p.color, "is_ai": p.is_ai, "alive": p.alive, "local": p.is_local,
			"stats": p.stats.duplicate(true),
		})
	var stats := {
		"duration": elapsed, "mode": MatchConfig.mode_id, "map": MatchConfig.map_id,
		"winning_team": p_winning_team, "players": plist,
	}
	var lp := get_local_player()
	var won := lp != null and p_winning_team >= 0 and lp.team == p_winning_team
	if not MatchConfig.is_test:
		if lp != null and lp.is_local:
			Sfx.play_ui("victory" if won else "defeat")
	EventBus.match_ended.emit(p_winning_team, stats)
	# Se o HUD não escuta match_ended por conta própria, mostramos a tela de fim daqui.
	if hud != null and not MatchConfig.is_test and not _hud_listens_to_match_end():
		hud.show_end_screen(won, p_winning_team, stats)
	match_over.emit(p_winning_team)


func _hud_listens_to_match_end() -> bool:
	for c in EventBus.match_ended.get_connections():
		var cb: Callable = c["callable"]
		if cb.get_object() == hud:
			return true
	return false


## Velocidade de jogo (somente sem humanos múltiplos; 0.5..3.0).
func set_game_speed(speed: float) -> void:
	_game_speed = clampf(speed, 0.5, 3.0)
	Engine.time_scale = _game_speed
