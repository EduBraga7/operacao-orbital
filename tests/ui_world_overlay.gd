extends Node
## Fumaça do WorldOverlay numa partida de teste: roda centenas de frames sem erros.
## Rodar: godot --headless --path . --quit-after 1500 res://tests/ui_world_overlay.tscn

class FakeCtl extends PlayerController:
	func get_targeting_preview() -> Dictionary:
		return {"active": true, "pos": Vector3(5, 0, 5), "radius": 12.0, "color": Color(1, 0.4, 0.2), "line_from": Vector3(-30, 0, 10), "label": "Bombardeio"}


var _fails := 0
var _checks := 0


func _ok(c: bool, what: String) -> void:
	_checks += 1
	if not c:
		_fails += 1
		printerr("FALHOU: ", what)


func _ready() -> void:
	MatchConfig.reset_default()
	MatchConfig.players.clear()
	MatchConfig.map_id = "cratera_kepler"
	MatchConfig.mode_id = "domination"
	MatchConfig.is_test = true
	MatchConfig.spectator = true
	MatchConfig.match_seed = 3
	MatchConfig.add_player("P0", "cet", "", 0, 0, true, "normal", 0)
	MatchConfig.add_player("P1", "cx", "", 1, 1, true, "normal", 1)
	MatchConfig.local_player_id = 0
	var scene: PackedScene = load("res://scenes/core/Game.tscn")
	var g: Game = scene.instantiate()
	add_child(g)
	var guard := 0
	while not g.is_setup_done and guard < 200:
		await get_tree().physics_frame
		guard += 1
	_ok(g.is_setup_done, "partida pronta")
	if not g.is_setup_done:
		get_tree().quit(1)
		return
	# câmera real pode ainda ser stub: cria uma câmera de teste
	var rig: RTSCamera = g.camera_rig
	if rig.camera == null:
		var cam := Camera3D.new()
		rig.add_child(cam)
		rig.camera = cam
	rig.camera.global_position = Vector3(0, 70, 55)
	rig.camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	rig.camera.current = true
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(root)
	var ov := WorldOverlay.new()
	root.add_child(ov)
	ov.setup(g)
	Settings.always_show_healthbars = true
	if g.controller != null:
		var us := g.get_units(0)
		if us.size() > 0:
			g.controller.drag_active = true
			g.controller.drag_rect = Rect2(100, 100, 200, 120)
			# estado de seleção simulado
			g.controller.selected.assign(us)
			us[0].order_move(Vector3(10, 0, 10), false, false)
			us[0].order_move(Vector3(-20, 0, 15), false, true)
	for i in range(400):
		await get_tree().process_frame
		if i == 100:
			var fc := FakeCtl.new()
			add_child(fc)
			fc.selected.assign(g.get_units(0))
			fc.drag_active = true
			fc.drag_rect = Rect2(50, 60, 200, 100)
			g.controller = fc
		if i == 200:
			Settings.always_show_healthbars = false
	_ok(ov.draw_count > 10, "overlay desenhou (%d)" % ov.draw_count)
	g.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	print("ui_world_overlay: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
