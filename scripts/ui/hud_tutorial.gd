class_name HudTutorial
extends PanelContainer
## Painel do tutorial: título, texto e passo k/n (dados de game.mode.get_hud_info()). OWNER: agente ui-hud.

var game: Game = null
var _title: Label = null
var _text: Label = null
var _step: Label = null
var _dots: HBoxContainer = null
var _shown_step: int = -1
var _flash: float = 0.0
var _tw: Tween = null


func setup(p_game: Game) -> void:
	game = p_game
	custom_minimum_size = Vector2(340, 0)
	add_theme_stylebox_override("panel", UITheme.box(Color(0.03, 0.06, 0.10, 0.92), UITheme.BORDER_BRIGHT, 2, 6, 12.0, 10.0))
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 5)
	add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var tag := UITheme.make_label("TUTORIAL", 12, UITheme.ACCENT)
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tag)
	_step = UITheme.make_label("", 12, UITheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(_step)
	_title = UITheme.make_label("", 18, UITheme.WARN)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_title)
	_text = UITheme.make_label("", 14, UITheme.TEXT)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(310, 0)
	col.add_child(_text)
	_dots = HBoxContainer.new()
	_dots.add_theme_constant_override("separation", 4)
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_dots)
	if not EventBus.mode_event.is_connected(_on_mode_event):
		EventBus.mode_event.connect(_on_mode_event)
	visible = false


func _on_mode_event(kind: String, _data: Dictionary) -> void:
	if kind.begins_with("tutorial"):
		_flash_panel()


func _flash_panel() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	modulate = Color(1.6, 1.6, 1.6, 1.0)
	_tw = create_tween()
	_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tw.tween_property(self, "modulate", Color(1, 1, 1, 1), 0.8)


func refresh() -> void:
	if game == null or game.mode == null:
		return
	var info: Dictionary = game.mode.get_hud_info()
	if str(info.get("mode", "")) != "tutorial":
		visible = false
		return
	var steps := int(info.get("tutorial_steps", 0))
	var step := int(info.get("tutorial_step", 0))
	var title := str(info.get("tutorial_title", ""))
	var text := str(info.get("tutorial_text", ""))
	visible = title != "" or text != ""
	if _title.text != title:
		_title.text = title
	if _text.text != text:
		_text.text = text
	_step.text = "Passo %d/%d" % [mini(step + 1, maxi(steps, 1)), steps] if steps > 0 else ""
	if step != _shown_step:
		if _shown_step >= 0:
			_flash_panel()
			Sfx.play_ui("ui_open")
		_shown_step = step
		_rebuild_dots(steps, step)


func _rebuild_dots(steps: int, step: int) -> void:
	for c in _dots.get_children():
		_dots.remove_child(c)
		c.queue_free()
	for i in steps:
		var d := ColorRect.new()
		d.custom_minimum_size = Vector2(14, 4)
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if i < step:
			d.color = UITheme.GOOD
		elif i == step:
			d.color = UITheme.WARN
		else:
			d.color = Color(UITheme.TEXT_DIM, 0.35)
		_dots.add_child(d)
