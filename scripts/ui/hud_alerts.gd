class_name HudAlerts
extends VBoxContainer
## Feed de alertas (lado direito): EventBus.notify do jogador local (ou pid -1). OWNER: agente ui-hud.
## Cor por tipo; clicar num alerta com posição foca a câmera; define controller.last_alert_pos; som com limite de taxa.

const MAX_ROWS := 4
const LIFE := {"alert": 7.0, "warn": 5.5, "good": 4.0, "info": 3.5}
const FADE := 0.8

var game: Game = null
var local_id: int = -1
var spectator: bool = false
var _rows: Array[Dictionary] = []
var _last_snd_alert: int = -100000
var _last_snd_info: int = -100000


func setup(p_game: Game, p_local_id: int, p_spectator: bool) -> void:
	game = p_game
	local_id = p_local_id
	spectator = p_spectator
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	if not EventBus.notify.is_connected(_on_notify):
		EventBus.notify.connect(_on_notify)


static func kind_color(kind: String) -> Color:
	match kind:
		"alert":
			return UITheme.DANGER
		"warn":
			return UITheme.WARN
		"good":
			return UITheme.GOOD
	return UITheme.ACCENT


func _on_notify(pid: int, text: String, kind: String, world_pos: Vector3) -> void:
	if pid != -1 and (spectator or pid != local_id):
		return
	var has_pos := is_finite(world_pos.x) and is_finite(world_pos.z)
	if kind == "alert" and has_pos and game != null and game.controller != null:
		game.controller.last_alert_pos = world_pos
	# mensagem repetida em sequência: só incrementa o contador
	for r in _rows:
		var row_btn = r["node"]
		if is_instance_valid(row_btn) and r["text"] == text and float(r["age"]) < 3.0:
			r["count"] = int(r["count"]) + 1
			r["age"] = 0.0
			if has_pos:
				r["pos"] = world_pos
			_update_row(r)
			_play_sound(kind)
			return
	_add_row(text, kind, world_pos if has_pos else Vector3.INF)
	_play_sound(kind)


func _add_row(text: String, kind: String, pos: Vector3) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(320, 28)
	b.add_theme_font_size_override("font_size", 13)
	var col := kind_color(kind)
	var sb := UITheme.notice_box(col, 12.0, 5.0)
	sb.bg_color = Color(0.016, 0.026, 0.044, 0.58)
	sb.border_width_left = 2
	sb.border_color = col
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color(0.08, 0.12, 0.18, 0.92)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.add_theme_stylebox_override("focus", sb)
	b.add_theme_color_override("font_color", UITheme.TEXT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	var has_pos := pos != Vector3.INF
	b.mouse_filter = Control.MOUSE_FILTER_STOP if has_pos else Control.MOUSE_FILTER_IGNORE
	if has_pos:
		b.tooltip_text = "Clique para ir ao local"
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var r := {"node": b, "text": text, "kind": kind, "age": 0.0, "count": 1, "pos": pos, "life": float(LIFE.get(kind, 5.0))}
	b.pressed.connect(func() -> void: _on_row_pressed(b))
	add_child(b)
	_rows.append(r)
	_update_row(r)
	while _rows.size() > MAX_ROWS:
		var old: Dictionary = _rows.pop_front()
		var n: Node = old["node"]
		if is_instance_valid(n):
			n.queue_free()


func _update_row(r: Dictionary) -> void:
	var b: Button = r["node"]
	if not is_instance_valid(b):
		return
	var t := str(r["text"])
	if int(r["count"]) > 1:
		t += "  (x%d)" % int(r["count"])
	b.text = t


func _on_row_pressed(b: Button) -> void:
	for r in _rows:
		if r["node"] == b:
			var pos: Vector3 = r["pos"]
			if pos != Vector3.INF and game != null and game.camera_rig != null:
				game.camera_rig.focus_on(pos)
				if game.controller != null:
					game.controller.last_alert_pos = pos
				Sfx.play_ui("ui_click")
			return


func _play_sound(kind: String) -> void:
	var now := Time.get_ticks_msec()
	if kind == "alert":
		if now - _last_snd_alert >= 1500:
			_last_snd_alert = now
			Sfx.play_ui("alert_attack")
	elif now - _last_snd_info >= 900:
		_last_snd_info = now
		Sfx.play_ui("alert_info")


## dt em segundos reais.
func tick(dt: float) -> void:
	var i := 0
	while i < _rows.size():
		var r := _rows[i]
		var n: Control = r["node"]
		if not is_instance_valid(n):
			_rows.remove_at(i)
			continue
		r["age"] = float(r["age"]) + dt
		var life := float(r["life"])
		var left := life - float(r["age"])
		if left <= 0.0:
			n.queue_free()
			_rows.remove_at(i)
			continue
		n.modulate.a = clampf(left / FADE, 0.0, 1.0)
		i += 1


func clear_all() -> void:
	for r in _rows:
		var n: Node = r["node"]
		if is_instance_valid(n):
			n.queue_free()
	_rows.clear()
