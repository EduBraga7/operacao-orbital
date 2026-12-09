class_name MenuMapPreview
extends Control
## Prévia esquemática de um mapa (desenhada a partir dos dados). OWNER: agente ui-menus.

var map_def: Dictionary = {}
## Cores por slot de início (índice = start_index); só os `used_slots` primeiros são destacados.
var slot_colors: Array[Color] = []
var used_slots: int = 0
var show_control_points: bool = true


func _init() -> void:
	custom_minimum_size = Vector2(300, 300)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_map(def: Dictionary) -> void:
	map_def = def
	queue_redraw()


func set_slots(colors: Array[Color], used: int) -> void:
	slot_colors = colors
	used_slots = used
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, Color(0.02, 0.035, 0.06, 0.95))
	if map_def.is_empty():
		return
	var msize: Vector2 = map_def.get("size", Vector2(240, 240))
	var side: float = minf(size.x, size.y) - 16.0
	if side <= 10.0:
		return
	var scale_f: float = side / maxf(msize.x, msize.y)
	var origin := size * 0.5
	var biome: String = str(map_def.get("biome", ""))
	var ground: Color = MenuKit.biome_color(biome)
	var map_rect := Rect2(origin - msize * scale_f * 0.5, msize * scale_f)
	draw_rect(map_rect, ground)
	# grade suave
	var step: float = 40.0 * scale_f
	var gcol := Color(1, 1, 1, 0.05)
	var x: float = map_rect.position.x
	while x <= map_rect.end.x + 0.1:
		draw_line(Vector2(x, map_rect.position.y), Vector2(x, map_rect.end.y), gcol, 1.0)
		x += step
	var y: float = map_rect.position.y
	while y <= map_rect.end.y + 0.1:
		draw_line(Vector2(map_rect.position.x, y), Vector2(map_rect.end.x, y), gcol, 1.0)
		y += step
	draw_rect(map_rect, MenuStyle.LINE, false, 1.0)

	# obstáculos
	var obs_col := Color(0.0, 0.0, 0.0, 0.45)
	var obs_edge := Color(0.75, 0.8, 0.85, 0.35)
	for o in map_def.get("obstacles", []):
		var od: Dictionary = o
		var pos: Vector2 = od.get("pos", Vector2.ZERO)
		var p: Vector2 = origin + pos * scale_f
		if od.has("size"):
			var sz: Vector2 = od.get("size", Vector2(10, 4))
			var rot: float = float(od.get("rot", 0.0))
			var ax := Vector2(cos(rot), -sin(rot)) * sz.x * 0.5 * scale_f
			var ay := Vector2(sin(rot), cos(rot)) * sz.y * 0.5 * scale_f
			var pts := PackedVector2Array([p - ax - ay, p + ax - ay, p + ax + ay, p - ax + ay])
			draw_colored_polygon(pts, obs_col)
			pts.append(pts[0])
			draw_polyline(pts, obs_edge, 1.0)
		else:
			var rad: float = maxf(float(od.get("radius", 3.0)) * scale_f, 1.5)
			draw_circle(p, rad, obs_col)
			draw_arc(p, rad, 0.0, TAU, 14, obs_edge, 1.0)

	# caixas
	for cpos in map_def.get("crate_spawns", []):
		var cp: Vector2 = origin + (cpos as Vector2) * scale_f
		draw_rect(Rect2(cp - Vector2(1.5, 1.5), Vector2(3, 3)), Color(1, 1, 1, 0.35))

	# expansões
	for e in map_def.get("expansion_sites", []):
		var ep: Vector2 = origin + (e.get("pos", Vector2.ZERO) as Vector2) * scale_f
		draw_arc(ep, maxf(22.0 * scale_f * 0.5, 5.0), 0.0, TAU, 20, Color(0.9, 0.9, 0.95, 0.8), 1.5)
		draw_circle(ep, 2.0, Color(0.9, 0.9, 0.95, 0.8))

	# recursos
	for n in map_def.get("resource_nodes", []):
		var nd: Dictionary = n
		var np: Vector2 = origin + (nd.get("pos", Vector2.ZERO) as Vector2) * scale_f
		var col: Color = UITheme.SUPPLY if str(nd.get("type", "supply")) == "supply" else UITheme.ENERGY
		var rr := 4.0
		draw_colored_polygon(PackedVector2Array([np + Vector2(0, -rr), np + Vector2(rr, 0), np + Vector2(0, rr), np + Vector2(-rr, 0)]), col)

	# pontos de controle
	if show_control_points:
		var font: Font = ThemeDB.fallback_font
		for c in map_def.get("control_points", []):
			var cd: Dictionary = c
			var cpp: Vector2 = origin + (cd.get("pos", Vector2.ZERO) as Vector2) * scale_f
			draw_arc(cpp, 7.0, 0.0, TAU, 20, Color(1, 1, 1, 0.9), 2.0)
			draw_circle(cpp, 2.5, Color(1, 1, 1, 0.9))
			if font != null:
				var nm: String = str(cd.get("name", ""))
				if nm != "":
					draw_string(font, cpp + Vector2(-8, -10), nm.left(1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.8))

	# bases
	var font2: Font = ThemeDB.fallback_font
	var starts: Array = map_def.get("start_sites", [])
	for i in starts.size():
		var sp: Vector2 = origin + ((starts[i] as Dictionary).get("pos", Vector2.ZERO) as Vector2) * scale_f
		var used: bool = i < used_slots
		var col2: Color = slot_colors[i] if i < slot_colors.size() else C.player_color(i)
		if not used:
			col2 = Color(0.5, 0.55, 0.6, 0.45)
		draw_circle(sp, 28.0 * scale_f, Color(col2.r, col2.g, col2.b, 0.12))
		draw_circle(sp, 8.0, Color(0.0, 0.0, 0.0, 0.6))
		draw_circle(sp, 6.5, col2)
		if font2 != null:
			draw_string(font2, sp + Vector2(-4, 4), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0, 0, 0, 0.9))
