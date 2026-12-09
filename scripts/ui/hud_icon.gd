class_name HudIcon
extends Control
## Ícone vetorial simples desenhado em código (sem assets). OWNER: agente ui-hud.
## kind: supply | energy | pop | lp | infantry | vehicle | aircraft | building | turret | hub | upgrade | power |
##       recycle | lock | research | rally | ability | stop | hold | attackmove | vet | clock | info
## sweep (0..1): fração de recarga restante — escurece um setor circular (estilo "cooldown"). sweep_text: texto central.
## level: número de divisas (kind "vet") ou número do tier (kind "power").

var kind: String = "info"
var tint: Color = Color.WHITE
var sweep: float = 0.0
var sweep_text: String = ""
var level: int = 0
var dim: bool = false


func _init(p_kind: String = "info", p_tint: Color = Color.WHITE, p_size: float = 24.0) -> void:
	kind = p_kind
	tint = p_tint
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_icon(p_kind: String, p_tint: Color) -> void:
	if p_kind == kind and p_tint == tint:
		return
	kind = p_kind
	tint = p_tint
	queue_redraw()


func set_sweep(ratio: float, text: String = "") -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	if is_equal_approx(ratio, sweep) and text == sweep_text:
		return
	sweep = ratio
	sweep_text = text
	queue_redraw()


func set_level(v: int) -> void:
	if v != level:
		level = v
		queue_redraw()


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s < 4.0:
		return
	var o := (size - Vector2(s, s)) * 0.5
	var k := s / 24.0
	var col := tint
	if dim:
		col = Color(col.r * 0.5, col.g * 0.5, col.b * 0.5, col.a * 0.8)
	var dark := Color(0.02, 0.04, 0.07, 0.9)
	var tex := HudIconSet.get_tex(kind)
	if tex != null:
		var pad := s * 0.04
		draw_texture_rect(tex, Rect2(o + Vector2(pad, pad), Vector2(s - pad * 2.0, s - pad * 2.0)), false, col)
		if level > 0 and (kind == "power" or kind == "vet"):
			var fl := ThemeDB.fallback_font
			draw_string(fl, o + Vector2(s * 0.62, s), str(level), HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(9.0, s * 0.34)), col)
	else:
		match kind:
			"supply":
				var hexp := _pts(o, k, [12, 2, 21, 7, 21, 17, 12, 22, 3, 17, 3, 7])
				draw_colored_polygon(hexp, col)
				draw_line(o + Vector2(12, 12) * k, o + Vector2(12, 22) * k, dark, 1.5)
				draw_line(o + Vector2(12, 12) * k, o + Vector2(3, 7) * k, dark, 1.5)
				draw_line(o + Vector2(12, 12) * k, o + Vector2(21, 7) * k, dark, 1.5)
			"energy":
				draw_colored_polygon(_pts(o, k, [14, 1.5, 5, 13.5, 10.5, 13.5, 8.5, 22.5, 19, 9.5, 13, 9.5]), col)
			"pop":
				draw_circle(o + Vector2(12, 7) * k, 4.2 * k, col)
				draw_colored_polygon(_pts(o, k, [4.5, 22, 5.5, 14.5, 9, 12.5, 15, 12.5, 18.5, 14.5, 19.5, 22]), col)
			"infantry":
				draw_circle(o + Vector2(11, 6.5) * k, 3.8 * k, col)
				draw_colored_polygon(_pts(o, k, [4, 22, 5, 14, 8.5, 11.5, 14, 11.5, 17, 14, 18, 22]), col)
				draw_line(o + Vector2(13, 17) * k, o + Vector2(22, 9) * k, col, 2.2 * k)
			"vehicle":
				draw_colored_polygon(_pts(o, k, [2, 14, 22, 14, 21, 20, 3, 20]), col)
				draw_colored_polygon(_pts(o, k, [7, 14, 8.5, 8.5, 16, 8.5, 17.5, 14]), col)
				draw_line(o + Vector2(15, 11) * k, o + Vector2(23, 11) * k, col, 2.2 * k)
				for i in 4:
					draw_circle(o + Vector2(5.5 + 4.3 * float(i), 17) * k, 1.3 * k, dark)
			"aircraft":
				draw_colored_polygon(_pts(o, k, [12, 1.5, 14.5, 12, 22.5, 19, 22.5, 21, 14, 18, 12, 22.5, 10, 18, 1.5, 21, 1.5, 19, 9.5, 12]), col)
			"building":
				draw_colored_polygon(_pts(o, k, [2, 10, 12, 2.5, 22, 10]), col)
				draw_rect(Rect2(o + Vector2(4, 11) * k, Vector2(16, 10.5) * k), col)
				draw_rect(Rect2(o + Vector2(10, 15) * k, Vector2(4, 6.5) * k), dark)
			"turret":
				draw_colored_polygon(_pts(o, k, [4, 21, 6.5, 14.5, 17.5, 14.5, 20, 21]), col)
				draw_circle(o + Vector2(12, 12.5) * k, 5.2 * k, col)
				draw_line(o + Vector2(12, 12.5) * k, o + Vector2(21, 4.5) * k, col, 3.0 * k)
			"hub":
				var hx := _pts(o, k, [12, 1.5, 21.5, 7, 21.5, 17, 12, 22.5, 2.5, 17, 2.5, 7])
				draw_colored_polygon(hx, col)
				draw_circle(o + Vector2(12, 12) * k, 4.5 * k, dark)
				draw_circle(o + Vector2(12, 12) * k, 2.2 * k, col)
			"upgrade":
				draw_colored_polygon(_pts(o, k, [12, 2.5, 21, 12, 17, 12, 12, 7.5, 7, 12, 3, 12]), col)
				draw_colored_polygon(_pts(o, k, [12, 11.5, 21, 21, 17, 21, 12, 16.5, 7, 21, 3, 21]), col)
			"power":
				draw_arc(o + Vector2(12, 12) * k, 9.5 * k, 0.0, TAU, 28, col, 2.0 * k)
				draw_colored_polygon(_pts(o, k, [12, 5, 15.5, 12, 12, 19, 8.5, 12]), col)
			"recycle":
				draw_arc(o + Vector2(12, 12) * k, 8.0 * k, 0.5, TAU - 1.2, 24, col, 2.6 * k)
				draw_colored_polygon(_pts(o, k, [17, 1.5, 22.5, 8.5, 13.5, 9]), col)
			"lock":
				draw_rect(Rect2(o + Vector2(4.5, 11) * k, Vector2(15, 11) * k), col)
				draw_arc(o + Vector2(12, 11) * k, 5.0 * k, PI, TAU, 14, col, 2.4 * k)
				draw_circle(o + Vector2(12, 16) * k, 1.8 * k, dark)
			"research":
				draw_colored_polygon(_pts(o, k, [9, 2, 15, 2, 15, 8.5, 21.5, 20.5, 2.5, 20.5, 9, 8.5]), col)
				draw_line(o + Vector2(7, 2) * k, o + Vector2(17, 2) * k, col, 2.0 * k)
				draw_circle(o + Vector2(12, 16) * k, 1.6 * k, dark)
			"rally":
				draw_line(o + Vector2(6, 22) * k, o + Vector2(6, 3) * k, col, 2.2 * k)
				draw_colored_polygon(_pts(o, k, [6, 3.5, 20, 7.5, 6, 12.5]), col)
			"ability":
				var star: Array = []
				for i in 8:
					var a := -PI * 0.5 + TAU * float(i) / 8.0
					var r := 10.0 if i % 2 == 0 else 4.2
					star.append(12.0 + cos(a) * r)
					star.append(12.0 + sin(a) * r)
				draw_colored_polygon(_pts(o, k, star), col)
			"stop":
				draw_rect(Rect2(o + Vector2(5, 5) * k, Vector2(14, 14) * k), col)
			"hold":
				draw_colored_polygon(_pts(o, k, [12, 2, 21, 5.5, 21, 13, 12, 22, 3, 13, 3, 5.5]), col)
			"attackmove":
				draw_line(o + Vector2(3, 21) * k, o + Vector2(18, 6) * k, col, 2.6 * k)
				draw_colored_polygon(_pts(o, k, [22, 2, 22, 12, 12, 2]), col)
				draw_line(o + Vector2(5, 13) * k, o + Vector2(11, 19) * k, col, 2.4 * k)
			"clock":
				draw_arc(o + Vector2(12, 12) * k, 9.5 * k, 0.0, TAU, 28, col, 2.0 * k)
				draw_line(o + Vector2(12, 12) * k, o + Vector2(12, 6) * k, col, 2.0 * k)
				draw_line(o + Vector2(12, 12) * k, o + Vector2(16.5, 14) * k, col, 2.0 * k)
			"lp":
				var st: Array = []
				for i in 10:
					var a2 := -PI * 0.5 + TAU * float(i) / 10.0
					var r2 := 10.5 if i % 2 == 0 else 4.4
					st.append(12.0 + cos(a2) * r2)
					st.append(12.5 + sin(a2) * r2)
				draw_colored_polygon(_pts(o, k, st), col)
			"vet":
				var n := clampi(level, 1, 3)
				for i in n:
					var y := 17.0 - 6.0 * float(i)
					draw_colored_polygon(_pts(o, k, [3, y, 12, y - 6.0, 21, y, 21, y + 2.6, 12, y - 3.4, 3, y + 2.6]), col)
			_:
				draw_circle(o + Vector2(12, 12) * k, 8.0 * k, col)
	if tex == null and kind == "power" and level > 0:
		var f := ThemeDB.fallback_font
		if f != null:
			draw_string(f, o + Vector2(0, 14.5) * k, str(level), HORIZONTAL_ALIGNMENT_CENTER, s, int(10.0 * k), dark if not dim else col)
	if sweep > 0.001:
		var c := size * 0.5
		var rad := s * 0.74
		var pts := PackedVector2Array([c])
		var steps := maxi(6, int(sweep * 36.0))
		var a0 := -PI * 0.5
		var a1 := a0 + TAU * minf(sweep, 0.9995)
		for i in steps + 1:
			var a3 := a0 + (a1 - a0) * float(i) / float(steps)
			var p := c + Vector2(cos(a3), sin(a3)) * rad
			pts.append(Vector2(clampf(p.x, o.x, o.x + s), clampf(p.y, o.y, o.y + s)))
		draw_colored_polygon(pts, Color(0.0, 0.02, 0.05, 0.72))
	if sweep_text != "":
		var f2 := ThemeDB.fallback_font
		if f2 != null:
			var fs := int(maxf(10.0, s * 0.34))
			draw_string_outline(f2, Vector2(0, size.y * 0.5 + fs * 0.36), sweep_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, 4, Color(0, 0, 0, 0.9))
			draw_string(f2, Vector2(0, size.y * 0.5 + fs * 0.36), sweep_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, Color(1, 1, 1))


static func _pts(o: Vector2, k: float, arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	while i + 1 < arr.size():
		out.append(o + Vector2(float(arr[i]), float(arr[i + 1])) * k)
		i += 2
	return out
