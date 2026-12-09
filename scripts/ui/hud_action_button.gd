class_name HudActionButton
extends Button
## Botão de ação do HUD (poderes, treino, pesquisa, habilidade...): ícone com recarga, título, subtítulo (custo),
## selo de contagem, tecla de atalho e barra de progresso. OWNER: agente ui-hud.
## Não usa `disabled`: um botão "indisponível" continua clicável (o HUD mostra o motivo num aviso) e fica esmaecido.
## Opção (Dictionary) — mesmas chaves do RadialMenu + extras: "sweep" (0..1), "sweep_text", "badge" (String),
## "pulse" (bool), "progress" (0..1, <0 oculta), "tier" (int, ícone de poder), "accent" (Color).

var option: Dictionary = {}
var available: bool = true
var pulse: bool = false

var _icon: HudIcon = null
var _title: Label = null
var _sub: Label = null
var _badge: Label = null
var _key: Label = null
var _prog: HudBar = null
var _accent: Color = UITheme.ACCENT
var _t: float = 0.0
var _compact: bool = false


func _init(min_size: Vector2 = Vector2(150, 48), compact: bool = false) -> void:
	custom_minimum_size = min_size
	_compact = compact
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	text = ""
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.016, 0.026, 0.044, 0.58)
	n.set_corner_radius_all(2)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.07, 0.10, 0.15, 0.85)
	h.border_color = UITheme.ACCENT
	h.border_width_left = 2
	var p := h.duplicate() as StyleBoxFlat
	p.bg_color = Color(0.10, 0.16, 0.24, 0.92)
	for st in [["normal", n], ["hover", h], ["pressed", p], ["hover_pressed", p], ["disabled", n], ["focus", StyleBoxEmpty.new()]]:
		add_theme_stylebox_override(st[0], st[1])
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8.0
	row.offset_right = -8.0
	row.offset_top = 3.0
	row.offset_bottom = -3.0
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var isz := 26.0 if compact else min_size.y - 16.0
	_icon = HudIcon.new("info", UITheme.TEXT, isz)
	_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	_title = UITheme.make_label("", 14 if not compact else 13, UITheme.TEXT)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_title)
	_sub = UITheme.make_label("", 12, UITheme.WARN)
	_sub.clip_text = true
	_sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(_sub)
	_badge = UITheme.make_label("", 13, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_RIGHT)
	_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_badge.offset_left = -34.0
	_badge.offset_right = -5.0
	_badge.offset_top = 2.0
	_badge.offset_bottom = 20.0
	_badge.visible = false
	add_child(_badge)
	_key = UITheme.make_label("", 10, Color(UITheme.TEXT_DIM, 0.6), HORIZONTAL_ALIGNMENT_RIGHT)
	_key.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_key.offset_left = -40.0
	_key.offset_right = -5.0
	_key.offset_top = -18.0
	_key.offset_bottom = -3.0
	_key.visible = false
	add_child(_key)
	_prog = HudBar.new(Vector2(10, 3))
	_prog.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prog.offset_top = -3.0
	_prog.offset_bottom = 0.0
	_prog.visible = false
	add_child(_prog)
	mouse_entered.connect(_on_hover)
	set_process(false)


func _on_hover() -> void:
	if available:
		Sfx.play_ui("ui_hover")


## Aplica uma opção (ver cabeçalho). Barato: só mexe no que mudou.
func apply_option(opt: Dictionary) -> void:
	option = opt
	var en: bool = bool(opt.get("enabled", true))
	_accent = opt.get("accent", UITheme.ACCENT)
	var tint: Color = UITheme.TEXT if en else Color(UITheme.TEXT_DIM, 0.8)
	var kind := str(opt.get("icon", "info"))
	_icon.set_icon(kind, opt.get("accent", tint) if en else tint)
	_icon.dim = not en
	_icon.set_level(int(opt.get("tier", 0)) if kind == "power" else 0)
	_icon.set_sweep(float(opt.get("sweep", 0.0)), str(opt.get("sweep_text", "")))
	_set_text(_title, str(opt.get("label", "")))
	var only_icon := str(opt.get("label", "")) == ""
	(_title.get_parent() as Control).visible = not only_icon
	(_icon.get_parent() as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER if only_icon else BoxContainer.ALIGNMENT_BEGIN
	_title.add_theme_color_override("font_color", UITheme.TEXT if en else UITheme.TEXT_DIM)
	var sub := str(opt.get("sublabel", ""))
	_set_text(_sub, sub)
	_sub.visible = sub != ""
	var sub_col: Color = opt.get("sub_color", UITheme.WARN if en else Color(UITheme.WARN, 0.6))
	_sub.add_theme_color_override("font_color", sub_col)
	var badge := str(opt.get("badge", ""))
	_badge.visible = badge != ""
	_set_text(_badge, badge)
	var hk := str(opt.get("hotkey", ""))
	_key.visible = hk != ""
	_set_text(_key, hk)
	var prog := float(opt.get("progress", -1.0))
	if prog >= 0.0:
		_prog.visible = true
		_prog.set_progress(prog, _accent)
	else:
		_prog.visible = false
	set_available(en)
	var tip := str(opt.get("tooltip", ""))
	var reason := str(opt.get("reason", ""))
	if not en and reason != "":
		tip = (tip + "\n\n" if tip != "" else "") + "Indisponível: " + reason
	if tooltip_text != tip:
		tooltip_text = tip
	var want_pulse: bool = bool(opt.get("pulse", false))
	if want_pulse != pulse:
		pulse = want_pulse
		set_process(pulse)
		queue_redraw()


func set_available(v: bool) -> void:
	available = v
	var m := 1.0 if v else 0.62
	if not is_equal_approx(modulate.a, m):
		modulate = Color(1, 1, 1, m)


func _set_text(l: Label, s: String) -> void:
	if l.text != s:
		l.text = s


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	if pulse:
		var a := 0.35 + 0.45 * (0.5 + 0.5 * sin(_t * 5.0))
		draw_rect(Rect2(Vector2.ZERO, size).grow(-1.0), Color(_accent, a), false, 2.0)
