class_name HudSelection
extends PanelContainer
## Painel de seleção/comandos (inferior central). OWNER: agente ui-hud.
##  - Unidades: cartões agrupados por tipo (contagem, vida/escudo, veterania), habilidade (R) com recarga,
##    Parar (X) / Manter (H) / Ataque em marcha (F).
##  - Estrutura única: nome, vida/escudo, tier/nível, fila de produção (clique cancela), pesquisa, progresso e botões
##    rápidos espelhando o menu radial (HudContext).
## Reconstrói a lista de nós só quando a "assinatura" da seleção muda; o resto é atualização in-place (~10 Hz).

signal toast_requested(text: String, kind: String)
## Um botão de estrutura foi clicado (o HUD executa via HudContext e trata confirmação/feedback).
signal option_requested(option_id: String, payload: Variant)

var game: Game = null
var local_id: int = -1

var _mode: String = ""
var _sig: String = ""
var _body: HBoxContainer = null
var _groups: Dictionary = {}
var _units: Array[Unit] = []
var _own: bool = false

# unidades
var _cards: Dictionary = {}
var _footer: Label = null
var _ability_btn: HudActionButton = null
var _order_btns: Array[HudActionButton] = []

# estrutura
var _struct: Entity = null
var _s_name: Label = null
var _s_sub: Label = null
var _s_bar: HudBar = null
var _s_hp: Label = null
var _s_info: Label = null
var _s_prog_box: VBoxContainer = null
var _s_prog_label: Label = null
var _s_prog_bar: HudBar = null
var _s_prod_box: VBoxContainer = null
var _s_res_box: VBoxContainer = null
var _s_hint: Label = null
var _prod_slots: Array[QueueSlot] = []
var _res_slots: Array[QueueSlot] = []
var _action_grid: GridContainer = null
var _action_btns: Array[HudActionButton] = []
var _own_struct: bool = false


## Slot da fila de produção/pesquisa (clique cancela).
class QueueSlot extends Button:
	var glyph: HudIcon = null
	var bar: HudBar = null
	var index: int = 0
	var filled: bool = false

	func _init() -> void:
		custom_minimum_size = Vector2(44, 44)
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		HudSelection._tile_styles(self)
		glyph = HudIcon.new("info", UITheme.TEXT, 24)
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		glyph.offset_left = 9.0
		glyph.offset_right = -9.0
		glyph.offset_top = 7.0
		glyph.offset_bottom = -11.0
		add_child(glyph)
		bar = HudBar.new(Vector2(10, 3))
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = -3.0
		bar.offset_bottom = 0.0
		bar.offset_left = 0.0
		bar.offset_right = 0.0
		add_child(bar)

	func set_item(kind: String, tint: Color, progress: float, tip: String) -> void:
		filled = true
		glyph.visible = true
		glyph.set_icon(kind, tint)
		bar.visible = true
		bar.set_progress(progress, UITheme.ACCENT if progress > 0.0 else Color(0.35, 0.45, 0.55))
		tooltip_text = tip
		modulate = Color(1, 1, 1, 1)

	func set_empty() -> void:
		filled = false
		glyph.visible = false
		bar.visible = false
		tooltip_text = ""
		modulate = Color(1, 1, 1, 0.5)


## Cartão de um grupo de unidades do mesmo tipo.
class UnitCard extends Button:
	var def_id: String = ""
	var glyph: HudIcon = null
	var vet: HudIcon = null
	var count_lbl: Label = null
	var name_lbl: Label = null
	var bar: HudBar = null

	func _init() -> void:
		custom_minimum_size = Vector2(72, 76)
		focus_mode = Control.FOCUS_NONE
		clip_contents = true
		HudSelection._tile_styles(self)
		var col := VBoxContainer.new()
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col.offset_left = 4.0
		col.offset_right = -4.0
		col.offset_top = 9.0
		col.offset_bottom = -3.0
		col.add_theme_constant_override("separation", 2)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(col)
		glyph = HudIcon.new("infantry", UITheme.TEXT, 30)
		glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		col.add_child(glyph)
		name_lbl = UITheme.make_label("", 11, UITheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(name_lbl)
		bar = HudBar.new(Vector2(60, 3))
		bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		bar.offset_top = -3.0
		bar.offset_bottom = 0.0
		add_child(bar)
		count_lbl = UITheme.make_label("", 13, UITheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
		count_lbl.add_theme_font_override("font", MenuStyle.display(500, 104))
		count_lbl.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		count_lbl.offset_left = -40.0
		count_lbl.offset_right = -5.0
		count_lbl.offset_top = 2.0
		count_lbl.offset_bottom = 20.0
		add_child(count_lbl)
		vet = HudIcon.new("vet", UITheme.WARN, 14)
		vet.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		vet.offset_left = 4.0
		vet.offset_top = 3.0
		vet.offset_right = 22.0
		vet.offset_bottom = 21.0
		vet.visible = false
		add_child(vet)

	func set_active(v: bool, multi: bool) -> void:
		if v and multi:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(UITheme.ACCENT, 0.14)
			sb.border_color = UITheme.ACCENT
			sb.border_width_top = 2
			sb.set_corner_radius_all(2)
			add_theme_stylebox_override("normal", sb)
		else:
			HudSelection._tile_styles(self)

	func update_group(units: Array, tint: Color) -> void:
		var n := units.size()
		var hp := 0.0
		var mhp := 0.0
		var sh := 0.0
		var msh := 0.0
		var vmax := 0
		for o in units:
			var u := o as Unit
			hp += u.hp
			mhp += u.max_hp
			sh += u.shield
			msh += u.max_shield
			vmax = maxi(vmax, u.veterancy)
		var ratio := hp / maxf(mhp, 1.0)
		var sratio := sh / msh if msh > 0.0 else -1.0
		bar.set_values(ratio, sratio)
		count_lbl.text = "x%d" % n if n > 1 else ""
		vet.visible = vmax > 0
		if vmax > 0:
			vet.set_level(vmax)
		var uu := units[0] as Unit
		glyph.set_icon(C.uclass_to_string(uu.uclass), tint)


func setup(p_game: Game, p_local_id: int) -> void:
	game = p_game
	local_id = p_local_id
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -440.0
	offset_right = 440.0
	offset_top = -172.0
	offset_bottom = -20.0
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size = Vector2(880, 152)
	var psb := UITheme.box(Color(0.016, 0.026, 0.044, 0.46), Color(0, 0, 0, 0), 0, 2, 14.0, 12.0)
	psb.border_color = Color(1, 1, 1, 0.12)
	psb.border_width_top = 1
	add_theme_stylebox_override("panel", psb)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_body = HBoxContainer.new()
	_body.add_theme_constant_override("separation", 16)
	add_child(_body)
	visible = false
	if not EventBus.selection_changed.is_connected(_on_selection_changed):
		EventBus.selection_changed.connect(_on_selection_changed)


func _on_selection_changed(_sel: Array) -> void:
	refresh()


# ------------------------------------------------------------------ atualização

func refresh() -> void:
	if game == null or game.controller == null:
		return
	var raw: Array = game.controller.selected
	var units: Array[Unit] = []
	var struct: Entity = null
	var others: Array[Entity] = []
	for o in raw:
		if not is_instance_valid(o):
			continue
		var e := o as Entity
		if e == null or not e.alive:
			continue
		if e is Unit:
			units.append(e as Unit)
		elif e is BaseHub or e is Building or e is Turret:
			if struct == null:
				struct = e
		else:
			others.append(e)
	if units.is_empty() and struct == null and others.is_empty():
		if _mode != "":
			_clear_body()
			_mode = ""
			_sig = ""
		visible = false
		return
	visible = true
	if not units.is_empty():
		_refresh_units(units)
	elif struct != null:
		_refresh_struct(struct)
	else:
		_refresh_other(others[0])


func _clear_body() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_cards.clear()
	_order_btns.clear()
	_ability_btn = null
	_footer = null
	_prod_slots.clear()
	_res_slots.clear()
	_action_btns.clear()
	_action_grid = null
	_s_name = null
	_s_sub = null
	_s_bar = null
	_s_hp = null
	_s_info = null
	_s_prog_box = null
	_s_prod_box = null
	_s_res_box = null
	_s_hint = null
	_struct = null


# ------------------------------------------------------------------ unidades

func _refresh_units(units: Array[Unit]) -> void:
	var groups := {}
	var own := true
	for u in units:
		if u.owner_id != local_id:
			own = false
		var arr: Array = groups.get(u.def_id, [])
		arr.append(u)
		groups[u.def_id] = arr
	var ids: Array = groups.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		var ua: Unit = (groups[a] as Array)[0]
		var ub: Unit = (groups[b] as Array)[0]
		if ua.uclass != ub.uclass:
			return ua.uclass < ub.uclass
		return str(a) < str(b))
	var sig := "u|%s|" % str(own)
	for id in ids:
		sig += "%s:%d," % [str(id), (groups[id] as Array).size()]
	_groups = groups
	_units = units
	_own = own
	if _mode != "units" or sig != _sig:
		_mode = "units"
		_sig = sig
		_build_units_ui(ids, own)
	# atualização in-place
	for id in ids:
		var card: UnitCard = _cards.get(id, null)
		if card != null:
			var first: Unit = (groups[id] as Array)[0]
			card.update_group(groups[id], _owner_tint(first))
			card.set_active(game.controller.active_unit_id == first.unit_id, ids.size() > 1 and own)
	_update_footer(units, groups)
	if own:
		_update_ability_button(units)
		_update_order_buttons(units)


func _owner_tint(u: Unit) -> Color:
	var p := game.get_player(u.owner_id)
	return p.color if p != null else UITheme.TEXT


func _build_units_ui(ids: Array, own: bool) -> void:
	_clear_body()
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	_body.add_child(left)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	scroll.add_child(flow)
	for id in ids:
		var card := UnitCard.new()
		card.def_id = str(id)
		var first: Unit = (_groups[id] as Array)[0]
		card.name_lbl.text = str(first.def.get("short", first.display_name))
		var tip := HudContext.unit_tooltip(first.def, {})
		card.tooltip_text = tip + "\n\nClique: selecionar só este tipo\nShift+clique: remover da seleção"
		var cid := str(id)
		card.pressed.connect(func() -> void: _on_card_pressed(cid))
		flow.add_child(card)
		_cards[id] = card
	_footer = UITheme.make_label("", 11, Color(UITheme.TEXT_DIM, 0.75))
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.custom_minimum_size = Vector2(300, 0)
	left.add_child(_footer)
	if not own:
		return
	_body.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.custom_minimum_size = Vector2(204, 0)
	_body.add_child(right)
	right.add_child(MenuStyle.caps("Ordens", 10, UITheme.TEXT_DIM, 600, 3))
	_ability_btn = HudActionButton.new(Vector2(204, 46))
	_ability_btn.pressed.connect(_on_ability_pressed)
	right.add_child(_ability_btn)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 6)
	right.add_child(grid)
	var defs := [
		["Parar", "stop", "X", "Para as unidades e cancela ordens."],
		["Manter", "hold", "H", "Mantém a posição e só ataca o que entrar no alcance."],
	]
	for i in defs.size():
		var d: Array = defs[i]
		var b := HudActionButton.new(Vector2(64, 44), true)
		b.apply_option({"label": "", "icon": d[1], "hotkey": d[2], "tooltip": "%s — %s [%s]" % [d[0], d[3], d[2]], "enabled": true})
		var idx := i
		b.pressed.connect(func() -> void: _on_order_pressed(idx))
		grid.add_child(b)
		_order_btns.append(b)
	var mb := HudActionButton.new(Vector2(64, 44), true)
	mb.apply_option({"label": "", "icon": "attackmove", "hotkey": "F", "enabled": true,
		"tooltip": "Ataque em marcha — move atacando tudo no caminho. [F + clique esquerdo ou Ctrl + clique direito]"})
	mb.pressed.connect(func() -> void: _on_order_pressed(2))
	grid.add_child(mb)
	_order_btns.append(mb)


func _update_footer(units: Array[Unit], groups: Dictionary) -> void:
	if _footer == null:
		return
	var txt := ""
	if groups.size() == 1:
		var u: Unit = units[0]
		var role := str(u.def.get("role", ""))
		var cls := C.uclass_label(u.uclass)
		txt = "%s%s" % [cls, " · " + role if role != "" else ""]
		if units.size() == 1:
			if u.squad_size > 1:
				txt += " · Esquadrão %d/%d" % [u.get_squad_alive(), u.squad_size]
			txt += " · Vida %d/%d" % [int(u.hp), int(u.max_hp)]
			if u.max_shield > 0.0:
				txt += " · Escudo %d" % int(u.shield)
			if u.kills > 0:
				txt += " · Abates %d" % u.kills
			if u.veterancy < 3 and Balance.VET_XP.size() > u.veterancy + 1:
				txt += " · XP %d/%d" % [int(u.xp), int(Balance.VET_XP[u.veterancy + 1])]
		else:
			txt += " · %d esquadrões/unidades" % units.size()
		var counters := str(u.def.get("counters", ""))
		if counters != "":
			txt += "\n" + counters
	else:
		txt = "%d unidades selecionadas em %d tipos" % [units.size(), groups.size()]
		if not _own:
			txt += " (não são suas)"
		else:
			txt += "
Tab alterna o subgrupo ativo (usado pela habilidade R)."
	if _footer.text != txt:
		_footer.text = txt


func _update_ability_button(units: Array[Unit]) -> void:
	if _ability_btn == null:
		return
	var with_ab: Array[Unit] = []
	var act: Array[Unit] = units
	if game.controller != null:
		act = game.controller.get_active_units()
	for u in act:
		if u.has_ability():
			with_ab.append(u)
	if with_ab.is_empty():
		_ability_btn.visible = false
		return
	_ability_btn.visible = true
	var ready_n := 0
	var best_ratio := 1.0
	var best_cd := 0.0
	var any_stun := false
	for u in with_ab:
		if u.can_use_ability():
			ready_n += 1
			best_ratio = 0.0
			best_cd = 0.0
		else:
			var r := u.get_ability_cooldown_ratio()
			if r < best_ratio and ready_n == 0:
				best_ratio = r
				best_cd = u.ability_cd
		if u.is_stunned():
			any_stun = true
	var first := with_ab[0]
	var ab := first.ability
	var sub := ""
	if with_ab.size() > 1:
		sub = "%d/%d prontas" % [ready_n, with_ab.size()]
	elif ready_n == 0:
		sub = "Recarregando"
	else:
		sub = "Pronta"
	var tip := "%s [R]\n%s" % [str(ab.get("name", "")), str(ab.get("desc", ""))]
	tip += "\nRecarga: %d s" % int(float(ab.get("cooldown", 0.0)))
	var target := str(ab.get("target", "self"))
	if target != "self":
		tip += "\nClique no mapa para escolher o alvo."
	_ability_btn.apply_option({
		"label": str(ab.get("name", "Habilidade")), "sublabel": sub, "icon": "ability", "hotkey": "R",
		"enabled": ready_n > 0 and not any_stun, "reason": "Em recarga" if ready_n == 0 else "Unidade atordoada",
		"tooltip": tip, "sweep": best_ratio if ready_n == 0 else 0.0,
		"sweep_text": "%d" % ceili(best_cd) if ready_n == 0 else "",
		"sub_color": UITheme.GOOD if ready_n > 0 else UITheme.TEXT_DIM, "accent": Color(1.0, 0.85, 0.4),
	})


func _update_order_buttons(_units: Array[Unit]) -> void:
	pass


func _on_card_pressed(def_id: String) -> void:
	if game == null or game.controller == null or not _groups.has(def_id):
		return
	Sfx.play_ui("ui_click")
	if Input.is_key_pressed(KEY_SHIFT):
		var rest: Array = []
		for id in _groups.keys():
			if str(id) != def_id:
				rest.append_array(_groups[id])
		game.controller.select_entities(rest, false)
	else:
		game.controller.select_entities(_groups[def_id], false)


func _own_units() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in _units:
		if is_instance_valid(u) and u.alive and u.owner_id == local_id:
			out.append(u)
	return out


func _on_ability_pressed() -> void:
	if game == null or game.controller == null:
		return
	Sfx.play_ui("ui_click")
	# o controlador trata subgrupo ativo, mira e avisos
	game.controller.begin_ability_targeting()


func _on_order_pressed(idx: int) -> void:
	var list := _own_units()
	if list.is_empty() or game == null:
		return
	Sfx.play_ui("ui_click")
	match idx:
		0:
			Commands.stop(game, list)
		1:
			Commands.hold(game, list)
		2:
			if game.controller != null:
				game.controller.begin_attack_move()


# ------------------------------------------------------------------ estrutura

func _refresh_struct(e: Entity) -> void:
	var own := e.owner_id == local_id
	var opts: Array[Dictionary] = []
	if own:
		opts = HudContext.build_options(game, local_id, e, "panel")
	var sig := "s|%d|%s|%s|" % [e.entity_id, str(own), _struct_state_sig(e)]
	for o in opts:
		sig += str(o.get("id", "")) + ":" + str(o.get("label", "")) + ","
	if e is Building:
		var b := e as Building
		for it in b.queue:
			sig += "q" + str(it.get("unit_id", ""))
		for it2 in b.research_queue:
			sig += "r" + str(it2.get("upgrade_id", ""))
	if _mode != "struct" or sig != _sig:
		_mode = "struct"
		_sig = sig
		_build_struct_ui(e, own, opts)
	_struct = e
	_own_struct = own
	_update_struct(e, own, opts)


static func _struct_state_sig(e: Entity) -> String:
	if e is Building:
		var b := e as Building
		return "b%d%d%d" % [b.tier, int(b.is_ready()), int(b.upgrading)]
	if e is BaseHub:
		var h := e as BaseHub
		return "h%d%d%d" % [h.level, int(h.is_ready()), int(h.upgrading)]
	if e is Turret:
		var t := e as Turret
		return "t%d%d%d" % [t.tier, int(t.is_ready()), int(t.upgrading)]
	return ""


func _build_struct_ui(e: Entity, own: bool, opts: Array[Dictionary]) -> void:
	_clear_body()
	# --- coluna de informações
	var info := VBoxContainer.new()
	info.custom_minimum_size = Vector2(220, 0)
	info.add_theme_constant_override("separation", 4)
	_body.add_child(info)
	_s_name = UITheme.make_label("", 18, UITheme.TEXT)
	_s_name.uppercase = true
	_s_name.add_theme_font_override("font", _caps_font(400))
	_s_name.clip_text = true
	_s_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(_s_name)
	_s_sub = UITheme.make_label("", 12, UITheme.TEXT_DIM)
	info.add_child(_s_sub)
	_s_bar = HudBar.new(Vector2(210, 4))
	info.add_child(_s_bar)
	_s_hp = UITheme.make_label("", 11, UITheme.TEXT)
	_s_hp.add_theme_font_override("font", MenuStyle.body(500, true))
	info.add_child(_s_hp)
	_s_info = UITheme.make_label("", 11, Color(UITheme.TEXT_DIM, 0.85))
	_s_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_s_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_child(_s_info)
	# --- coluna do meio: progresso / filas
	_body.add_child(VSeparator.new())
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 5)
	_body.add_child(mid)
	_s_prog_box = VBoxContainer.new()
	_s_prog_label = UITheme.make_label("", 13, UITheme.WARN)
	_s_prog_box.add_child(_s_prog_label)
	_s_prog_bar = HudBar.new(Vector2(200, 4))
	_s_prog_bar.font_size = 11
	_s_prog_box.add_child(_s_prog_bar)
	mid.add_child(_s_prog_box)
	if e is Building and own:
		var b := e as Building
		if not b.get_produce_list().is_empty():
			_s_prod_box = _make_queue_box("Produção", Balance.QUEUE_MAX, _prod_slots, false)
			mid.add_child(_s_prod_box)
		if not b.get_research_list().is_empty():
			_s_res_box = _make_queue_box("Pesquisa", Balance.RESEARCH_QUEUE_MAX, _res_slots, true)
			mid.add_child(_s_res_box)
	_s_hint = UITheme.make_label("", 11, Color(UITheme.TEXT_DIM, 0.75))
	_s_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mid.add_child(_s_hint)
	if not own:
		return
	# --- coluna de ações
	_body.add_child(VSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(336, 0)
	_body.add_child(scroll)
	_action_grid = GridContainer.new()
	var dense := opts.size() > 6
	_action_grid.columns = 2
	_action_grid.add_theme_constant_override("h_separation", 6)
	_action_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_action_grid)
	for i in opts.size():
		var b2 := HudActionButton.new(Vector2(160, 42 if not dense else 38), dense)
		var idx := i
		b2.pressed.connect(func() -> void: _on_action_pressed(idx))
		_action_grid.add_child(b2)
		_action_btns.append(b2)


func _make_queue_box(title: String, count: int, slots: Array[QueueSlot], research: bool) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.add_child(MenuStyle.caps(title, 10, UITheme.TEXT_DIM, 600, 3))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	box.add_child(row)
	for i in count:
		var s := QueueSlot.new()
		s.index = i
		var idx := i
		s.pressed.connect(func() -> void: _on_queue_pressed(idx, research))
		row.add_child(s)
		slots.append(s)
		s.set_empty()
	return box


func _update_struct(e: Entity, own: bool, opts: Array[Dictionary]) -> void:
	if _s_name == null:
		return
	_s_name.text = e.display_name
	var p := game.get_player(e.owner_id)
	var rel := ""
	var rel_col := UITheme.TEXT_DIM
	if not own:
		var lp := game.get_local_player()
		if lp != null and e.team == lp.team:
			rel = "Aliado"
			rel_col = UITheme.ACCENT
		else:
			rel = "Inimigo"
			rel_col = UITheme.DANGER
	var sub := ""
	var info_lines: Array[String] = []
	var prog := -1.0
	var prog_text := ""
	var hint := ""
	if e is Building:
		var b := e as Building
		sub = "Nível %d" % b.tier
		if not b.is_ready():
			prog = b.build_progress
			prog_text = "Em construção"
		elif b.upgrading:
			prog = b.upgrade_progress
			prog_text = "Melhorando para o nível 2"
		var inc := b.get_income()
		if float(inc.get("sup", 0.0)) > 0.0:
			info_lines.append("Renda: +%s Suprimentos/s" % _num(float(inc.get("sup", 0.0))))
		if float(inc.get("ene", 0.0)) > 0.0:
			info_lines.append("Renda: +%s Energia/s" % _num(float(inc.get("ene", 0.0))))
		var role := str(b.def.get("role", ""))
		if role == "production":
			info_lines.append("Fila: %d/%d" % [b.queue.size(), Balance.QUEUE_MAX])
			hint = "Clique direito no mapa define o ponto de reunião."
		elif role == "tech":
			info_lines.append("Pesquisas: %d/%d" % [b.research_queue.size(), Balance.RESEARCH_QUEUE_MAX])
		if b.upgrading and (not b.queue.is_empty() or not b.research_queue.is_empty()):
			info_lines.append("Produção pausada durante a melhoria.")
	elif e is BaseHub:
		var h := e as BaseHub
		sub = "Nível %d/%d" % [h.level, h.get_max_level()] + (" · Base principal" if h.is_main else " · Expansão")
		if not h.is_ready():
			prog = h.build_progress
			prog_text = "Em construção"
		elif h.upgrading:
			prog = h.upgrade_progress
			prog_text = "Subindo para o nível %d" % (h.level + 1)
		var inc2 := h.get_income()
		info_lines.append("Renda base: +%s S/s · +%s E/s" % [_num(float(inc2.get("sup", 0.0))), _num(float(inc2.get("ene", 0.0)))])
		info_lines.append("Slots: %d/%d ocupados · Pop +%d" % [h.get_unlocked_slot_count() - h.get_free_slots().size(), h.get_unlocked_slot_count(), h.get_pop_contribution()])
		hint = "Clique direito no mapa define o ponto de reunião."
	elif e is Turret:
		var t := e as Turret
		sub = "Nível %d · Torreta" % t.tier
		if not t.is_ready():
			prog = t.build_progress
			prog_text = "Em construção"
		elif t.upgrading:
			prog = t.upgrade_progress
			prog_text = "Melhorando"
		var w: Dictionary = t.weapon
		if not w.is_empty():
			info_lines.append("Dano %.0f/s · Alcance %d" % [float(w.get("damage", 0.0)) / maxf(float(w.get("cooldown", 1.0)), 0.05), int(float(w.get("range", 0.0)))])
	if rel != "":
		sub = rel + ((" · " + p.player_name) if p != null else "")
		_s_sub.add_theme_color_override("font_color", rel_col)
	else:
		_s_sub.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	_s_sub.text = sub
	_s_bar.set_values(e.get_hp_ratio(), e.get_shield_ratio() if e.max_shield > 0.0 else -1.0)
	if _s_hp != null:
		var hp_txt := "%s / %s" % [UITheme.fmt_int(e.hp), UITheme.fmt_int(e.max_hp)]
		if _s_hp.text != hp_txt:
			_s_hp.text = hp_txt
	_s_info.text = "\n".join(info_lines)
	_s_prog_box.visible = prog >= 0.0
	if prog >= 0.0:
		_s_prog_label.text = prog_text
		_s_prog_bar.set_progress(prog, UITheme.WARN, "%d%%" % int(prog * 100.0))
	_s_hint.text = hint if own else ""
	# filas
	if e is Building and own:
		var bb := e as Building
		for i in _prod_slots.size():
			var s := _prod_slots[i]
			if i < bb.queue.size():
				var it: Dictionary = bb.queue[i]
				var uid := str(it.get("unit_id", ""))
				var ud := GameDB.get_unit(bb.faction_id, uid)
				var cls := str(ud.get("class", "infantry"))
				var pr := bb.get_queue_progress() if i == 0 else 0.0
				var tip := "%s%s\nClique para cancelar (reembolso total)" % [str(ud.get("name", uid)), (" — %d%%" % int(pr * 100.0)) if i == 0 else " — na fila"]
				s.set_item(cls, p.color if p != null else UITheme.TEXT, pr, tip)
			else:
				s.set_empty()
		for i in _res_slots.size():
			var s2 := _res_slots[i]
			if i < bb.research_queue.size():
				var rit: Dictionary = bb.research_queue[i]
				var rid := str(rit.get("upgrade_id", ""))
				var rd := GameDB.get_upgrade(bb.faction_id, rid)
				var rpr := bb.get_research_progress() if i == 0 else 0.0
				var rtip := "%s\n%s\nClique para cancelar (reembolso total)" % [str(rd.get("name", rid)), str(rd.get("desc", ""))]
				s2.set_item("research", Color(0.75, 0.55, 1.0), rpr, rtip)
			else:
				s2.set_empty()
	# botões
	for i in _action_btns.size():
		if i < opts.size():
			_action_btns[i].visible = true
			_action_btns[i].apply_option(opts[i])
		else:
			_action_btns[i].visible = false


func _on_action_pressed(idx: int) -> void:
	if _struct == null or not is_instance_valid(_struct) or not _struct.alive:
		return
	if idx >= _action_btns.size():
		return
	var opt: Dictionary = _action_btns[idx].option
	if opt.is_empty():
		return
	if not bool(opt.get("enabled", true)):
		Sfx.play_ui("ui_error")
		var reason := str(opt.get("reason", ""))
		if reason != "":
			toast_requested.emit(reason, "warn")
		return
	option_requested.emit(str(opt.get("id", "")), opt.get("payload", null))


func _on_queue_pressed(idx: int, research: bool) -> void:
	if _struct == null or not is_instance_valid(_struct) or not (_struct is Building):
		return
	var b := _struct as Building
	var r: Dictionary
	if research:
		if idx >= b.research_queue.size():
			return
		r = Commands.cancel_research(game, local_id, b, idx)
	else:
		if idx >= b.queue.size():
			return
		r = Commands.cancel_train(game, local_id, b, idx)
	if bool(r.get("ok", false)):
		Sfx.play_ui("ui_click")
		toast_requested.emit("Cancelado — reembolso total", "info")
	else:
		Sfx.play_ui("ui_error")
		toast_requested.emit(str(r.get("reason", "Não foi possível cancelar")), "warn")


# ------------------------------------------------------------------ outros

func _refresh_other(e: Entity) -> void:
	var sig := "o|%d" % e.entity_id
	if _mode != "other" or sig != _sig:
		_mode = "other"
		_sig = sig
		_clear_body()
		_s_name = UITheme.make_label("", 19, UITheme.TEXT)
		_body.add_child(_s_name)
		_s_info = UITheme.make_label("", 14, UITheme.TEXT_DIM)
		_s_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_s_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.add_child(_s_info)
	_s_name.text = e.display_name if e.display_name != "" else "Objeto"
	var txt := ""
	if e is CapturePoint:
		var cp := e as CapturePoint
		var own_p := game.get_player(cp.owner_id)
		txt = "Ponto de captura · Dono: %s\nUse infantaria para capturar." % (own_p.player_name if own_p != null else "ninguém")
	elif e is ExpansionSite:
		txt = "Local de expansão. Envie unidades e construa uma base para ganhar população, renda e slots."
	_s_info.text = txt


static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(v))
	return ("%.1f" % v).replace(".", ",")


## Estilo de "ladrilho" do painel (cartões e filas): vidro leve, sem borda; ativo = fio de destaque embaixo.
static func _tile_styles(c: Button) -> void:
	var n := StyleBoxFlat.new()
	n.bg_color = Color(1, 1, 1, 0.045)
	n.set_corner_radius_all(2)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(1, 1, 1, 0.09)
	var p := h.duplicate() as StyleBoxFlat
	p.bg_color = Color(UITheme.ACCENT, 0.16)
	for st in [["normal", n], ["hover", h], ["pressed", p], ["hover_pressed", p], ["focus", StyleBoxEmpty.new()]]:
		c.add_theme_stylebox_override(st[0], st[1])


static func _caps_font(weight: int = 500) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = MenuStyle.display(weight, 106)
	f.spacing_glyph = 2
	return f
