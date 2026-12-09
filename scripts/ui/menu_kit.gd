class_name MenuKit
extends RefCounted
## Utilitários visuais e de áudio compartilhados pelos menus. OWNER: agente ui-menus.

const VERSION := "v0.9 — Acesso Antecipado"
const TITLE_COLOR := MenuStyle.INK


## Botão padrão dos menus, com sons de hover/clique.
static func button(text: String, cb: Callable = Callable(), min_size: Vector2 = Vector2(0, 40)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_ALL
	hook_sounds(b)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## Botão grande (menu principal): estilo próprio com realce lateral.
static func big_button(text: String, cb: Callable) -> Button:
	var b := button(text, cb, Vector2(340, 48))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 20)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.04, 0.09, 0.15, 0.62)
	normal.border_color = Color(0.25, 0.75, 0.98, 0.25)
	normal.set_border_width_all(1)
	normal.border_width_left = 3
	normal.content_margin_left = 22
	normal.set_corner_radius_all(2)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.08, 0.2, 0.3, 0.85)
	hover.border_color = UITheme.ACCENT
	hover.content_margin_left = 30
	var pressed := hover.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.12, 0.3, 0.42, 0.95)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("focus", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	return b


static func hook_sounds(c: Control) -> void:
	c.mouse_entered.connect(func() -> void: Sfx.play_ui("ui_hover"))
	if c is BaseButton:
		(c as BaseButton).pressed.connect(func() -> void: Sfx.play_ui("ui_click"))


static func label(text: String, size: int = 15, color: Color = MenuStyle.INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func wrap_label(text: String, size: int = 14, color: Color = MenuStyle.INK_DIM) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func title_label(text: String, size: int = 28) -> Label:
	var l := label(text, size, TITLE_COLOR)
	l.add_theme_font_override("font", MenuStyle.display(300, 108))
	return l


## Cabeçalho das telas internas: sobrelinha em destaque + título fino grande + fio.
static func header(over: String, title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.add_child(MenuStyle.caps(over, 13, MenuStyle.ACCENT, 500, 6))
	v.add_child(MenuStyle.caps(title, 36, MenuStyle.INK, 200, 6))
	v.add_child(spacer(6))
	v.add_child(MenuStyle.rule(48, MenuStyle.ACCENT, 2))
	v.add_child(spacer(18))
	return v


## Rótulo de seção (caixa-alta espaçada, discreto).
static func section(text: String) -> Label:
	return MenuStyle.caps(text, 12, MenuStyle.INK_FAINT, 600, 4)


## Botão de ação principal (preenchido com o destaque).
static func primary_button(text: String, cb: Callable, min_size: Vector2 = Vector2(280, 52)) -> Button:
	var b := button(text.to_upper(), cb, min_size)
	b.add_theme_font_override("font", MenuStyle.display(500, 110))
	b.add_theme_font_size_override("font_size", 18)
	b.add_theme_constant_override("h_separation", 6)
	var n := StyleBoxFlat.new()
	n.bg_color = MenuStyle.ACCENT
	n.set_corner_radius_all(2)
	n.content_margin_left = 28
	n.content_margin_right = 28
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = MenuStyle.ACCENT.lightened(0.25)
	var d := n.duplicate() as StyleBoxFlat
	d.bg_color = Color(1, 1, 1, 0.08)
	var f := h.duplicate() as StyleBoxFlat
	f.border_color = MenuStyle.INK
	f.set_border_width_all(2)
	f.expand_margin_left = 3
	f.expand_margin_right = 3
	f.expand_margin_top = 3
	f.expand_margin_bottom = 3
	for st in [["normal", n], ["hover", h], ["pressed", h], ["focus", f], ["disabled", d]]:
		b.add_theme_stylebox_override(st[0], st[1])
	var ink := Color(0.02, 0.05, 0.09)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_disabled_color", MenuStyle.INK_FAINT)
	return b


## Botão "voltar" só tipográfico.
static func back_button(cb: Callable, text: String = "Voltar") -> Button:
	var b := button("‹  " + text.to_upper(), cb, Vector2(150, 44))
	b.flat = true
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_override("font", MenuStyle.display(400, 110))
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", MenuStyle.INK_DIM)
	b.add_theme_color_override("font_hover_color", MenuStyle.INK)
	b.add_theme_color_override("font_focus_color", MenuStyle.INK)
	var e := StyleBoxEmpty.new()
	e.content_margin_left = 0
	var f := StyleBoxFlat.new()
	f.draw_center = false
	f.border_color = MenuStyle.ACCENT
	f.border_width_bottom = 1
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, e)
	b.add_theme_stylebox_override("focus", f)
	return b


static func panel(bg: Color = Color(0.03, 0.055, 0.09, 0.86), margin: int = 14) -> PanelContainer:
	var p := PanelContainer.new()
	var s := MenuStyle.panel_style(clampf(bg.a * 0.72, 0.0, 1.0))
	s.set_content_margin_all(maxi(margin, 18))
	p.add_theme_stylebox_override("panel", s)
	return p


static func spacer(h: int = 8) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hsep() -> HSeparator:
	var h := HSeparator.new()
	var line := StyleBoxLine.new()
	line.color = MenuStyle.LINE
	line.thickness = 1
	h.add_theme_stylebox_override("separator", line)
	h.add_theme_constant_override("separation", 18)
	return h


static func rich(bbcode: String = "") -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = false
	r.scroll_active = true
	r.selection_enabled = false
	r.focus_mode = Control.FOCUS_NONE
	r.add_theme_font_size_override("normal_font_size", 15)
	r.add_theme_font_size_override("bold_font_size", 15)
	r.text = bbcode
	return r


## Opção rotulada "Nome: [controle]" em HBox.
static func field(caption: String, ctrl: Control, cap_width: float = 0.0) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := MenuStyle.caps(caption, 12, MenuStyle.INK_FAINT, 600, 3)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if cap_width > 0.0:
		l.custom_minimum_size.x = cap_width
	h.add_child(l)
	h.add_child(ctrl)
	return h


## OptionButton preenchido com [ [rótulo, valor], ... ]. Retorna o botão; valores via metadata dos itens.
static func option(items: Array, selected_value: Variant = null) -> OptionButton:
	var ob := OptionButton.new()
	ob.focus_mode = Control.FOCUS_ALL
	ob.fit_to_longest_item = false
	for i in items.size():
		var it: Array = items[i]
		ob.add_item(str(it[0]))
		ob.set_item_metadata(i, it[1])
		if selected_value != null and it[1] == selected_value:
			ob.select(i)
	ob.mouse_entered.connect(func() -> void: Sfx.play_ui("ui_hover"))
	ob.item_selected.connect(func(_i: int) -> void: Sfx.play_ui("ui_click"))
	return ob


static func option_value(ob: OptionButton) -> Variant:
	if ob.selected < 0:
		return null
	return ob.get_item_metadata(ob.selected)


static func select_value(ob: OptionButton, value: Variant) -> void:
	for i in ob.item_count:
		if ob.get_item_metadata(i) == value:
			ob.select(i)
			return


static func faction_color(fid: String) -> Color:
	var f: Dictionary = GameDB.get_faction(fid)
	var cols: Dictionary = f.get("colors", {})
	var c: Variant = cols.get("primary", null)
	if c is Color:
		return c
	return MenuStyle.ACCENT


static func faction_short(fid: String) -> String:
	return str(GameDB.get_faction(fid).get("short", fid.to_upper()))


static func biome_label(biome: String) -> String:
	match biome:
		"desert":
			return "Deserto"
		"ice":
			return "Gelo"
		"volcanic":
			return "Vulcânico"
		"jungle":
			return "Selva alienígena"
		"lunar":
			return "Lunar"
	return biome.capitalize()


static func biome_color(biome: String) -> Color:
	match biome:
		"desert":
			return Color(0.34, 0.2, 0.12)
		"ice":
			return Color(0.14, 0.24, 0.32)
		"volcanic":
			return Color(0.26, 0.1, 0.08)
		"jungle":
			return Color(0.08, 0.22, 0.2)
		"lunar":
			return Color(0.2, 0.21, 0.24)
	return Color(0.12, 0.14, 0.18)


## "150 S · 50 E" com sufixo de população opcional.
static func cost_text(cost: Dictionary) -> String:
	return C.fmt_cost(cost)


## Remove todos os filhos (imediatamente).
static func clear_children(n: Node) -> void:
	for ch in n.get_children():
		n.remove_child(ch)
		ch.queue_free()


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"
