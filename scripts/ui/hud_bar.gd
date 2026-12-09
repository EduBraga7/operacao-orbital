class_name HudBar
extends Control
## Barra fina desenhada em código: vida (cor por fração) + escudo opcional + texto opcional. OWNER: agente ui-hud.
## Também serve como barra de progresso genérica (set_progress).

var value: float = 1.0
var shield_value: float = -1.0
var fill_color: Color = Color(-1, 0, 0)
var text: String = ""
var back_color: Color = Color(0.0, 0.0, 0.0, 0.45)
var border_color: Color = Color(1.0, 1.0, 1.0, 0.0)
var font_size: int = 11


func _init(min_size: Vector2 = Vector2(80, 8)) -> void:
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## ratio 0..1 de vida; shield_ratio < 0 oculta o escudo.
func set_values(ratio: float, shield_ratio: float = -1.0, p_text: String = "") -> void:
	ratio = clampf(ratio, 0.0, 1.0)
	if is_equal_approx(ratio, value) and is_equal_approx(shield_ratio, shield_value) and p_text == text:
		return
	value = ratio
	shield_value = shield_ratio
	text = p_text
	queue_redraw()


## Barra de progresso com cor fixa.
func set_progress(ratio: float, color: Color, p_text: String = "") -> void:
	fill_color = color
	set_values(ratio, -1.0, p_text)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, back_color)
	var inner := r.grow(-1.0)
	if inner.size.x < 1.0 or inner.size.y < 1.0:
		return
	var col := fill_color if fill_color.r >= 0.0 else UITheme.hp_color(value)
	var has_sh := shield_value >= 0.0
	var h_hp := inner.size.y
	if has_sh:
		h_hp = maxf(1.0, floor(inner.size.y * 0.62))
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * value, h_hp)), col)
	if has_sh:
		var sy := inner.position.y + h_hp
		draw_rect(Rect2(Vector2(inner.position.x, sy), Vector2(inner.size.x * shield_value, inner.size.y - h_hp)), Color(0.4, 0.85, 1.0))
	draw_rect(r, border_color, false, 1.0)
	if text != "" and size.y >= 13.0:
		var f := ThemeDB.fallback_font
		if f != null:
			var y := size.y * 0.5 + font_size * 0.36
			draw_string_outline(f, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, 3, Color(0, 0, 0, 0.9))
			draw_string(f, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color(1, 1, 1, 0.95))
