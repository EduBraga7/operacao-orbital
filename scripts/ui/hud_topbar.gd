class_name HudTopBar
extends PanelContainer
## Barra superior: Suprimentos, Energia, População, Pontos de Líder, objetivo/placar do modo, cronômetro, velocidade.
## OWNER: agente ui-hud.

signal menu_pressed

var game: Game = null
var _spectator: bool = false

var _res_box: HBoxContainer = null
var _sup_val: Label = null
var _sup_rate: Label = null
var _ene_val: Label = null
var _ene_rate: Label = null
var _pop_val: Label = null
var _pop_icon: HudIcon = null
var _lp_val: Label = null
var _lp_box: HBoxContainer = null
var _mode_label: Label = null
var _timer_label: Label = null
var _speed_label: Label = null
var _spec_label: Label = null
var _t: float = 0.0


func setup(p_game: Game, spectator: bool) -> void:
	game = p_game
	_spectator = spectator
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_left = 24.0
	offset_right = -24.0
	offset_top = 14.0
	offset_bottom = 54.0
	custom_minimum_size = Vector2(0, 40)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_STOP

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(row)

	_res_box = HBoxContainer.new()
	_res_box.add_theme_constant_override("separation", 34)
	row.add_child(_res_box)

	var sup := _stat("supply", UITheme.SUPPLY, 70, true)
	_sup_val = sup["value"]
	_sup_rate = sup["rate"]
	(sup["box"] as Control).tooltip_text = "Suprimentos\nUsados em construções, unidades e melhorias.\nRenda: bases, depósitos, pontos de recurso e caixas."
	_res_box.add_child(sup["box"])

	var ene := _stat("energy", UITheme.ENERGY, 56, true)
	_ene_val = ene["value"]
	_ene_rate = ene["rate"]
	(ene["box"] as Control).tooltip_text = "Energia\nUsada em tecnologia, unidades avançadas e Poderes de Líder.\nRenda: bases, reatores e nós de energia."
	_res_box.add_child(ene["box"])

	var pop := _stat("pop", UITheme.TEXT, 60, false)
	_pop_val = pop["value"]
	_pop_icon = pop["icon"]
	(pop["box"] as Control).tooltip_text = "População\nUnidades vivas e em produção / limite.\nSuba o nível da base ou construa expansões para aumentar o limite."
	_res_box.add_child(pop["box"])

	var lp := _stat("lp", UITheme.WARN, 28, false)
	_lp_val = lp["value"]
	_lp_box = lp["box"]
	_lp_box.tooltip_text = "Pontos de Líder"
	_res_box.add_child(_lp_box)

	_spec_label = UITheme.make_label("ESPECTADOR", 16, UITheme.WARN)
	_spec_label.visible = false
	row.add_child(_spec_label)

	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.custom_minimum_size = Vector2(10, 10)
	row.add_child(mid)
	_mode_label = UITheme.make_label("", 14, UITheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var mf := FontVariation.new()
	mf.base_font = MenuStyle.display(500, 108)
	mf.spacing_glyph = 2
	_mode_label.add_theme_font_override("font", mf)
	_mode_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mode_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mode_label.clip_text = true
	_mode_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mid.add_child(_mode_label)

	_speed_label = UITheme.make_label("", 15, UITheme.WARN, HORIZONTAL_ALIGNMENT_RIGHT)
	_speed_label.visible = false
	row.add_child(_speed_label)

	var clock := HudIcon.new("clock", UITheme.TEXT_DIM, 16)
	clock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(clock)
	_timer_label = UITheme.make_label("00:00", 20, UITheme.TEXT)
	_timer_label.add_theme_font_override("font", MenuStyle.display(400, 104))
	_timer_label.custom_minimum_size = Vector2(60, 0)
	row.add_child(_timer_label)

	var btn := Button.new()
	btn.text = "MENU"
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "Pausar e abrir o menu (Esc)"
	btn.add_theme_font_override("font", MenuStyle.display(500, 110))
	btn.add_theme_font_size_override("font_size", 13)
	btn.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	btn.add_theme_color_override("font_hover_color", UITheme.TEXT)
	for st in ["normal", "hover", "pressed"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 14
		btn.add_theme_stylebox_override(st, e)
	btn.pressed.connect(func() -> void:
		Sfx.play_ui("ui_click")
		menu_pressed.emit()
	)
	row.add_child(btn)

	if spectator:
		_res_box.visible = false
		_spec_label.visible = true


func _stat(kind: String, color: Color, value_w: float, with_rate: bool) -> Dictionary:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon := HudIcon.new(kind, color, 18)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(icon)
	var v := UITheme.make_label("0", 22, UITheme.TEXT)
	v.add_theme_font_override("font", MenuStyle.display(400, 104))
	v.custom_minimum_size = Vector2(value_w, 0)
	box.add_child(v)
	var r: Label = null
	if with_rate:
		r = UITheme.make_label("+0/s", 12, Color(UITheme.TEXT_DIM, 0.75))
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.custom_minimum_size = Vector2(54, 0)
		box.add_child(r)
	return {"box": box, "value": v, "rate": r, "icon": icon}


func _process(delta: float) -> void:
	_t += delta
	# pulsa a população quando no limite
	if _pop_val != null and _pop_val.has_meta("capped"):
		var a := 0.65 + 0.35 * sin(_t * 6.0)
		_pop_val.modulate = Color(1, 1, 1, a)
	elif _pop_val != null:
		_pop_val.modulate = Color(1, 1, 1, 1)


func refresh() -> void:
	if game == null:
		return
	_timer_label.text = C.fmt_time(game.elapsed)
	var ts := Engine.time_scale
	var show_speed := absf(ts - 1.0) > 0.01
	_speed_label.visible = show_speed
	if show_speed:
		_speed_label.text = ("Velocidade x%.1f" % ts).replace(".", ",")
	_refresh_mode()
	if _spectator:
		return
	var p := game.get_local_player()
	if p == null:
		return
	_set_text(_sup_val, UITheme.fmt_int(p.supplies))
	_set_text(_sup_rate, "+%s/s" % _fmt_rate(p.supply_rate))
	_set_text(_ene_val, UITheme.fmt_int(p.energy))
	_set_text(_ene_rate, "+%s/s" % _fmt_rate(p.energy_rate))
	_set_text(_pop_val, "%d/%d" % [p.pop, p.pop_cap])
	var capped := p.pop >= p.pop_cap and p.pop_cap > 0
	if capped:
		_pop_val.add_theme_color_override("font_color", UITheme.DANGER)
		_pop_icon.set_icon("pop", UITheme.DANGER)
		_pop_val.set_meta("capped", true)
	else:
		_pop_val.add_theme_color_override("font_color", UITheme.TEXT)
		_pop_icon.set_icon("pop", UITheme.TEXT)
		if _pop_val.has_meta("capped"):
			_pop_val.remove_meta("capped")
	_set_text(_lp_val, str(p.leader_points))
	var tip := "Pontos de Líder\nDesbloqueiam Poderes de Líder (painel à esquerda).\nGanhos com o tempo, abates e subindo o nível da base.\nPróximo ponto por abates: %d%%" % int(p.lp_progress * 100.0)
	if _lp_box.tooltip_text != tip:
		_lp_box.tooltip_text = tip


func _refresh_mode() -> void:
	if game.mode == null:
		return
	var info: Dictionary = game.mode.get_hud_info()
	var mode := str(info.get("mode", MatchConfig.mode_id))
	var text := ""
	var color := UITheme.TEXT
	var lp := game.get_local_player()
	var my_team := lp.team if lp != null else -1
	match mode:
		"domination":
			var scores: Dictionary = info.get("scores", {})
			var target := float(info.get("score_target", Balance.DOMINATION_SCORE))
			var parts: Array[String] = []
			var teams: Array = scores.keys()
			teams.sort()
			for tk in teams:
				var tm := int(tk)
				var who := "Sua equipe" if tm == my_team else "Equipe %d" % (tm + 1)
				parts.append("%s %d" % [who, int(float(scores[tk]))])
			text = "DOMINAÇÃO  ·  meta %d  ·  %s" % [int(target), "  |  ".join(parts)] if not parts.is_empty() else "DOMINAÇÃO  ·  meta %d" % int(target)
		"survival":
			var wave := int(info.get("wave", 0))
			var total := int(info.get("waves_total", 0))
			var nxt := float(info.get("next_wave_in", 0.0))
			if wave <= 0:
				text = "RESISTÊNCIA  ·  primeira onda em %s" % C.fmt_time(nxt)
			elif nxt > 0.0 and wave < total:
				text = "ONDA %d/%d  ·  próxima em %s" % [wave, total, C.fmt_time(nxt)]
			else:
				text = "ONDA %d/%d" % [wave, total]
			color = UITheme.WARN
		"tutorial":
			text = "TUTORIAL"
			color = UITheme.ACCENT
		_:
			text = str(info.get("objective", ""))
			if text == "":
				text = str(info.get("title", ""))
	_set_text(_mode_label, text.to_upper())
	_mode_label.add_theme_color_override("font_color", color if color != UITheme.TEXT else Color(UITheme.TEXT, 0.85))


func _set_text(l: Label, s: String) -> void:
	if l != null and l.text != s:
		l.text = s


static func _fmt_rate(v: float) -> String:
	return ("%.1f" % v).replace(".", ",")
