class_name SettingsPanel
extends PanelContainer
## Painel de configurações reutilizável (menu principal e menu de pausa). OWNER: agente ui-menus.
## Uso: var p := SettingsPanel.new(); add_child(p); p.closed.connect(...). Edita o autoload Settings
## (volumes, tela cheia, rolagem pelas bordas, velocidade da câmera, barras de vida sempre visíveis, tremor de tela),
## aplica na hora e salva (Settings.save_settings()) ao fechar.

signal closed

## Texto do botão de fechar (o menu de pausa pode trocar antes de add_child).
var close_text: String = "Voltar"

var _built: bool = false
var _closing: bool = false
var _close_btn: Button
var _controls: Dictionary = {}


func _init() -> void:
	custom_minimum_size = Vector2(620, 0)
	var sb := MenuStyle.panel_style(0.9)
	sb.set_content_margin_all(40)
	sb.content_margin_top = 36
	add_theme_stylebox_override("panel", sb)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	if not _built:
		_build()


func request_back() -> void:
	_close()


func focus_first() -> void:
	if _close_btn != null:
		_close_btn.grab_focus()


func _build() -> void:
	_built = true
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	add_child(v)
	v.add_child(MenuKit.header("Sistema", "Configurações"))

	v.add_child(MenuKit.section("Áudio"))
	_add_slider(v, "Volume geral", "master_volume", 0.0, 1.0, 0.05, true)
	_add_slider(v, "Música", "music_volume", 0.0, 1.0, 0.05, true)
	_add_slider(v, "Efeitos sonoros", "sfx_volume", 0.0, 1.0, 0.05, true)
	v.add_child(MenuKit.hsep())

	v.add_child(MenuKit.section("Vídeo e câmera"))
	_add_check(v, "Tela cheia", "fullscreen")
	_add_check(v, "Rolagem pelas bordas da tela", "edge_scroll")
	_add_slider(v, "Velocidade da câmera", "camera_speed", 0.4, 2.5, 0.1, false)
	v.add_child(MenuKit.hsep())

	v.add_child(MenuKit.section("Jogabilidade"))
	_add_check(v, "Sempre mostrar barras de vida", "always_show_healthbars")
	_add_check(v, "Tremor de tela nas explosões", "screen_shake")
	v.add_child(MenuKit.spacer(6))

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	foot.add_theme_constant_override("separation", 10)
	v.add_child(foot)
	var reset := MenuKit.back_button(_reset_defaults, "Restaurar padrões")
	reset.text = reset.text.trim_prefix("‹  ")
	foot.add_child(reset)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	_close_btn = MenuKit.primary_button(close_text, _close, Vector2(200, 48))
	foot.add_child(_close_btn)


func _add_slider(parent: Control, caption: String, prop: String, lo: float, hi: float, step: float, percent: bool) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	parent.add_child(h)
	var l := MenuKit.label(caption, 15, MenuStyle.INK_DIM)
	l.custom_minimum_size.x = 210
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = float(Settings.get(prop))
	s.custom_minimum_size = Vector2(200, 24)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_ALL
	h.add_child(s)
	var val := MenuKit.label("", 14, MenuStyle.INK)
	val.add_theme_font_override("font", MenuStyle.body(500, true))
	val.custom_minimum_size.x = 56
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(val)
	_controls[prop] = s
	var upd := func(x: float) -> void:
		val.text = ("%d%%" % roundi(x * 100.0)) if percent else ("%.1f×" % x)
	upd.call(s.value)
	var last_tick := [0]
	s.value_changed.connect(func(x: float) -> void:
		upd.call(x)
		Settings.set(prop, x)
		Settings.apply()
		var t: int = Time.get_ticks_msec()
		if t - int(last_tick[0]) > 120:
			last_tick[0] = t
			Sfx.play_ui("ui_hover"))
	s.drag_ended.connect(func(_c: bool) -> void: Sfx.play_ui("ui_click"))


func _add_check(parent: Control, caption: String, prop: String) -> void:
	var c := CheckBox.new()
	c.text = caption
	c.button_pressed = bool(Settings.get(prop))
	c.focus_mode = Control.FOCUS_ALL
	MenuKit.hook_sounds(c)
	c.toggled.connect(func(on: bool) -> void:
		Settings.set(prop, on)
		Settings.apply())
	parent.add_child(c)
	_controls[prop] = c


func _reset_defaults() -> void:
	var defaults := {"master_volume": 0.8, "music_volume": 0.6, "sfx_volume": 0.8, "edge_scroll": true,
		"camera_speed": 1.0, "fullscreen": false, "always_show_healthbars": false, "screen_shake": true}
	for k in defaults.keys():
		var c: Control = _controls.get(k)
		if c is HSlider:
			(c as HSlider).value = float(defaults[k])
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(defaults[k])
		Settings.set(k, defaults[k])
	Settings.apply()


func _close() -> void:
	if _closing:
		return
	_closing = true
	Settings.apply()
	Settings.save_settings()
	closed.emit()
	_closing = false


## Relê os valores do autoload Settings (útil se foram alterados por fora).
func refresh_from_settings() -> void:
	for k in _controls.keys():
		var c: Control = _controls[k]
		if c is HSlider:
			(c as HSlider).set_value_no_signal(float(Settings.get(k)))
		elif c is CheckBox:
			(c as CheckBox).set_pressed_no_signal(bool(Settings.get(k)))
