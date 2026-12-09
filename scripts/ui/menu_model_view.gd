class_name MenuModelView
extends SubViewportContainer
## Visualizador 3D giratório de um modelo (Codex). OWNER: agente ui-menus.

var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _model: Node3D = null
var spin_speed: float = 0.6


func _init() -> void:
	stretch = true
	custom_minimum_size = Vector2(300, 260)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(300, 260)
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.65, 0.8)
	env.ambient_light_energy = 0.9
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.3
	_vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, -150, 0)
	rim.light_energy = 0.7
	rim.light_color = Color(0.5, 0.75, 1.0)
	_vp.add_child(rim)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.fov = 35.0
	_vp.add_child(_cam)
	set_process(true)


func clear_model() -> void:
	if _model != null and is_instance_valid(_model):
		_pivot.remove_child(_model)
		_model.queue_free()
	_model = null


## Exibe `node` (já criado via Models.*), centralizado e enquadrado.
func show_model(node: Node3D) -> void:
	clear_model()
	if node == null:
		return
	_model = node
	_pivot.add_child(node)
	var box := _bounds(node, Transform3D.IDENTITY)
	if box.size == Vector3.ZERO:
		box = AABB(Vector3(-1, 0, -1), Vector3(2, 2, 2))
	var center := box.get_center()
	node.position -= center
	var radius: float = maxf(box.size.length() * 0.5, 0.5)
	var dist: float = radius / sin(deg_to_rad(_cam.fov * 0.5)) * 1.05
	var elev := deg_to_rad(28.0)
	_cam.position = Vector3(0, sin(elev), cos(elev)) * dist
	_cam.look_at_from_position(_cam.position, Vector3.ZERO, Vector3.UP)
	_pivot.rotation = Vector3.ZERO


func _process(delta: float) -> void:
	if _model != null:
		_pivot.rotation.y += delta * spin_speed
	if _vp != null and size.x > 8.0 and size.y > 8.0:
		var s := Vector2i(size)
		if _vp.size != s:
			_vp.size = s


func _bounds(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	var cur := xf
	if n is Node3D:
		cur = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as MeshInstance3D).visible:
		out = cur * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for ch in n.get_children():
		if ch is Node3D and not (ch as Node3D).visible:
			continue
		var sub := _bounds(ch, cur)
		if sub.size == Vector3.ZERO and sub.position == Vector3.ZERO:
			continue
		if first:
			out = sub
			first = false
		else:
			out = out.merge(sub)
	return out
