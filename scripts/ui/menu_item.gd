class_name MenuItem
extends Button
## Item do menu principal (v2): só tipografia. No hover/foco o texto acende, desliza para a direita
## e uma barra de destaque cresce à esquerda. Emite `highlighted(descricao)` para o painel de descrição.

signal highlighted(desc: String)

const H := 50
const SLIDE := 20.0

var desc: String = ""
var _label: Label
var _bar: ColorRect
var _tw: Tween
var _lit: bool = false


func _init(caption: String = "", description: String = "") -> void:
	desc = description
	text = ""
	flat = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(380, H)
	size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	_bar = ColorRect.new()
	_bar.color = MenuStyle.ACCENT
	_bar.size = Vector2(3, 24)
	_bar.position = Vector2(0, (H - 24) * 0.5)
	_bar.pivot_offset = Vector2(1.5, 12)
	_bar.scale = Vector2(1, 0)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bar)
	_label = MenuStyle.caps(caption, 24, MenuStyle.INK_DIM, 400, 5)
	_label.position = Vector2(0, 0)
	_label.size = Vector2(380, H)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(_label)


func _ready() -> void:
	mouse_entered.connect(_on_enter)
	focus_entered.connect(_on_enter)
	mouse_exited.connect(_on_exit)
	focus_exited.connect(_on_exit)
	pressed.connect(func() -> void: Sfx.play_ui("ui_click"))


func _on_enter() -> void:
	if _lit:
		return
	_lit = true
	Sfx.play_ui("ui_hover")
	highlighted.emit(desc)
	if not has_focus():
		grab_focus()
	_animate(true)


func _on_exit() -> void:
	if has_focus() or is_hovered():
		return
	_lit = false
	_animate(false)


func _animate(on: bool) -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = MenuStyle.smooth(create_tween().set_parallel(true))
	_tw.tween_property(_label, "position:x", SLIDE if on else 0.0, 0.35)
	_tw.tween_property(_label, "theme_override_colors/font_color", MenuStyle.INK if on else MenuStyle.INK_DIM, 0.25)
	_tw.tween_property(_bar, "scale:y", 1.0 if on else 0.0, 0.3)


## Entrada em cascata (chamada pelo menu com atraso crescente).
func reveal(delay: float) -> void:
	modulate.a = 0.0
	_label.position.x = -24.0
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		var tw := MenuStyle.smooth(create_tween().set_parallel(true))
		tw.tween_property(self, "modulate:a", 1.0, 0.6)
		tw.tween_property(_label, "position:x", SLIDE if _lit else 0.0, 0.8))
