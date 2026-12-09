class_name MenuStyle
extends RefCounted
## Sistema visual dos menus (v2 — "sci-fi heroico limpo").
## Princípios: key art em tela cheia, interface numa coluna estreita, tipografia grande e fina,
## um único azul de destaque, nada de caixas/bordas decorativas, movimento com peso (ease out expo).
## Fontes: Saira (títulos, variável wght/wdth) e Inter (texto), ambas OFL em res://assets/fonts/.

const INK := Color(0.94, 0.96, 0.985)
const INK_DIM := Color(0.66, 0.71, 0.78)
const INK_FAINT := Color(0.44, 0.50, 0.58)
const ACCENT := Color(0.52, 0.78, 1.0)
const ACCENT_DEEP := Color(0.20, 0.46, 0.78)
const LINE := Color(1, 1, 1, 0.14)
const SHADE := Color(0.015, 0.025, 0.045)

## Grade de 8 px na resolução de referência 1600x900.
const MARGIN_X := 112
const MARGIN_TOP := 96
const MARGIN_BOTTOM := 64

const EASE_TIME := 0.42

static var _fonts: Dictionary = {}


## Fonte de títulos. weight 100..900, width 50..125 (Saira).
static func display(weight: int = 300, width: int = 110) -> Font:
	return _var_font("res://assets/fonts/Saira.ttf", "d%d_%d" % [weight, width], {"wght": weight, "wdth": width})


## Fonte de texto (Inter). tabular = números de largura fixa.
static func body(weight: int = 400, tabular: bool = false) -> Font:
	var key := "b%d_%s" % [weight, str(tabular)]
	var f: FontVariation = _var_font("res://assets/fonts/Inter.ttf", key, {"wght": weight})
	if tabular and f.opentype_features.is_empty():
		f.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("tnum"): 1}
	return f


static func _var_font(path: String, key: String, axes: Dictionary) -> FontVariation:
	if _fonts.has(key):
		return _fonts[key]
	var fv := FontVariation.new()
	var base: Font = load(path) if ResourceLoader.exists(path) else ThemeDB.fallback_font
	fv.base_font = base
	var coords := {}
	for k in axes:
		coords[TextServerManager.get_primary_interface().name_to_tag(str(k))] = axes[k]
	fv.variation_opentype = coords
	_fonts[key] = fv
	return fv


## Rótulo com a fonte de títulos em caixa alta espaçada (ex.: sobretítulos, itens de menu).
static func caps(text: String, size: int, color: Color = INK, weight: int = 400, tracking: int = 4) -> Label:
	var l := Label.new()
	l.text = text.to_upper()
	var f := display(weight, 112).duplicate() as FontVariation
	f.spacing_glyph = tracking
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func text(t: String, size: int = 15, color: Color = INK_DIM, weight: int = 400) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", body(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Linha fina horizontal (régua).
static func rule(width: float, color: Color = LINE, thickness: float = 1.0) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(width, thickness)
	r.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## Tema base dos menus: fontes novas e controles sem moldura pesada (as telas internas herdam).
static func build_theme() -> Theme:
	var t := UITheme.build_theme()
	t.default_font = body(400)
	t.default_font_size = 15
	for cls in ["Label", "Button", "OptionButton", "CheckBox", "CheckButton", "LineEdit", "ItemList", "TabBar"]:
		t.set_font("font", cls, body(400))
	t.set_color("font_color", "Label", INK)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.0))
	for v in ["LabelTitle", "LabelSub"]:
		t.set_font("font", v, display(400, 110))
	t.set_color("font_color", "LabelTitle", INK)
	t.set_color("font_color", "LabelDim", INK_DIM)
	t.set_font("normal_font", "RichTextLabel", body(400))
	t.set_font("bold_font", "RichTextLabel", body(600))
	t.set_color("default_color", "RichTextLabel", INK_DIM)
	t.set_color("font_shadow_color", "RichTextLabel", Color(0, 0, 0, 0.0))
	# botões: fundo vítreo discreto, sem borda; foco/hover = linha de destaque embaixo
	var n := _flat(Color(1, 1, 1, 0.06))
	var h := _flat(Color(1, 1, 1, 0.12), ACCENT)
	var p := _flat(Color(0.52, 0.78, 1.0, 0.22), ACCENT)
	var d := _flat(Color(1, 1, 1, 0.03))
	for cls in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, n)
		t.set_stylebox("hover", cls, h)
		t.set_stylebox("pressed", cls, p)
		t.set_stylebox("focus", cls, _focus())
		t.set_stylebox("disabled", cls, d)
		t.set_color("font_color", cls, INK)
		t.set_color("font_hover_color", cls, INK)
		t.set_color("font_focus_color", cls, INK)
		t.set_color("font_pressed_color", cls, INK)
		t.set_color("font_disabled_color", cls, INK_FAINT)
	t.set_stylebox("panel", "PanelContainer", panel_style())
	t.set_stylebox("panel", "Panel", panel_style())
	# botões alternáveis (abas, mapas): selecionado = vidro mais claro + fio de destaque
	t.set_color("font_color", "Button", INK_DIM)
	t.set_stylebox("hover_pressed", "Button", p)
	# campos de texto: só linha de base
	var le := StyleBoxFlat.new()
	le.bg_color = Color(1, 1, 1, 0.05)
	le.border_color = Color(1, 1, 1, 0.22)
	le.border_width_bottom = 1
	le.content_margin_left = 12
	le.content_margin_right = 12
	le.content_margin_top = 6
	le.content_margin_bottom = 6
	var lf := le.duplicate() as StyleBoxFlat
	lf.border_color = ACCENT
	lf.border_width_bottom = 2
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", lf)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	# caixas de seleção
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var e := StyleBoxEmpty.new()
		e.content_margin_left = 2
		e.content_margin_right = 6
		t.set_stylebox(st, "CheckBox", e)
	t.set_stylebox("focus", "CheckBox", _focus())
	t.set_icon("checked", "CheckBox", _box_icon(true))
	t.set_icon("unchecked", "CheckBox", _box_icon(false))
	t.set_constant("h_separation", "CheckBox", 10)
	t.set_color("font_color", "CheckBox", INK_DIM)
	t.set_color("font_hover_color", "CheckBox", INK)
	t.set_color("font_pressed_color", "CheckBox", INK)
	t.set_color("font_hover_pressed_color", "CheckBox", INK)
	t.set_color("font_focus_color", "CheckBox", INK)
	# slider: trilho fino, preenchimento em destaque
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.14)
	track.content_margin_top = 1
	track.content_margin_bottom = 1
	var fill := track.duplicate() as StyleBoxFlat
	fill.bg_color = ACCENT
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", _dot_icon(INK))
	t.set_icon("grabber_highlight", "HSlider", _dot_icon(ACCENT.lightened(0.3)))
	# listas e menus suspensos
	var il := StyleBoxEmpty.new()
	il.set_content_margin_all(4)
	t.set_stylebox("panel", "ItemList", il)
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	var sel := StyleBoxFlat.new()
	sel.bg_color = Color(ACCENT, 0.14)
	sel.border_color = ACCENT
	sel.border_width_left = 2
	t.set_stylebox("selected", "ItemList", sel)
	t.set_stylebox("selected_focus", "ItemList", sel)
	t.set_stylebox("cursor", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("cursor_unfocused", "ItemList", StyleBoxEmpty.new())
	var ih := StyleBoxFlat.new()
	ih.bg_color = Color(1, 1, 1, 0.05)
	t.set_stylebox("hovered", "ItemList", ih)
	t.set_color("font_color", "ItemList", INK_DIM)
	t.set_color("font_hovered_color", "ItemList", INK)
	t.set_color("font_selected_color", "ItemList", INK)
	t.set_constant("v_separation", "ItemList", 10)
	t.set_constant("h_separation", "ItemList", 12)
	t.set_color("guide_color", "ItemList", Color(0, 0, 0, 0))
	var pm := StyleBoxFlat.new()
	pm.bg_color = Color(0.03, 0.05, 0.08, 0.98)
	pm.border_color = Color(1, 1, 1, 0.10)
	pm.set_border_width_all(1)
	pm.set_content_margin_all(6)
	t.set_stylebox("panel", "PopupMenu", pm)
	var ph := StyleBoxFlat.new()
	ph.bg_color = Color(ACCENT, 0.18)
	t.set_stylebox("hover", "PopupMenu", ph)
	t.set_color("font_color", "PopupMenu", INK_DIM)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_font("font", "PopupMenu", body(400))
	t.set_constant("v_separation", "PopupMenu", 8)
	# barras de rolagem discretas
	for sb_cls in ["VScrollBar", "HScrollBar"]:
		var sc := StyleBoxFlat.new()
		sc.bg_color = Color(1, 1, 1, 0.03)
		sc.content_margin_left = 3
		sc.content_margin_right = 3
		var gr := StyleBoxFlat.new()
		gr.bg_color = Color(1, 1, 1, 0.22)
		gr.set_corner_radius_all(2)
		var gh := gr.duplicate() as StyleBoxFlat
		gh.bg_color = Color(ACCENT, 0.7)
		t.set_stylebox("scroll", sb_cls, sc)
		t.set_stylebox("grabber", sb_cls, gr)
		t.set_stylebox("grabber_highlight", sb_cls, gh)
		t.set_stylebox("grabber_pressed", sb_cls, gh)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_stylebox("panel", "TooltipPanel", pm)
	return t


static func _box_icon(on: bool) -> ImageTexture:
	var n := 18
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var edge := ACCENT if on else Color(1, 1, 1, 0.45)
	for i in n:
		for k in [0, n - 1]:
			img.set_pixel(i, k, edge)
			img.set_pixel(k, i, edge)
	if on:
		img.fill_rect(Rect2i(4, 4, n - 8, n - 8), ACCENT)
	return ImageTexture.create_from_image(img)


static func _dot_icon(col: Color) -> ImageTexture:
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n, n) * 0.5 - Vector2(0.5, 0.5)
	for y in n:
		for x in n:
			var d := Vector2(x, y).distance_to(c)
			img.set_pixel(x, y, Color(col, clampf(6.5 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


static func _flat(bg: Color, underline: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(2)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if underline.a > 0.0:
		s.border_color = underline
		s.border_width_bottom = 2
	return s


static func _focus() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = Color(ACCENT, 0.7)
	s.set_border_width_all(1)
	s.set_corner_radius_all(2)
	s.expand_margin_left = 2
	s.expand_margin_right = 2
	s.expand_margin_top = 2
	s.expand_margin_bottom = 2
	return s


## Painel vítreo escuro (sem borda) para áreas de conteúdo.
static func panel_style(alpha: float = 0.66) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(SHADE, alpha)
	s.set_corner_radius_all(3)
	s.set_content_margin_all(24)
	return s


## Interpolação padrão (expo out) para entradas e hovers.
static func smooth(tw: Tween) -> Tween:
	return tw.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
