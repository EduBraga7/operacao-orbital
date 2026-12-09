class_name Minimap
extends Control
## Minimapa (canto inferior esquerdo do HUD). OWNER: agente fog-minimap.
## O HUD cria com Minimap.new(), define tamanho (~230x230) e chama setup(game).
## Desenha: terreno do bioma (cor base), obstáculos, névoa (fog.get_local_fog_image), pontos de captura
## (cor do dono), locais de expansão, estruturas e unidades (cor do jogador; inimigos só se visíveis),
## polígono da câmera (camera_rig.get_ground_view_polygon), pings (EventBus.minimap_ping) piscando.
## Clique esq: move a câmera; arrastar: move continuamente; clique dir: ordena mover a seleção
## (Ctrl = ataque em marcha, Shift = enfileira). Norte para cima (-Z do mundo = topo).

const BAKE_SIZE := 256
const SNAPSHOT_INTERVAL := 0.1
const PING_LIFE := 2.4
const MAX_PINGS := 12
const MARGIN := 3.0
const FOG_SHADER_CODE := """
shader_type canvas_item;
uniform vec4 unexplored_color : source_color = vec4(0.01, 0.015, 0.03, 0.94);
uniform vec4 explored_color : source_color = vec4(0.01, 0.02, 0.04, 0.50);
void fragment() {
	float f = texture(TEXTURE, UV).r;
	float expl = smoothstep(0.12, 0.36, f);
	float vis = smoothstep(0.62, 0.95, f);
	vec4 c = mix(unexplored_color, explored_color, expl);
	c.a *= (1.0 - vis);
	COLOR = c;
}
"""

var game: Game = null

var _rect: Rect2 = Rect2(0, 0, 10, 10)
var _map_min: Vector2 = Vector2(-100, -100)
var _map_size: Vector2 = Vector2(200, 200)
var _bg_tex: ImageTexture = null
var _fog_rect: TextureRect = null
var _overlay: Control = null
var _snap_t: float = 999.0
var _dragging: bool = false
var _pings: Array[Dictionary] = []
var _time: float = 0.0
var _font: Font = null

# --- snapshot dinâmico (10 Hz)
var _pts_diamonds: Array[Dictionary] = []
var _sites_pts: PackedVector2Array = PackedVector2Array()
var _struct_rects: Array[Dictionary] = []
var _unit_pts: PackedVector2Array = PackedVector2Array()
var _unit_cols: PackedColorArray = PackedColorArray()
var _unit_sel: PackedByteArray = PackedByteArray()
var _air_pts: PackedVector2Array = PackedVector2Array()
var _air_cols: PackedColorArray = PackedColorArray()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	focus_mode = Control.FOCUS_NONE


func setup(p_game: Game) -> void:
	game = p_game
	if custom_minimum_size == Vector2.ZERO and size.x < 8.0:
		custom_minimum_size = Vector2(230, 230)
		size = custom_minimum_size
	_font = ThemeDB.fallback_font
	if game != null and game.map != null:
		var b: Rect2 = game.map.bounds
		_map_min = b.position
		_map_size = b.size
		if game.fog != null and game.fog.width > 0:
			_map_min = game.fog.get_map_min()
			_map_size = game.fog.get_map_size()
	if _map_size.x < 1.0 or _map_size.y < 1.0:
		_map_size = Vector2(200, 200)
		_map_min = -_map_size * 0.5
	_build_children()
	_update_rect()
	_bake_background()
	if not EventBus.minimap_ping.is_connected(_on_ping):
		EventBus.minimap_ping.connect(_on_ping)
	_snap_t = 999.0
	set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_rect()


## Mundo (XZ) -> pixel local do minimapa. Norte (-Z) para cima.
func world_to_minimap(pos: Vector3) -> Vector2:
	var nx := (pos.x - _map_min.x) / _map_size.x
	var ny := (pos.z - _map_min.y) / _map_size.y
	return _rect.position + Vector2(nx * _rect.size.x, ny * _rect.size.y)


func minimap_to_world(p: Vector2) -> Vector3:
	var nx := (p.x - _rect.position.x) / maxf(_rect.size.x, 1.0)
	var ny := (p.y - _rect.position.y) / maxf(_rect.size.y, 1.0)
	return Vector3(_map_min.x + nx * _map_size.x, 0.0, _map_min.y + ny * _map_size.y)


## Mesmo que world_to_minimap, mas limitado ao retângulo do mapa.
func _clamped(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, _rect.position.x, _rect.end.x), clampf(p.y, _rect.position.y, _rect.end.y))


func get_map_rect() -> Rect2:
	return _rect


# ------------------------------------------------------------------ construção

func _build_children() -> void:
	if _fog_rect == null:
		_fog_rect = TextureRect.new()
		_fog_rect.name = "Fog"
		_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_fog_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_fog_rect.stretch_mode = TextureRect.STRETCH_SCALE
		_fog_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var sh := Shader.new()
		sh.code = FOG_SHADER_CODE
		var mat := ShaderMaterial.new()
		mat.shader = sh
		_fog_rect.material = mat
		_fog_rect.visible = false
		add_child(_fog_rect)
	if _overlay == null:
		_overlay = Control.new()
		_overlay.name = "Overlay"
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay.draw.connect(_draw_overlay)
		add_child(_overlay)


func _update_rect() -> void:
	var avail := Rect2(Vector2(MARGIN, MARGIN), size - Vector2(MARGIN, MARGIN) * 2.0)
	if avail.size.x < 4.0 or avail.size.y < 4.0:
		avail = Rect2(Vector2.ZERO, Vector2(maxf(size.x, 4.0), maxf(size.y, 4.0)))
	var aspect: float = _map_size.x / maxf(_map_size.y, 1.0)
	var w := avail.size.x
	var h := w / aspect
	if h > avail.size.y:
		h = avail.size.y
		w = h * aspect
	_rect = Rect2(avail.position + (avail.size - Vector2(w, h)) * 0.5, Vector2(w, h))
	if _fog_rect != null:
		_fog_rect.position = _rect.position
		_fog_rect.size = _rect.size
	queue_redraw()
	if _overlay != null:
		_overlay.queue_redraw()


# ------------------------------------------------------------------ fundo estático

func _bake_background() -> void:
	var aspect: float = _map_size.x / maxf(_map_size.y, 1.0)
	var iw := BAKE_SIZE
	var ih := BAKE_SIZE
	if aspect >= 1.0:
		ih = maxi(16, int(round(BAKE_SIZE / aspect)))
	else:
		iw = maxi(16, int(round(BAKE_SIZE * aspect)))
	var biome := "desert"
	var obstacles: Array = []
	if game != null and game.map != null:
		biome = game.map.biome
		obstacles = game.map.obstacles
	var pal: Dictionary = MapBuilder.BIOMES.get(biome, MapBuilder.BIOMES["desert"])
	var col_a: Color = pal["a"]
	var col_b: Color = pal["b"]
	var col_c: Color = pal["c"]
	var base_seed := 1
	if game != null:
		base_seed = int(game.map_def.get("seed", 1))
	var noise := FastNoiseLite.new()
	noise.seed = base_seed
	noise.frequency = 0.035
	noise.fractal_octaves = 3
	var img := Image.create(iw, ih, false, Image.FORMAT_RGBA8)
	var k_x := _map_size.x / float(iw)
	var k_y := _map_size.y / float(ih)
	for y in ih:
		for x in iw:
			var n: float = noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var c: Color = col_a.lerp(col_b, clampf(n * 1.6 - 0.2, 0.0, 1.0))
			c = c.lerp(col_c, clampf((n - 0.62) * 2.0, 0.0, 0.5))
			c = c.darkened(0.12)
			c.a = 1.0
			img.set_pixel(x, y, c)
	# obstáculos
	var obs_col: Color = col_a.darkened(0.62).lerp(Color(0.1, 0.1, 0.12), 0.3)
	var obs_edge: Color = col_c.lightened(0.15)
	for o in obstacles:
		var od: Dictionary = o
		var p2: Vector2 = od.get("pos", Vector2.ZERO)
		var px: float = (p2.x - _map_min.x) / k_x
		var py: float = (p2.y - _map_min.y) / k_y
		if od.has("size"):
			var sz: Vector2 = od["size"]
			var rot: float = float(od.get("rot", 0.0))
			var ext: float = maxf(sz.x, sz.y) * 0.5 + 2.0
			var cs := cos(rot)
			var sn := sin(rot)
			for y in range(maxi(0, int(py - ext / k_y) - 1), mini(ih, int(py + ext / k_y) + 2)):
				for x in range(maxi(0, int(px - ext / k_x) - 1), mini(iw, int(px + ext / k_x) + 2)):
					var dx: float = (float(x) + 0.5) * k_x + _map_min.x - p2.x
					var dz: float = (float(y) + 0.5) * k_y + _map_min.y - p2.y
					# rotação do nó em Y por rot: local = R(-rot) * delta
					var lx: float = dx * cs - dz * sn
					var lz: float = dx * sn + dz * cs
					var ax: float = absf(lx) - sz.x * 0.5
					var az: float = absf(lz) - sz.y * 0.5
					if ax <= 0.0 and az <= 0.0:
						img.set_pixel(x, y, obs_edge if (ax > -1.0 or az > -0.8) else obs_col)
		else:
			var r: float = float(od.get("radius", 4.0))
			for y in range(maxi(0, int(py - r / k_y) - 1), mini(ih, int(py + r / k_y) + 2)):
				for x in range(maxi(0, int(px - r / k_x) - 1), mini(iw, int(px + r / k_x) + 2)):
					var dx2: float = (float(x) + 0.5) * k_x + _map_min.x - p2.x
					var dz2: float = (float(y) + 0.5) * k_y + _map_min.y - p2.y
					var d: float = sqrt(dx2 * dx2 + dz2 * dz2)
					if d <= r:
						img.set_pixel(x, y, obs_edge if d > r - 1.0 else obs_col)
	_bg_tex = ImageTexture.create_from_image(img)
	queue_redraw()


# ------------------------------------------------------------------ desenho base

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UITheme.BG, true)
	if _bg_tex != null:
		draw_texture_rect(_bg_tex, _rect, false)


func _draw_overlay() -> void:
	var o := _overlay
	# pontos de captura
	for d in _pts_diamonds:
		var p: Vector2 = d["p"]
		var s: float = d["s"]
		var col: Color = d["col"]
		var pts := PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)])
		o.draw_colored_polygon(pts, col)
		var outline: Color = d["outline"]
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		o.draw_polyline(closed, outline, 1.2)
		var label: String = d["label"]
		if label != "" and _font != null:
			o.draw_string(_font, p + Vector2(s + 2.0, 4.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.95))
	# locais de expansão livres
	for p in _sites_pts:
		o.draw_arc(p, 4.0, 0.0, TAU, 16, Color(0.85, 0.92, 1.0, 0.85), 1.3)
	# estruturas
	for s in _struct_rects:
		var p2: Vector2 = s["p"]
		var h: float = s["s"]
		var r := Rect2(p2 - Vector2(h, h), Vector2(h, h) * 2.0)
		o.draw_rect(r, s["col"], true)
		o.draw_rect(r, Color(0, 0, 0, 0.75), false, 1.0)
	# unidades terrestres
	for i in _unit_pts.size():
		var up: Vector2 = _unit_pts[i]
		if _unit_sel[i] != 0:
			o.draw_circle(up, 3.2, Color(1, 1, 1, 0.9))
		o.draw_circle(up, 2.0, _unit_cols[i])
	# aeronaves: triângulos pequenos
	for i in _air_pts.size():
		var ap: Vector2 = _air_pts[i]
		o.draw_colored_polygon(PackedVector2Array([ap + Vector2(0, -3.4), ap + Vector2(3.0, 2.4), ap + Vector2(-3.0, 2.4)]), _air_cols[i])
	# pings
	for pg in _pings:
		var age: float = float(pg["t"])
		var pcol: Color = pg["col"]
		var pp: Vector2 = world_to_minimap(pg["pos"])
		pp = _clamped(pp)
		var k: float = age / PING_LIFE
		var blink: float = 1.0 if int(age * 5.0) % 2 == 0 else 0.55
		for ring in 2:
			var kk: float = fmod(k * 2.0 + float(ring) * 0.5, 1.0)
			var rad: float = 3.0 + kk * 15.0
			var a: float = (1.0 - kk) * (1.0 - k * 0.5) * blink
			o.draw_arc(pp, rad, 0.0, TAU, 24, Color(pcol.r, pcol.g, pcol.b, a), 2.0)
		o.draw_circle(pp, 2.5, Color(pcol.r, pcol.g, pcol.b, blink))
	# polígono da câmera
	if game != null and game.camera_rig != null:
		var poly: PackedVector2Array = game.camera_rig.get_ground_view_polygon()
		if poly.size() >= 3:
			var mp := PackedVector2Array()
			for v in poly:
				mp.append(_clamped(world_to_minimap(Vector3(v.x, 0.0, v.y))))
			mp.append(mp[0])
			o.draw_polyline(mp, Color(0, 0, 0, 0.6), 3.0)
			o.draw_polyline(mp, Color(1, 1, 1, 0.95), 1.4)
	# moldura
	o.draw_rect(_rect, UITheme.BORDER, false, 1.0)
	o.draw_rect(Rect2(Vector2(0.5, 0.5), size - Vector2(1, 1)), UITheme.BORDER, false, 1.5)
	var cl := 9.0
	var ac: Color = UITheme.ACCENT
	for corner in [Vector2(0, 0), Vector2(size.x, 0), Vector2(0, size.y), Vector2(size.x, size.y)]:
		var sx: float = -1.0 if corner.x > 0.0 else 1.0
		var sy: float = -1.0 if corner.y > 0.0 else 1.0
		o.draw_line(corner + Vector2(sx, sy), corner + Vector2(sx * cl, sy), ac, 2.0)
		o.draw_line(corner + Vector2(sx, sy), corner + Vector2(sx, sy * cl), ac, 2.0)


# ------------------------------------------------------------------ atualização

func _process(delta: float) -> void:
	if game == null:
		return
	_time += delta
	var i := _pings.size() - 1
	while i >= 0:
		_pings[i]["t"] = float(_pings[i]["t"]) + delta
		if float(_pings[i]["t"]) >= PING_LIFE:
			_pings.remove_at(i)
		i -= 1
	_snap_t += delta
	if _snap_t >= SNAPSHOT_INTERVAL:
		_snap_t = 0.0
		_snapshot()
	if is_visible_in_tree() and _overlay != null:
		_overlay.queue_redraw()


func _on_ping(world_pos: Vector3, color: Color) -> void:
	if _pings.size() >= MAX_PINGS:
		_pings.remove_at(0)
	_pings.append({"pos": world_pos, "col": color, "t": 0.0})


func _player_color(pid: int) -> Color:
	if game == null:
		return Color.WHITE
	var p: PlayerState = game.get_player(pid)
	if p == null:
		return Color(0.7, 0.7, 0.72)
	return p.color


func _snapshot() -> void:
	# névoa
	if _fog_rect != null and game.fog != null:
		var tex: Texture2D = game.fog.get_local_fog_texture()
		if tex != null and game.fog.enabled:
			if _fog_rect.texture != tex:
				_fog_rect.texture = tex
			_fog_rect.visible = true
		else:
			_fog_rect.visible = false
	var fog_on: bool = game.fog != null and game.fog.enabled and game.fog.local_team >= 0
	_pts_diamonds.clear()
	for cp in game.get_capture_points():
		if not is_instance_valid(cp) or not cp.alive:
			continue
		if fog_on and not cp.visible_to_local:
			continue
		var p: Vector2 = world_to_minimap(cp.global_position)
		var is_ctrl: bool = cp.point_type == "control"
		var s: float = 6.0 if is_ctrl else 4.5
		var outline := Color(0.2, 0.2, 0.22, 0.9)
		var col: Color
		if cp.owner_id >= 0:
			col = _player_color(cp.owner_id)
			outline = Color(1, 1, 1, 0.85)
		else:
			col = Color(0.62, 0.64, 0.68)
			match cp.point_type:
				"supply":
					outline = UITheme.SUPPLY
				"energy":
					outline = UITheme.ENERGY
				_:
					outline = Color(1, 1, 1, 0.9)
		var label := ""
		if is_ctrl and cp.point_name != "":
			label = cp.point_name.substr(0, 1).to_upper()
		_pts_diamonds.append({"p": p, "s": s, "col": col, "outline": outline, "label": label})
	_sites_pts.clear()
	for st in game.get_expansion_sites():
		if not is_instance_valid(st) or not st.alive or not st.is_free():
			continue
		if fog_on and not st.visible_to_local:
			continue
		_sites_pts.append(world_to_minimap(st.global_position))
	_struct_rects.clear()
	for e in game.get_structures():
		if not is_instance_valid(e) or not e.alive:
			continue
		if fog_on and not e.visible_to_local:
			continue
		var sz := 2.5
		if e.kind == C.Kind.HUB:
			sz = 4.2 if (e is BaseHub and (e as BaseHub).is_main) else 3.4
		elif e.kind == C.Kind.TURRET:
			sz = 1.8
		_struct_rects.append({"p": world_to_minimap(e.global_position), "s": sz, "col": _player_color(e.owner_id)})
	_unit_pts.clear()
	_unit_cols.clear()
	_unit_sel.clear()
	_air_pts.clear()
	_air_cols.clear()
	for u in game.get_units():
		if not is_instance_valid(u) or not u.alive:
			continue
		if fog_on and not u.visible_to_local:
			continue
		var c: Color = _player_color(u.owner_id)
		var up: Vector2 = world_to_minimap(u.global_position)
		if u.is_air or u.uclass == C.UClass.AIRCRAFT:
			_air_pts.append(up)
			_air_cols.append(c)
		else:
			_unit_pts.append(up)
			_unit_cols.append(c)
			_unit_sel.append(1 if u.selected else 0)


# ------------------------------------------------------------------ entrada

func _can_command() -> bool:
	if game == null or game.controller == null or game.is_over:
		return false
	var lp: PlayerState = game.get_local_player()
	return lp != null and lp.is_local and not lp.is_ai and lp.alive


func _focus_at(p: Vector2, instant: bool) -> void:
	if game == null or game.camera_rig == null:
		return
	var w := minimap_to_world(_clamped(p))
	game.camera_rig.focus_on(w, instant)


func _gui_input(event: InputEvent) -> void:
	if game == null:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_focus_at(mb.position, false)
			else:
				_dragging = false
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			if _can_command() and _rect.grow(2.0).has_point(mb.position):
				var units: Array[Unit] = game.controller.get_selected_units()
				if not units.is_empty():
					var w := minimap_to_world(_clamped(mb.position))
					Commands.move(game, units, w, mb.ctrl_pressed, mb.shift_pressed)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _dragging and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_focus_at(mm.position, true)
			accept_event()
		elif _dragging:
			_dragging = false


func _exit_tree() -> void:
	if EventBus != null and EventBus.minimap_ping.is_connected(_on_ping):
		EventBus.minimap_ping.disconnect(_on_ping)
