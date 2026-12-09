class_name UITheme
extends RefCounted
## Identidade visual da interface (HUD e menus). OWNER: agente ui-hud.
## Estética: painéis escuros translúcidos com bordas finas ciano, cantos chanfrados, tipografia limpa,
## destaques âmbar para custos/alertas. Os menus (agente ui-menus) também usam este tema.
##
## Uso: control.theme = UITheme.build_theme()  (o tema se propaga aos filhos).
## Variações de tipo prontas (theme_type_variation): Label: "LabelTitle", "LabelSub", "LabelDim", "LabelWarn",
## "LabelGood", "LabelDanger", "LabelCost"; Button: "ButtonPrimary", "ButtonDanger", "ButtonFlat";
## PanelContainer: "PanelDark", "PanelFlat", "PanelAccent".

## v2 (sci-fi heroico limpo): mesma paleta de MenuStyle — vidro escuro, fios finos, um só destaque azul-gelo.
const BG := Color(0.016, 0.026, 0.044, 0.80)
const BG_LIGHT := Color(0.06, 0.08, 0.11, 0.86)
const BORDER := Color(1.0, 1.0, 1.0, 0.10)
const ACCENT := Color(0.52, 0.78, 1.0)
const WARN := Color(0.96, 0.75, 0.40)
const DANGER := Color(1.0, 0.43, 0.38)
const GOOD := Color(0.52, 0.92, 0.64)
const TEXT := Color(0.94, 0.96, 0.985)
const TEXT_DIM := Color(0.66, 0.71, 0.78)
const SUPPLY := Color(0.96, 0.78, 0.42)
const ENERGY := Color(0.52, 0.80, 1.0)

## Extras (uso interno e dos menus).
const BG_DARK := Color(0.012, 0.02, 0.035, 0.92)
const BG_HOVER := Color(0.10, 0.15, 0.22, 0.95)
const BG_PRESSED := Color(0.08, 0.16, 0.26, 1.0)
const BORDER_BRIGHT := Color(0.52, 0.78, 1.0, 0.9)
const BORDER_DIM := Color(1.0, 1.0, 1.0, 0.07)
const FONT_SIZE := 15



## Tema Godot completo (Button, Label, PanelContainer, ProgressBar, OptionButton, CheckBox, HSlider, TooltipPanel...).
static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = FONT_SIZE
	t.default_font = MenuStyle.body(400)

	# --- Label e variações
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.45))
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.0))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	_label_variation(t, "LabelTitle", 26, TEXT)
	_label_variation(t, "LabelSub", 18, TEXT)
	t.set_font("font", "LabelTitle", MenuStyle.display(300, 108))
	t.set_font("font", "LabelSub", MenuStyle.display(400, 108))
	_label_variation(t, "LabelDim", 13, TEXT_DIM)
	_label_variation(t, "LabelWarn", FONT_SIZE, WARN)
	_label_variation(t, "LabelGood", FONT_SIZE, GOOD)
	_label_variation(t, "LabelDanger", FONT_SIZE, DANGER)
	_label_variation(t, "LabelCost", 13, WARN)

	# --- RichTextLabel
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_color("font_shadow_color", "RichTextLabel", Color(0, 0, 0, 0.5))

	# --- Painéis
	var panel := box(BG, BORDER, 1, 6, 10.0, 8.0)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PanelDark", box(BG_DARK, BORDER_DIM, 1, 6, 10.0, 8.0))
	t.set_type_variation("PanelDark", "PanelContainer")
	var flat := box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0.0, 0.0)
	t.set_stylebox("panel", "PanelFlat", flat)
	t.set_type_variation("PanelFlat", "PanelContainer")
	var acc := box(Color(0.012, 0.02, 0.035, 0.94), Color(0, 0, 0, 0), 0, 2, 14.0, 12.0)
	acc.border_color = ACCENT
	acc.border_width_top = 2
	t.set_stylebox("panel", "PanelAccent", acc)
	t.set_type_variation("PanelAccent", "PanelContainer")

	# --- Botões
	_button_styles(t, "Button")
	t.set_constant("h_separation", "Button", 6)
	var prim_n := box(ACCENT, Color(0, 0, 0, 0), 0, 2, 18.0, 9.0)
	var prim_h := box(ACCENT.lightened(0.25), Color(0, 0, 0, 0), 0, 2, 18.0, 9.0)
	var prim_p := box(ACCENT.darkened(0.15), Color(0, 0, 0, 0), 0, 2, 18.0, 9.0)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "ButtonPrimary", Color(0.02, 0.05, 0.09))
	t.set_type_variation("ButtonPrimary", "Button")
	t.set_stylebox("normal", "ButtonPrimary", prim_n)
	t.set_stylebox("hover", "ButtonPrimary", prim_h)
	t.set_stylebox("pressed", "ButtonPrimary", prim_p)
	t.set_stylebox("hover_pressed", "ButtonPrimary", prim_p)
	t.set_type_variation("ButtonDanger", "Button")
	t.set_stylebox("normal", "ButtonDanger", box(Color(1.0, 0.43, 0.38, 0.06), Color(1.0, 0.43, 0.38, 0.35), 1, 2, 14.0, 8.0))
	t.set_stylebox("hover", "ButtonDanger", box(Color(1.0, 0.43, 0.38, 0.16), DANGER, 1, 2, 14.0, 8.0))
	t.set_stylebox("pressed", "ButtonDanger", box(Color(1.0, 0.43, 0.38, 0.26), DANGER, 1, 2, 14.0, 8.0))
	t.set_color("font_color", "ButtonDanger", DANGER.lerp(Color.WHITE, 0.3))
	t.set_color("font_hover_color", "ButtonDanger", Color(1, 1, 1))
	t.set_type_variation("ButtonFlat", "Button")
	t.set_stylebox("normal", "ButtonFlat", box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 4, 8.0, 4.0))
	t.set_stylebox("hover", "ButtonFlat", box(Color(0.35, 0.85, 1.0, 0.12), Color(0, 0, 0, 0), 0, 4, 8.0, 4.0))
	t.set_stylebox("pressed", "ButtonFlat", box(Color(0.35, 0.85, 1.0, 0.22), Color(0, 0, 0, 0), 0, 4, 8.0, 4.0))

	# --- OptionButton / MenuButton
	_button_styles(t, "OptionButton")
	t.set_constant("h_separation", "OptionButton", 8)
	t.set_constant("arrow_margin", "OptionButton", 8)
	t.set_color("font_color", "OptionButton", TEXT)
	_button_styles(t, "MenuButton")

	# --- PopupMenu
	t.set_stylebox("panel", "PopupMenu", box(BG_DARK, BORDER, 1, 4, 6.0, 6.0))
	t.set_stylebox("hover", "PopupMenu", box(Color(0.35, 0.85, 1.0, 0.22), Color(0, 0, 0, 0), 0, 3, 6.0, 4.0))
	t.set_stylebox("separator", "PopupMenu", _line_box(BORDER_DIM))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color(1, 1, 1))
	t.set_color("font_disabled_color", "PopupMenu", Color(TEXT_DIM, 0.5))
	t.set_color("font_separator_color", "PopupMenu", TEXT_DIM)
	t.set_constant("v_separation", "PopupMenu", 6)
	t.set_constant("h_separation", "PopupMenu", 8)

	# --- CheckBox / CheckButton
	for tp in ["CheckBox", "CheckButton"]:
		var empty := StyleBoxEmpty.new()
		empty.content_margin_left = 4.0
		empty.content_margin_right = 4.0
		empty.content_margin_top = 4.0
		empty.content_margin_bottom = 4.0
		t.set_stylebox("normal", tp, empty)
		t.set_stylebox("pressed", tp, empty)
		t.set_stylebox("disabled", tp, empty)
		t.set_stylebox("hover", tp, box(Color(0.35, 0.85, 1.0, 0.08), Color(0, 0, 0, 0), 0, 4, 4.0, 4.0))
		t.set_stylebox("hover_pressed", tp, box(Color(0.35, 0.85, 1.0, 0.08), Color(0, 0, 0, 0), 0, 4, 4.0, 4.0))
		t.set_stylebox("focus", tp, _focus_box())
		t.set_color("font_color", tp, TEXT)
		t.set_color("font_hover_color", tp, Color(1, 1, 1))
		t.set_color("font_pressed_color", tp, ACCENT)
		t.set_color("font_hover_pressed_color", tp, ACCENT)
		t.set_color("font_focus_color", tp, TEXT)
		t.set_color("font_disabled_color", tp, Color(TEXT_DIM, 0.5))
		t.set_constant("h_separation", tp, 10)

	# --- Slider
	var track := box(Color(0.02, 0.04, 0.07, 0.95), BORDER_DIM, 1, 3, 0.0, 3.0)
	var fill := box(Color(0.20, 0.62, 0.82, 0.9), Color(0, 0, 0, 0), 0, 3, 0.0, 3.0)
	var fill_hi := box(ACCENT, Color(0, 0, 0, 0), 0, 3, 0.0, 3.0)
	for tp in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", tp, track)
		t.set_stylebox("grabber_area", tp, fill)
		t.set_stylebox("grabber_area_highlight", tp, fill_hi)
		t.set_icon("grabber", tp, _grabber(false))
		t.set_icon("grabber_highlight", tp, _grabber(true))
		t.set_icon("grabber_disabled", tp, _grabber(false))
		t.set_constant("center_grabber", tp, 0)

	# --- ProgressBar
	t.set_stylebox("background", "ProgressBar", box(Color(0.02, 0.04, 0.07, 0.92), BORDER_DIM, 1, 3, 2.0, 2.0))
	t.set_stylebox("fill", "ProgressBar", box(ACCENT, Color(0, 0, 0, 0), 0, 3, 2.0, 2.0))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_color("font_outline_color", "ProgressBar", Color(0, 0, 0, 0.9))
	t.set_constant("outline_size", "ProgressBar", 3)
	t.set_font_size("font_size", "ProgressBar", 12)

	# --- LineEdit / TextEdit / SpinBox
	for tp in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", tp, box(Color(0.02, 0.04, 0.07, 0.95), BORDER_DIM, 1, 4, 8.0, 6.0))
		t.set_stylebox("focus", tp, box(Color(0.03, 0.07, 0.11, 0.98), ACCENT, 2, 4, 8.0, 6.0))
		t.set_stylebox("read_only", tp, box(Color(0.04, 0.06, 0.09, 0.8), BORDER_DIM, 1, 4, 8.0, 6.0))
		t.set_color("font_color", tp, TEXT)
		t.set_color("font_selected_color", tp, Color(1, 1, 1))
		t.set_color("font_uneditable_color", tp, TEXT_DIM)
		t.set_color("font_placeholder_color", tp, Color(TEXT_DIM, 0.55))
		t.set_color("caret_color", tp, ACCENT)
		t.set_color("selection_color", tp, Color(ACCENT, 0.35))
	t.set_constant("caret_width", "LineEdit", 2)

	# --- Tooltip
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.02, 0.04, 0.07, 0.97), BORDER, 1, 4, 10.0, 8.0))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0.5))
	t.set_font_size("font_size", "TooltipLabel", 14)
	t.set_constant("shadow_offset_x", "TooltipLabel", 1)
	t.set_constant("shadow_offset_y", "TooltipLabel", 1)

	# --- ScrollContainer / barras de rolagem
	for tp in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", tp, box(Color(0.02, 0.04, 0.07, 0.6), Color(0, 0, 0, 0), 0, 3, 2.0, 2.0))
		t.set_stylebox("scroll_focus", tp, box(Color(0.02, 0.04, 0.07, 0.6), Color(0, 0, 0, 0), 0, 3, 2.0, 2.0))
		t.set_stylebox("grabber", tp, box(Color(0.25, 0.60, 0.80, 0.75), Color(0, 0, 0, 0), 0, 3, 3.0, 3.0))
		t.set_stylebox("grabber_highlight", tp, box(ACCENT, Color(0, 0, 0, 0), 0, 3, 3.0, 3.0))
		t.set_stylebox("grabber_pressed", tp, box(Color(0.6, 0.95, 1.0), Color(0, 0, 0, 0), 0, 3, 3.0, 3.0))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())

	# --- TabContainer / TabBar
	for tp in ["TabContainer", "TabBar"]:
		t.set_stylebox("tab_selected", tp, box(BG_LIGHT, ACCENT, 1, 4, 14.0, 7.0))
		t.set_stylebox("tab_unselected", tp, box(Color(0.03, 0.05, 0.08, 0.8), BORDER_DIM, 1, 4, 14.0, 7.0))
		t.set_stylebox("tab_hovered", tp, box(BG_HOVER, BORDER, 1, 4, 14.0, 7.0))
		t.set_stylebox("tab_disabled", tp, box(Color(0.03, 0.05, 0.08, 0.5), Color(0, 0, 0, 0), 0, 4, 14.0, 7.0))
		t.set_stylebox("tab_focus", tp, _focus_box())
		t.set_color("font_selected_color", tp, Color(1, 1, 1))
		t.set_color("font_unselected_color", tp, TEXT_DIM)
		t.set_color("font_hovered_color", tp, TEXT)
		t.set_color("font_disabled_color", tp, Color(TEXT_DIM, 0.4))
	t.set_stylebox("panel", "TabContainer", box(BG, BORDER, 1, 4, 10.0, 10.0))

	# --- ItemList
	t.set_stylebox("panel", "ItemList", box(Color(0.02, 0.04, 0.07, 0.9), BORDER_DIM, 1, 4, 6.0, 6.0))
	t.set_stylebox("focus", "ItemList", _focus_box())
	t.set_stylebox("selected", "ItemList", box(Color(0.35, 0.85, 1.0, 0.22), ACCENT, 1, 3, 4.0, 3.0))
	t.set_stylebox("selected_focus", "ItemList", box(Color(0.35, 0.85, 1.0, 0.28), BORDER_BRIGHT, 1, 3, 4.0, 3.0))
	t.set_stylebox("hovered", "ItemList", box(Color(0.35, 0.85, 1.0, 0.10), Color(0, 0, 0, 0), 0, 3, 4.0, 3.0))
	t.set_stylebox("cursor", "ItemList", box(Color(0, 0, 0, 0), ACCENT, 1, 3, 4.0, 3.0))
	t.set_stylebox("cursor_unfocused", "ItemList", box(Color(0, 0, 0, 0), BORDER_DIM, 1, 3, 4.0, 3.0))
	t.set_color("font_color", "ItemList", TEXT_DIM)
	t.set_color("font_hovered_color", "ItemList", TEXT)
	t.set_color("font_selected_color", "ItemList", Color(1, 1, 1))
	t.set_color("guide_color", "ItemList", BORDER_DIM)
	t.set_constant("v_separation", "ItemList", 4)
	t.set_constant("h_separation", "ItemList", 6)

	# --- Separadores
	t.set_stylebox("separator", "HSeparator", _line_box(BORDER_DIM))
	t.set_stylebox("separator", "VSeparator", _line_box(BORDER_DIM, true))
	t.set_constant("separation", "HSeparator", 10)
	t.set_constant("separation", "VSeparator", 10)
	return t


## StyleBox de painel padrão (para usos pontuais).
static func panel_style(bg: Color = BG, border: Color = BORDER) -> StyleBoxFlat:
	return box(bg, border, 1, 4, 8.0, 6.0)


## StyleBoxFlat com cantos chanfrados (corner_detail = 1 corta os cantos em diagonal).
static func box(bg: Color, border: Color, border_w: int = 1, radius: int = 5, margin_x: float = 10.0, margin_y: float = 6.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w if border.a > 0.0 else 0)
	s.set_corner_radius_all(mini(radius, 3))
	s.content_margin_left = margin_x
	s.content_margin_right = margin_x
	s.content_margin_top = margin_y
	s.content_margin_bottom = margin_y
	return s


## Painel de aviso: vidro escuro com barra lateral colorida (toasts, alertas, dicas).
static func notice_box(col: Color, margin_x: float = 14.0, margin_y: float = 7.0) -> StyleBoxFlat:
	var s := box(Color(0.016, 0.026, 0.044, 0.82), Color(0, 0, 0, 0), 0, 2, margin_x, margin_y)
	s.border_color = col
	s.border_width_left = 2
	s.content_margin_left = margin_x + 2.0
	return s


## Cria um Label já configurado (tamanho, cor, alinhamento, mouse ignorado).
static func make_label(text: String, size: int = FONT_SIZE, color: Color = TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = align as HorizontalAlignment
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Define mouse_filter = IGNORE (containers de layout que não devem bloquear cliques no mundo).
static func passthrough(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## "1.234" — separador de milhar em pt-BR.
static func fmt_int(v: float) -> String:
	var n := int(floor(v))
	var neg := n < 0
	var s := str(absi(n))
	var out := ""
	var cnt := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		cnt += 1
		if cnt % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if neg else "") + out


## Texto de custo para tooltips: "150 Suprimentos · 50 Energia".
static func fmt_cost_long(cost: Dictionary) -> String:
	var sup := int(cost.get("sup", 0))
	var ene := int(cost.get("ene", 0))
	var parts: Array[String] = []
	if sup > 0:
		parts.append("%d Suprimentos" % sup)
	if ene > 0:
		parts.append("%d Energia" % ene)
	if parts.is_empty():
		return "Grátis"
	return " · ".join(parts)


## Cor da barra de vida conforme a fração (verde → âmbar → vermelho).
static func hp_color(ratio: float) -> Color:
	if ratio > 0.6:
		return Color(0.47, 0.86, 0.60)
	if ratio > 0.3:
		return Color(0.96, 0.75, 0.40)
	return Color(1.0, 0.43, 0.38)


# ------------------------------------------------------------------ interno

static func _label_variation(t: Theme, vname: String, size: int, color: Color) -> void:
	t.set_type_variation(vname, "Label")
	t.set_font_size("font_size", vname, size)
	t.set_color("font_color", vname, color)


static func _button_styles(t: Theme, tp: String) -> void:
	t.set_stylebox("normal", tp, box(BG_LIGHT, BORDER, 1, 6, 12.0, 7.0))
	t.set_stylebox("hover", tp, box(BG_HOVER, BORDER_BRIGHT, 1, 6, 12.0, 7.0))
	t.set_stylebox("pressed", tp, box(BG_PRESSED, ACCENT, 2, 6, 12.0, 7.0))
	t.set_stylebox("hover_pressed", tp, box(BG_PRESSED, BORDER_BRIGHT, 2, 6, 12.0, 7.0))
	t.set_stylebox("disabled", tp, box(Color(0.06, 0.08, 0.11, 0.7), Color(0.3, 0.36, 0.44, 0.35), 1, 6, 12.0, 7.0))
	t.set_stylebox("focus", tp, _focus_box())
	t.set_color("font_color", tp, TEXT)
	t.set_color("font_hover_color", tp, Color(1, 1, 1))
	t.set_color("font_pressed_color", tp, Color(1, 1, 1))
	t.set_color("font_hover_pressed_color", tp, Color(1, 1, 1))
	t.set_color("font_focus_color", tp, TEXT)
	t.set_color("font_disabled_color", tp, Color(TEXT_DIM, 0.5))
	t.set_color("icon_normal_color", tp, TEXT)
	t.set_color("icon_hover_color", tp, Color(1, 1, 1))
	t.set_color("icon_pressed_color", tp, Color(1, 1, 1))
	t.set_color("icon_disabled_color", tp, Color(TEXT_DIM, 0.5))


static func _focus_box() -> StyleBoxFlat:
	var s := box(Color(0, 0, 0, 0), Color(ACCENT, 0.85), 2, 6, 4.0, 4.0)
	s.draw_center = false
	return s


static func _line_box(color: Color, vertical: bool = false) -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = color
	s.thickness = 1
	s.vertical = vertical
	return s


static func _grabber(highlight: bool) -> ImageTexture:
	var sz := 18
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz * 0.5 - 0.5, sz * 0.5 - 0.5)
	var fill := Color(1, 1, 1) if highlight else Color(0.92, 0.95, 1.0)
	for y in sz:
		for x in sz:
			var d := Vector2(x, y).distance_to(c)
			if d <= 8.0:
				var col := fill
				if d > 6.2:
					col = Color(0.30, 0.50, 0.70)
				col.a = clampf(8.6 - d, 0.0, 1.0)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)
