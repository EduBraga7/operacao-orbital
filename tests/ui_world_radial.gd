extends Node
## Fumaça do RadialMenu: abrir, hover, selecionar, desabilitada, atualizar sem re-animar, hotkeys, fechar.
## Rodar: godot --headless --path . --quit-after 600 res://tests/ui_world_radial.tscn

var _fails := 0
var _checks := 0
var _selected: Array = []
var _closed := 0


func _ok(c: bool, what: String) -> void:
	_checks += 1
	if not c:
		_fails += 1
		printerr("FALHOU: ", what)


func _opts(n: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var icons := ["infantry", "vehicle", "aircraft", "barracks", "upgrade", "turret", "recycle", "rally", "hub", "power", "supply", "armory", "cet_garage"]
	for i in range(n):
		out.append({"id": "op%d" % i, "label": "Opção número %d longa" % i, "sublabel": "100 S", "enabled": i != 1,
			"payload": i, "tooltip": "Descrição longa da opção.\nSegunda linha com mais texto para quebrar bem.", "reason": "Suprimentos insuficientes" if i == 1 else "",
			"icon": icons[i % icons.size()], "cost": {"sup": 100 + i, "ene": 25 if i % 2 == 0 else 0}, "progress": 0.4 if i == 2 else 0.0})
	return out


func _on_sel(id: String, payload: Variant) -> void:
	_selected.append([id, payload])


func _ready() -> void:
	var scene: PackedScene = load("res://scenes/ui/RadialMenu.tscn")
	_ok(scene != null, "cena carrega")
	var host := Control.new()
	host.size = Vector2(1280, 720)
	add_child(host)
	var m: RadialMenu = scene.instantiate()
	host.add_child(m)
	m.option_selected.connect(_on_sel)
	m.menu_closed.connect(func() -> void: _closed += 1)
	for n in [1, 2, 4, 6, 8, 11]:
		m.open_menu(Vector2(640, 360), "Slot Livre", _opts(n))
		await get_tree().process_frame
		_ok(m.is_open() and m.visible, "abriu n=%d" % n)
		var r := m.get_menu_rect()
		_ok(Rect2(0, 0, 1280, 720).encloses(r), "dentro da tela n=%d %s" % [n, str(r)])
		m.close_menu()
		await get_tree().create_timer(0.2).timeout
		_ok(not m.visible, "oculto após animação n=%d" % n)
	# canto da tela: preso
	m.open_menu(Vector2(2, 2), "Canto", _opts(9))
	await get_tree().process_frame
	_ok(Rect2(0, 0, 1280, 720).encloses(m.get_menu_rect()), "canto preso à tela")
	m.close_menu()
	await get_tree().create_timer(0.2).timeout
	# fluxo principal
	_closed = 0
	m.open_menu(Vector2(640, 360), "Base Central", _opts(6))
	await get_tree().create_timer(0.25).timeout
	_ok(m.mouse_filter == Control.MOUSE_FILTER_PASS, "bloqueia mundo quando aberto")
	var c0 := m.get_menu_rect().get_center()
	m.set_hover_at(c0 + Vector2(0, -112))
	await get_tree().process_frame
	_ok(m._hover == 0, "hover na opção 0 (%d)" % m._hover)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = c0 + Vector2(0, -112)
	m._gui_input(ev)
	_ok(_selected.size() == 1 and _selected[0][0] == "op0" and _selected[0][1] == 0, "emitiu option_selected")
	# desabilitada
	var i1 := m.option_index_at(m._pos + m._centers[1])
	_ok(i1 == 1, "índice 1 localizado")
	m.activate_option(1)
	_ok(_selected.size() == 1 and m.is_open(), "desabilitada não emite e fica aberta")
	# atualizar sem re-animar
	var amt_before := m._amt
	m.open_menu(Vector2(640, 360), "Base Central", _opts(6))
	_ok(m._amt >= amt_before and m.is_open(), "refresh não reinicia animação")
	# hotkey
	var kev := InputEventKey.new()
	kev.pressed = true
	kev.keycode = KEY_3
	m._input(kev)
	_ok(_selected.size() == 2 and _selected[1][0] == "op2", "hotkey 3 -> op2")
	# esc
	var esc := InputEventKey.new()
	esc.pressed = true
	esc.keycode = KEY_ESCAPE
	m._input(esc)
	_ok(not m.is_open() and _closed == 1, "Esc fecha e emite menu_closed")
	await get_tree().create_timer(0.2).timeout
	# clique fora e direito
	m.open_menu(Vector2(640, 360), "Outro", _opts(3))
	await get_tree().create_timer(0.2).timeout
	var out := InputEventMouseButton.new()
	out.button_index = MOUSE_BUTTON_LEFT
	out.pressed = true
	out.position = Vector2(5, 700)
	m._gui_input(out)
	_ok(not m.is_open() and _closed == 2, "clique fora fecha")
	await get_tree().create_timer(0.2).timeout
	m.open_menu(Vector2(300, 300), "Outro", _opts(3))
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	rc.position = Vector2(300, 300)
	m._gui_input(rc)
	_ok(not m.is_open() and _closed == 3, "clique direito fecha")
	await get_tree().create_timer(0.2).timeout
	# pausado: continua animando
	get_tree().paused = true
	m.open_menu(Vector2(640, 360), "Pausa", _opts(5))
	await get_tree().create_timer(0.3).timeout
	_ok(m._amt >= 0.99, "anima com a árvore pausada")
	get_tree().paused = false
	m.close_menu()
	print("ui_world_radial: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
