extends Node
## Partida de teste: humano (cet) vs IA (cx). Verifica que inimigos distantes ficam ocultos e aparecem ao
## aproximar uma unidade, textura/shader da névoa, props, minimapa (conversões, pings, entrada).
## Rodar: godot --headless --path . --quit-after 3000 res://tests/fog_minimap_match.tscn

const SCENE := "res://scenes/core/Game.tscn"

var _fails: int = 0
var _checks: int = 0


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.mode_id = "annihilation"
	MatchConfig.is_test = true
	MatchConfig.spectator = false
	MatchConfig.fog_enabled = true
	MatchConfig.match_seed = 11
	MatchConfig.add_player("Humano", "cet", "", 0, 0, false, "normal", 0)
	MatchConfig.add_player("IA", "cx", "", 1, 1, true, "passivo", 1)
	MatchConfig.local_player_id = 0
	var scene: PackedScene = load(SCENE)
	var g: Game = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 200:
		await get_tree().physics_frame
		guard += 1
	_ok(g.is_setup_done, "partida iniciou")
	await _frames(30)
	await _run(g)
	g.queue_free()
	await get_tree().process_frame
	print("fog_minimap_match: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _run(g: Game) -> void:
	var fog: FogOfWar = g.fog
	_ok(fog.enabled and fog.local_team == 0, "névoa ativa, equipe local 0")
	_ok(fog.get_local_fog_image() != null and fog.get_local_fog_texture() != null, "imagem/textura locais existem")
	var mat: ShaderMaterial = g.map.get_ground_material()
	if mat != null:
		_ok(bool(mat.get_shader_parameter("fog_enabled")), "uniform fog_enabled")
		_ok(mat.get_shader_parameter("fog_texture") != null, "uniform fog_texture")
	var my_hub := g.get_main_hub(0)
	var en_hub := g.get_main_hub(1)
	_ok(my_hub != null and en_hub != null, "bases existem")
	_ok(my_hub.visible_to_local and my_hub.visible, "base própria visível")
	_ok(not en_hub.visible_to_local and not en_hub.visible, "base inimiga oculta")
	var en_units := g.get_units(1)
	_ok(not en_units.is_empty(), "inimigo tem unidades")
	for u in en_units:
		_ok(not u.visible_to_local and not u.visible, "unidade inimiga distante oculta")
		_ok(not fog.is_entity_visible_to_team(0, u), "consulta: inimigo oculto para equipe 0")
		_ok(fog.is_entity_visible_to_team(1, u), "consulta: aliado sempre visível")
	_ok(fog.is_visible_to_team(0, my_hub.global_position), "posição da base própria visível")
	_ok(not fog.is_visible_to_team(0, en_hub.global_position), "posição da base inimiga não visível")
	_ok(not fog.is_explored_by_team(0, en_hub.global_position), "base inimiga inexplorada")
	_ok(fog.is_visible_to_team(1, en_hub.global_position), "equipe 1 vê sua base")
	# imagem: base própria = 255, base inimiga = 0
	var img := fog.get_local_fog_image()
	var mc := fog.get_grid_cell(my_hub.global_position)
	var ec := fog.get_grid_cell(en_hub.global_position)
	_ok(img.get_pixel(mc.x, mc.y).r > 0.9, "imagem: base própria 255")
	_ok(img.get_pixel(ec.x, ec.y).r < 0.05, "imagem: base inimiga 0")
	# props em células inexploradas ocultos
	var hidden := 0
	var shown := 0
	for n in g.map.props:
		if is_instance_valid(n):
			if n.visible:
				shown += 1
			else:
				hidden += 1
	print("fog_minimap_match: props ocultos=%d visíveis=%d" % [hidden, shown])
	_ok(hidden > 0 or g.map.props.is_empty(), "props em áreas inexploradas ocultos")

	# minimapa
	var mm := Minimap.new()
	mm.custom_minimum_size = Vector2(230, 230)
	mm.size = Vector2(230, 230)
	add_child(mm)
	mm.setup(g)
	var w := Vector3(20, 0, -35)
	_ok(mm.minimap_to_world(mm.world_to_minimap(w)).distance_to(w) < 0.01, "minimapa: ida e volta")
	_ok(mm.world_to_minimap(Vector3(0, 0, -50)).y < mm.world_to_minimap(Vector3(0, 0, 50)).y, "minimapa: norte para cima")
	EventBus.minimap_ping.emit(Vector3(10, 0, 10), Color.RED)
	await get_tree().process_frame
	await get_tree().process_frame
	_ok(mm._pings.size() == 1, "ping registrado")
	_ok(mm._struct_rects.size() >= 1, "estruturas próprias no minimapa")
	var enemy_structs := 0
	for s in mm._struct_rects:
		var sp: Vector2 = s["p"]
		if sp.distance_to(mm.world_to_minimap(en_hub.global_position)) < 3.0:
			enemy_structs += 1
	_ok(enemy_structs == 0, "base inimiga fora do minimapa enquanto oculta")
	# clique esquerdo move a câmera
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = mm.world_to_minimap(Vector3(30, 0, 30))
	mm._gui_input(ev)
	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	mm._gui_input(ev)
	# clique direito sem seleção não quebra
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	rc.position = Vector2(100, 100)
	mm._gui_input(rc)

	# aproxima uma unidade própria da base inimiga
	var mine := g.get_units(0)
	_ok(not mine.is_empty(), "humano tem unidades")
	var scout: Unit = mine[0]
	var dir := (en_hub.global_position - scout.global_position)
	dir.y = 0.0
	var target := en_hub.global_position - dir.normalized() * 60.0
	scout.global_position = Vector3(target.x, 0.0, target.z)
	await _frames(20)
	_ok(not en_hub.visible_to_local, "base inimiga ainda oculta a 60 m")
	for u in en_units:
		if is_instance_valid(u):
			_ok(not u.visible_to_local, "unidade inimiga oculta a 60 m da base")
	var near := en_hub.global_position - dir.normalized() * 22.0
	scout.global_position = Vector3(near.x, 0.0, near.z)
	await _frames(20)
	_ok(en_hub.visible_to_local and en_hub.visible, "base inimiga vista ao aproximar")
	_ok(en_hub.seen_by_local, "seen_by_local marcado")
	_ok(fog.is_explored_by_team(0, en_hub.global_position), "explorado ao aproximar")
	var any_unit_seen := false
	for u in en_units:
		if is_instance_valid(u) and u.visible_to_local and u.visible:
			any_unit_seen = true
	_ok(any_unit_seen, "alguma unidade inimiga vista ao aproximar")
	# afasta: estrutura lembrada, unidades somem
	scout.global_position = Vector3(my_hub.global_position.x, 0.0, my_hub.global_position.z)
	for u in mine:
		if is_instance_valid(u):
			u.global_position = my_hub.global_position
	await _frames(20)
	_ok(en_hub.visible_to_local and en_hub.visible, "base inimiga continua lembrada")
	_ok(not fog.is_visible_to_team(0, en_hub.global_position), "mas não está visível agora")
	for u in en_units:
		if is_instance_valid(u):
			_ok(not u.visible_to_local, "unidade inimiga some ao afastar")
	# reveal temporário
	fog.reveal(0, en_hub.global_position, 20.0, 1.0)
	await _frames(5)
	_ok(fog.is_visible_to_team(0, en_hub.global_position), "reveal mostra a base")
	await _frames(90)
	_ok(not fog.is_visible_to_team(0, en_hub.global_position), "reveal expirou")
	# desativar: tudo visível
	fog.enabled = false
	await _frames(30)
	_ok(g.is_visible_to(0, en_hub.global_position), "Game.is_visible_to com névoa desligada")
	mm.queue_free()
