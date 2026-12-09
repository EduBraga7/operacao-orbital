extends Node3D
## Testes de CapturePoint / SupplyCrate / ExpansionSite (jogo falso mínimo) e construção de todos os mapas.
## Uso: godot --headless --path . --quit-after 900 res://tests/world_nav_world.tscn

var _fails: int = 0
var _capture_events: Array = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		printerr("FALHA: ", msg)
	else:
		print("ok: ", msg)


func _make_game(n_players: int) -> Game:
	var g := Game.new()
	g.spatial = SpatialGrid.new()
	g.pathfinder = Pathfinder.new()
	g.pathfinder.setup(Vector2(200, 200))
	for i in n_players:
		var p := PlayerState.new()
		p.game = g
		p.id = i
		p.team = i
		p.color = C.player_color(i)
		p.faction_id = "cet"
		p.player_name = "J%d" % i
		g.players.append(p)
	return g


func _make_unit(g: Game, pid: int, pos: Vector3, capture: bool, air: bool = false) -> Unit:
	var u := Unit.new()
	u.game = g
	u.owner_id = pid
	u.team = g.players[pid].team
	u.can_capture = capture
	u.is_air = air
	u.kind = C.Kind.UNIT
	u.radius = 1.0
	u.position = pos
	add_child(u)
	g.register_entity(u)
	return u


func _on_capture(point: Entity, old_owner: int, new_owner: int) -> void:
	_capture_events.append([old_owner, new_owner])


func _run(cp: CapturePoint, g: Game, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds:
		g.elapsed += 0.05
		g.spatial.rebuild(g.entities)
		cp.tick(0.05)
		t += 0.05


func _ready() -> void:
	EventBus.capture_changed.connect(_on_capture)
	_test_capture()
	_test_crate()
	_test_site()
	_test_measure()
	_test_maps()
	print("world_nav_world: %d falhas" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _test_capture() -> void:
	var g := _make_game(2)
	var cp := CapturePoint.new()
	cp.setup_point(g, "supply", "Extrator de Suprimentos 1", Vector3(0, 0, 0))
	add_child(cp)
	g.register_entity(cp)
	_check(cp.owner_id == -1 and not cp.targetable and cp.kind == C.Kind.NEUTRAL, "ponto nasce neutro e não atacável")
	_check(cp.get_income().get("sup", 1.0) == 0.0, "renda neutra = 0")
	# 1 esquadrão captura em ~CAPTURE_TIME
	var u1 := _make_unit(g, 0, Vector3(2, 0, 2), true)
	_run(cp, g, Balance.CAPTURE_TIME * 0.5)
	_check(cp.owner_id == -1 and cp.capture_progress > 0.35 and cp.capture_progress < 0.65, "progresso ~50%% após metade do tempo (%.2f)" % cp.capture_progress)
	_check(cp.capturing_team == 0, "capturing_team = 0")
	_run(cp, g, Balance.CAPTURE_TIME * 0.6)
	_check(cp.owner_id == 0, "capturado pelo jogador 0")
	_check(int(g.players[0].stats["points_captured"]) == 1, "stats.points_captured = 1")
	_check(_capture_events.size() == 1 and _capture_events[0] == [-1, 0], "capture_changed emitido (-1 -> 0)")
	_check(cp.vision > 0.0 and cp.team == 0, "ponto capturado dá visão e equipe")
	_check(cp.get_income().get("sup", 0.0) > 0.0, "renda do ponto capturado > 0")
	# Inimigo disputa (infantaria): pausa
	var e1 := _make_unit(g, 1, Vector3(-2, 0, 2), true)
	_run(cp, g, 1.0)
	_check(cp.contested, "contestado com duas equipes")
	_check(cp.capture_progress == 0.0 and cp.owner_id == 0, "contestado não progride")
	# Dono sai: inimigo neutraliza e depois captura
	u1.die()
	g.spatial.rebuild(g.entities)
	_run(cp, g, Balance.CAPTURE_TIME * Balance.CAPTURE_TIME * 0.0 + Balance.CAPTURE_TIME * 0.6 + 1.0)
	_check(cp.owner_id == -1 or cp.owner_id == 1, "neutralizado (ou já capturado) pelo inimigo")
	_run(cp, g, Balance.CAPTURE_TIME + 1.0)
	_check(cp.owner_id == 1, "inimigo capturou após neutralizar")
	_check(_capture_events.size() >= 3, "eventos: captura, neutralização, captura")
	# Mais unidades = mais rápido
	var g2 := _make_game(2)
	var cp2 := CapturePoint.new()
	cp2.setup_point(g2, "energy", "", Vector3(50, 0, 50))
	add_child(cp2)
	g2.register_entity(cp2)
	_check(cp2.point_name == "Nó de Energia", "nome padrão do nó de energia")
	for i in 5:
		_make_unit(g2, 0, Vector3(50 + i, 0, 50), true)
	_run(cp2, g2, Balance.CAPTURE_TIME / 3.0 + 0.6)
	_check(cp2.owner_id == 0, "5 unidades capturam ~3x mais rápido")
	# Veículo (sem can_capture) do inimigo apenas disputa; aeronave não disputa
	var g3 := _make_game(2)
	var cp3 := CapturePoint.new()
	cp3.setup_point(g3, "control", "Alfa", Vector3(0, 0, 0))
	add_child(cp3)
	g3.register_entity(cp3)
	_make_unit(g3, 0, Vector3(1, 0, 0), true)
	_make_unit(g3, 1, Vector3(-3, 0, 0), false)
	_run(cp3, g3, 2.0)
	_check(cp3.contested and cp3.capture_progress == 0.0, "veículo inimigo disputa o ponto")
	var g4 := _make_game(2)
	var cp4 := CapturePoint.new()
	cp4.setup_point(g4, "control", "Beta", Vector3(0, 0, 0))
	add_child(cp4)
	g4.register_entity(cp4)
	_make_unit(g4, 0, Vector3(1, 0, 0), true)
	_make_unit(g4, 1, Vector3(-3, 0, 0), false, true)
	_run(cp4, g4, 2.0)
	_check(not cp4.contested and cp4.capture_progress > 0.0, "aeronave inimiga não disputa")


func _test_crate() -> void:
	var g := _make_game(2)
	var c := SupplyCrate.new()
	c.setup_crate(g, Vector3(10, 0, 10), {"sup": 120, "ene": 30})
	add_child(c)
	g.register_entity(c)
	var before: float = g.players[0].supplies
	g.spatial.rebuild(g.entities)
	c.tick(0.2)
	_check(c.alive, "caixa sem unidade por perto continua viva")
	_make_unit(g, 0, Vector3(11, 0, 10), false)
	g.spatial.rebuild(g.entities)
	c.tick(0.2)
	_check(not c.alive, "caixa coletada")
	_check(absf(g.players[0].supplies - before - 120.0) < 0.01, "jogador recebeu 120 S")
	_check(int(g.players[0].stats["crates"]) == 1, "stats.crates = 1")


func _test_site() -> void:
	var g := _make_game(1)
	var s := ExpansionSite.new()
	s.setup_site(g, 2, Vector3(30, 0, 30), 1.0)
	add_child(s)
	_check(s.is_free() and s.selectable and s.get_pick_radius() == 7.0, "local de expansão livre e selecionável")
	var hub := BaseHub.new()
	add_child(hub)
	s.set_hub(hub)
	_check(not s.is_free() and not s.selectable, "ocupado: não livre/selecionável")
	if s.model != null:
		_check(not s.model.visible, "pad escondido com hub")
	s.set_hub(null)
	_check(s.is_free() and s.selectable, "set_hub(null) libera")
	hub.queue_free()


func _test_measure() -> void:
	var mb := MapBuilder.new()
	var root := Node3D.new()
	var child := Node3D.new()
	child.scale = Vector3(2, 2, 2)
	child.position = Vector3(1, 0, 0)
	root.add_child(child)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4, 2, 6)
	mi.mesh = bm
	mi.position = Vector3(0, 1, 0)
	child.add_child(mi)
	var bb: AABB = mb._measure(root)
	_check(absf(bb.size.x - 8.0) < 0.01 and absf(bb.size.z - 12.0) < 0.01 and absf(bb.size.y - 4.0) < 0.01, "MapBuilder._measure compõe transformações (%s)" % str(bb.size))
	_check(absf(bb.get_center().x - 1.0) < 0.01, "MapBuilder._measure centro")
	root.free()
	mb.free()


func _test_maps() -> void:
	var ids: Array[String] = GameDB.get_map_ids()
	if ids.is_empty():
		print("(sem mapas ainda; teste de mapas ignorado)")
		return
	for mid in ids:
		var def: Dictionary = GameDB.get_map(mid)
		var g := _make_game(1)
		var size: Vector2 = def.get("size", Vector2(240, 240))
		g.pathfinder.setup(size)
		var mb := MapBuilder.new()
		add_child(mb)
		var t0: int = Time.get_ticks_usec()
		mb.build(g, def)
		var dt: float = (Time.get_ticks_usec() - t0) / 1000.0
		print("mapa %s: build %.1f ms, props=%d, borda=%d, bloqueadas=%d" % [mid, dt, mb.props.size(), mb.border_props.size(), g.pathfinder.get_blocked_cell_count()])
		_check(mb.get_ground_material() != null, "%s: material do chão" % mid)
		_check(mb.bounds.size == size, "%s: bounds = size" % mid)
		# Sítios iniciais livres de obstáculos e conectados
		var starts: Array = def.get("start_sites", [])
		var blocked_start: int = 0
		for s in starts:
			var sp: Vector2 = s.get("pos", Vector2.ZERO)
			if g.pathfinder.is_blocked(Vector3(sp.x, 0, sp.y)):
				blocked_start += 1
		_check(blocked_start == 0, "%s: pontos de início livres" % mid)
		if starts.size() >= 2:
			var a: Vector2 = starts[0].get("pos", Vector2.ZERO)
			var b: Vector2 = starts[1].get("pos", Vector2.ZERO)
			var path: PackedVector3Array = g.pathfinder.find_path(Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y))
			var ok_end: bool = not path.is_empty() and C.dist2d(path[path.size() - 1], Vector3(b.x, 0, b.y)) < 3.0
			_check(ok_end, "%s: caminho entre bases existe" % mid)
		# Nenhum recurso/expansão/crate dentro de bloqueio
		var bad: int = 0
		for key in ["resource_nodes", "expansion_sites", "control_points"]:
			for e in def.get(key, []):
				var ep: Vector2 = e.get("pos", Vector2.ZERO)
				if g.pathfinder.is_blocked(Vector3(ep.x, 0, ep.y)):
					bad += 1
		for cpos in def.get("crate_spawns", []):
			var cv: Vector2 = cpos
			if g.pathfinder.is_blocked(Vector3(cv.x, 0, cv.y)):
				bad += 1
		_check(bad == 0, "%s: objetivos fora de obstáculos" % mid)
		# Decoração respeita zonas proibidas
		var viol: int = 0
		for pnode in mb._decor_root.get_children():
			var pp := Vector2(pnode.position.x, pnode.position.z)
			for s in starts:
				if pp.distance_to(s.get("pos", Vector2.ZERO)) < 30.0:
					viol += 1
			for s in def.get("expansion_sites", []):
				if pp.distance_to(s.get("pos", Vector2.ZERO)) < 24.0:
					viol += 1
			for s in def.get("resource_nodes", []):
				if pp.distance_to(s.get("pos", Vector2.ZERO)) < 10.0:
					viol += 1
		_check(viol == 0, "%s: decoração fora das zonas proibidas" % mid)
		# Ambiente
		var we := WorldEnvironment.new()
		var sun := DirectionalLight3D.new()
		add_child(we)
		add_child(sun)
		mb.apply_environment(we, sun)
		_check(we.environment != null and sun.shadow_enabled, "%s: ambiente aplicado" % mid)
		# Rebuild idempotente
		mb.build(g, def)
		mb.queue_free()
		we.queue_free()
		sun.queue_free()
