class_name RTSCamera
extends Node3D
## Câmera RTS: pan (WASD/setas/bordas/arrastar com botão do meio), zoom suave (roda), rotação (Q/E),
## inclinação que varia com o zoom, limites do mapa, foco, tremor de tela.
## OWNER: agente input. Cena: res://scenes/core/RTSCamera.tscn
## (RTSCamera (Node3D) > PitchPivot (Node3D) > Camera3D). Funciona com o jogo pausado (process_mode ALWAYS)
## e sem renderização (headless).

const MIN_HEIGHT := 18.0
const MAX_HEIGHT := 80.0
const MIN_PITCH_DEG := 50.0
const MAX_PITCH_DEG := 65.0
const EDGE_MARGIN := 6.0
const ZOOM_STEP := 0.085
const ROTATE_SPEED := 1.7

var camera: Camera3D = null
var pivot: Node3D = null
var bounds: Rect2 = Rect2(-100, -100, 200, 200)
## Desativa entrada (ex.: menus abertos, fim de partida).
var input_enabled: bool = true

var _focus: Vector3 = Vector3.ZERO
var _target_focus: Vector3 = Vector3.ZERO
## 0 = zoom máximo (perto), 1 = mais longe.
var _zoom: float = 0.45
var _zoom_target: float = 0.45
var _yaw: float = 0.0
var _yaw_target: float = 0.0
var _pan_vel: Vector3 = Vector3.ZERO
var _dragging: bool = false
var _shake_time: float = 0.0
var _shake_dur: float = 0.0
var _shake_int: float = 0.0
var _headless: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	pivot = get_node_or_null("PitchPivot") as Node3D
	if pivot == null:
		pivot = Node3D.new()
		pivot.name = "PitchPivot"
		add_child(pivot)
	camera = pivot.get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		camera.fov = 50.0
		camera.far = 400.0
		pivot.add_child(camera)
	camera.current = true
	_focus = Vector3(position.x, 0.0, position.z)
	_target_focus = _focus
	if not EventBus.camera_focus_requested.is_connected(_on_focus_requested):
		EventBus.camera_focus_requested.connect(_on_focus_requested)
	_apply()


func _on_focus_requested(world_pos: Vector3) -> void:
	if world_pos != Vector3.INF:
		focus_on(world_pos)


func set_bounds(rect: Rect2) -> void:
	bounds = rect
	_target_focus = _clamp_focus(_target_focus)
	_focus = _clamp_focus(_focus)
	_apply()


## Centraliza a câmera numa posição do mundo.
func focus_on(world_pos: Vector3, instant: bool = false) -> void:
	if not is_finite(world_pos.x) or not is_finite(world_pos.z):
		return
	_target_focus = _clamp_focus(Vector3(world_pos.x, 0.0, world_pos.z))
	_pan_vel = Vector3.ZERO
	if instant:
		_focus = _target_focus
		_apply()


## Ponto no chão (y=0) sob a posição de tela. Vector3.INF se não houver interseção.
func screen_to_ground(screen_pos: Vector2) -> Vector3:
	if camera == null or not camera.is_inside_tree():
		return Vector3.INF
	var o: Vector3 = camera.project_ray_origin(screen_pos)
	var d: Vector3 = camera.project_ray_normal(screen_pos)
	if d.y > -0.0001:
		return Vector3.INF
	var t: float = -o.y / d.y
	if t < 0.0:
		return Vector3.INF
	return Vector3(o.x + d.x * t, 0.0, o.z + d.z * t)


## 4 cantos (XZ) da área visível no chão — para o retângulo do minimapa.
## Ordem: superior-esquerdo, superior-direito, inferior-direito, inferior-esquerdo.
func get_ground_view_polygon() -> PackedVector2Array:
	var out := PackedVector2Array()
	if camera == null or not camera.is_inside_tree():
		return out
	var size: Vector2 = get_viewport().get_visible_rect().size
	var corners: Array[Vector2] = [Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y)]
	for c in corners:
		var g: Vector3 = screen_to_ground(c)
		if g == Vector3.INF:
			# raio acima do horizonte: projeta ao longe na direção do raio
			var o: Vector3 = camera.project_ray_origin(c)
			var d: Vector3 = camera.project_ray_normal(c)
			var flat := Vector3(d.x, 0.0, d.z)
			flat = flat.normalized() if flat.length() > 0.001 else Vector3.FORWARD
			g = o + flat * 160.0
		var x: float = clampf(g.x, bounds.position.x, bounds.end.x)
		var z: float = clampf(g.z, bounds.position.y, bounds.end.y)
		out.append(Vector2(x, z))
	return out


func shake(intensity: float = 0.5, duration: float = 0.4) -> void:
	if not Settings.screen_shake or _headless or intensity <= 0.0 or duration <= 0.0:
		return
	var cur: float = _shake_int * (_shake_time / _shake_dur) if _shake_dur > 0.0 else 0.0
	_shake_int = minf(maxf(cur, intensity), 1.5)
	_shake_dur = duration
	_shake_time = duration


## Posição atual do foco (centro da tela no chão).
func get_focus() -> Vector3:
	return _focus


## Altura atual da câmera (m).
func get_height() -> float:
	return lerpf(MIN_HEIGHT, MAX_HEIGHT, _zoom)


## Ajusta o zoom (0 perto .. 1 longe) imediatamente, para testes/cenas.
func set_zoom(t: float, instant: bool = true) -> void:
	_zoom_target = clampf(t, 0.0, 1.0)
	if instant:
		_zoom = _zoom_target
		_apply()


func get_zoom() -> float:
	return _zoom


func get_yaw() -> float:
	return _yaw


func set_yaw(a: float, instant: bool = true) -> void:
	_yaw_target = a
	if instant:
		_yaw = a
		_apply()


## Direção "para frente" da câmera projetada no plano XZ (normalizada).
func get_forward_flat() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw))


# ------------------------------------------------------------------ interno

func _clamp_focus(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, bounds.position.x, bounds.end.x), 0.0, clampf(p.z, bounds.position.y, bounds.end.y))


func _pitch() -> float:
	return deg_to_rad(lerpf(MIN_PITCH_DEG, MAX_PITCH_DEG, _zoom))


## Aplica foco/zoom/rotação aos nós.
func _apply() -> void:
	if camera == null or pivot == null:
		return
	position = _focus
	rotation = Vector3(0.0, _yaw, 0.0)
	var pitch := _pitch()
	var height := get_height()
	pivot.transform = Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3.ZERO)
	camera.position = Vector3(0.0, 0.0, height / sin(pitch))


func _process(delta: float) -> void:
	if camera == null:
		return
	var dt: float = minf(delta / maxf(Engine.time_scale, 0.05), 0.1)
	if dt <= 0.0:
		return
	var height := get_height()
	var speed_mult: float = Settings.camera_speed
	# --- pan (teclado + bordas)
	var dir := Vector2.ZERO
	if input_enabled and not _dragging:
		if not Input.is_key_pressed(KEY_CTRL):
			dir += _key_dir()
		dir += _edge_dir()
	var desired := Vector3.ZERO
	if dir.length() > 0.01:
		dir = dir.limit_length(1.0)
		var base_speed: float = 24.0 + height * 1.0
		desired = Vector3(dir.x, 0.0, dir.y).rotated(Vector3.UP, _yaw) * base_speed * speed_mult
	_pan_vel = _pan_vel.lerp(desired, 1.0 - exp(-11.0 * dt))
	if _pan_vel.length_squared() < 0.0004:
		_pan_vel = Vector3.ZERO
	_target_focus = _clamp_focus(_target_focus + _pan_vel * dt)
	# --- rotação
	if input_enabled:
		var rot := 0.0
		if InputMap.has_action("cam_rotate_left") and Input.is_action_pressed("cam_rotate_left"):
			rot -= 1.0
		if InputMap.has_action("cam_rotate_right") and Input.is_action_pressed("cam_rotate_right"):
			rot += 1.0
		_yaw_target += rot * ROTATE_SPEED * dt
	# --- suavização
	var kf: float = 1.0 - exp(-14.0 * dt)
	_focus = _focus.lerp(_target_focus, kf)
	if _focus.distance_squared_to(_target_focus) < 0.0001:
		_focus = _target_focus
	_zoom = lerpf(_zoom, _zoom_target, 1.0 - exp(-10.0 * dt))
	if absf(_zoom - _zoom_target) < 0.0005:
		_zoom = _zoom_target
	_yaw = lerpf(_yaw, _yaw_target, 1.0 - exp(-12.0 * dt))
	if absf(_yaw - _yaw_target) < 0.0005:
		_yaw = _yaw_target
	_apply()
	_update_shake(dt)


func _key_dir() -> Vector2:
	var v := Vector2.ZERO
	if not InputMap.has_action("cam_left"):
		return v
	if Input.is_action_pressed("cam_left"):
		v.x -= 1.0
	if Input.is_action_pressed("cam_right"):
		v.x += 1.0
	if Input.is_action_pressed("cam_forward"):
		v.y -= 1.0
	if Input.is_action_pressed("cam_back"):
		v.y += 1.0
	return v


func _edge_dir() -> Vector2:
	if _headless or not Settings.edge_scroll:
		return Vector2.ZERO
	var win: Window = get_window()
	if win == null or not win.has_focus():
		return Vector2.ZERO
	var size: Vector2 = get_viewport().get_visible_rect().size
	var m: Vector2 = get_viewport().get_mouse_position()
	if m.x < 0.0 or m.y < 0.0 or m.x >= size.x or m.y >= size.y:
		return Vector2.ZERO
	var v := Vector2.ZERO
	if m.x <= EDGE_MARGIN:
		v.x -= 1.0
	elif m.x >= size.x - EDGE_MARGIN - 1.0:
		v.x += 1.0
	if m.y <= EDGE_MARGIN:
		v.y -= 1.0
	elif m.y >= size.y - EDGE_MARGIN - 1.0:
		v.y += 1.0
	return v


func _update_shake(dt: float) -> void:
	if _shake_time > 0.0:
		_shake_time = maxf(_shake_time - dt, 0.0)
		var k: float = _shake_time / maxf(_shake_dur, 0.001)
		var amp: float = _shake_int * k * k * (0.7 + get_height() / 70.0)
		camera.h_offset = randf_range(-1.0, 1.0) * amp
		camera.v_offset = randf_range(-1.0, 1.0) * amp
	elif camera.h_offset != 0.0 or camera.v_offset != 0.0:
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		_dragging = false
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			zoom_step(-1.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0, mb.position)
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event
		var prev: Vector3 = screen_to_ground(mm.position - mm.relative)
		var cur: Vector3 = screen_to_ground(mm.position)
		if prev != Vector3.INF and cur != Vector3.INF:
			var delta: Vector3 = prev - cur
			_target_focus = _clamp_focus(_target_focus + delta)
			_focus = _target_focus
			_pan_vel = Vector3.ZERO
			_apply()


## Passo de zoom (dir < 0 aproxima, > 0 afasta). Ao aproximar, o foco se desloca um pouco para o cursor.
func zoom_step(dir: float, mouse: Vector2 = Vector2(-1, -1)) -> void:
	if dir < 0.0 and mouse.x >= 0.0:
		var g: Vector3 = screen_to_ground(mouse)
		if g != Vector3.INF:
			_target_focus = _clamp_focus(_target_focus + (g - _target_focus) * 0.14)
	_zoom_target = clampf(_zoom_target + dir * ZOOM_STEP, 0.0, 1.0)
