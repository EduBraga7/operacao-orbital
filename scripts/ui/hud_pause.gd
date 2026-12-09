class_name HudPause
extends Control
## Menu de pausa: Continuar, Configurações, Reiniciar, Sair para o menu. OWNER: agente ui-hud.
## process_mode ALWAYS. O HUD cuida de get_tree().paused e do Esc.

signal resume_requested
signal restart_requested
signal quit_requested

var _main: PanelContainer = null
var _settings: Control = null


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_main = PanelContainer.new()
	_main.theme_type_variation = &"PanelAccent"
	_main.custom_minimum_size = Vector2(340, 0)
	center.add_child(_main)
	_build_main()


func _build_main() -> void:
	for c in _main.get_children():
		c.queue_free()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_main.add_child(col)
	var title := Label.new()
	title.text = "PAUSADO"
	title.theme_type_variation = &"LabelTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	col.add_child(HSeparator.new())
	col.add_child(_btn("Continuar", &"ButtonPrimary", func() -> void: resume_requested.emit()))
	col.add_child(_btn("Configurações", &"", _open_settings))
	col.add_child(_btn("Reiniciar partida", &"", func() -> void: restart_requested.emit()))
	col.add_child(_btn("Sair para o menu", &"ButtonDanger", func() -> void: quit_requested.emit()))
	var hint := UITheme.make_label("Esc para continuar", 12, UITheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(hint)


func _btn(text: String, variation: StringName, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	if variation != &"":
		b.theme_type_variation = variation
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_font_size_override("font_size", 17)
	b.pressed.connect(func() -> void:
		Sfx.play_ui("ui_click")
		cb.call()
	)
	return b


func open() -> void:
	_close_settings()
	visible = true
	Sfx.play_ui("ui_open")


func close() -> void:
	_close_settings()
	visible = false


func is_settings_open() -> bool:
	return _settings != null and is_instance_valid(_settings)


func _open_settings() -> void:
	if is_settings_open():
		return
	var panel := SettingsPanel.new()
	_settings = panel
	_main.visible = false
	panel.closed.connect(_on_settings_closed)
	var center := _main.get_parent()
	center.add_child(panel)


func _on_settings_closed() -> void:
	_close_settings()


func _close_settings() -> void:
	if is_settings_open():
		_settings.queue_free()
	_settings = null
	if _main != null:
		_main.visible = true


## Esc dentro do menu: fecha as configurações se abertas; senão pede para continuar.
func handle_escape() -> void:
	if is_settings_open():
		# o SettingsPanel salva ao fechar via 'closed'; aqui só emulamos o fechamento
		Settings.save_settings()
		if _settings.has_signal("closed"):
			_settings.emit_signal("closed")
		else:
			_close_settings()
	else:
		resume_requested.emit()
