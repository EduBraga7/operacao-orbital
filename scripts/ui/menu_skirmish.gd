class_name MenuSkirmish
extends Control
## Tela de configuração de Escaramuça e de Resistência (survival). OWNER: agente ui-menus.
## `build_cfg()` devolve o Dictionary consumido por MenuMatch; `start_requested` é emitido ao clicar em Iniciar.

signal back_requested
signal start_requested(cfg: Dictionary)

const MAX_SLOTS := 4

var survival: bool = false

var _maps: Array[String] = []
var _map_id: String = ""
var _map_buttons: Dictionary = {}
var _preview: MenuMapPreview
var _map_title: Label
var _map_desc: Label
var _map_info: Label
var _mode_opt: OptionButton
var _mode_desc: Label
var _count_opt: OptionButton
var _rows: Array[MenuPlayerRow] = []
var _res_opt: OptionButton
var _fog_chk: CheckBox
var _spec_chk: CheckBox
var _horde_opt: OptionButton
var _waves_opt: OptionButton
var _error_label: Label
var _start_btn: Button
var _last_colors: Array[int] = []
var _refreshing: bool = false


func _init(p_survival: bool = false) -> void:
	survival = p_survival
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_maps = MenuMatch.selectable_maps()
	_build_ui()
	if not _maps.is_empty():
		_select_map(_maps[0])
	_refresh()


func request_back() -> void:
	back_requested.emit()


func focus_first() -> void:
	if _start_btn != null:
		_start_btn.grab_focus()


# ----------------------------------------------------------------------- UI

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", MenuStyle.MARGIN_X)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 0)
	margin.add_child(root)
	root.add_child(MenuKit.header("Resistência" if survival else "Escaramuça", "Configurar operação" if survival else "Configurar partida"))

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 20)
	root.add_child(cols)

	# ---- coluna do mapa
	var left := MenuKit.panel()
	left.custom_minimum_size.x = 470
	cols.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	left.add_child(lv)
	lv.add_child(MenuKit.section("Mapa"))
	var group := ButtonGroup.new()
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	lv.add_child(grid)
	for mid in _maps:
		var md: Dictionary = GameDB.get_map(mid)
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = "%s\n%d jog. · %s" % [md.get("name", mid), int(md.get("max_players", 2)), MenuKit.biome_label(str(md.get("biome", "")))]
		b.custom_minimum_size = Vector2(200, 54)
		b.add_theme_font_size_override("font_size", 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_ALL
		MenuKit.hook_sounds(b)
		b.pressed.connect(_select_map.bind(mid))
		grid.add_child(b)
		_map_buttons[mid] = b
	var pc := CenterContainer.new()
	lv.add_child(pc)
	_preview = MenuMapPreview.new()
	_preview.custom_minimum_size = Vector2(270, 270)
	pc.add_child(_preview)
	_map_title = MenuStyle.caps("", 22, MenuStyle.INK, 400, 4)
	lv.add_child(_map_title)
	_map_info = MenuKit.label("", 13, MenuStyle.ACCENT)
	lv.add_child(_map_info)
	_map_desc = MenuKit.wrap_label("", 13)
	lv.add_child(_map_desc)
	var legend := MenuKit.label("◆ recursos   ◯ expansões   ◎ pontos de controle   ● bases", 11, MenuStyle.INK_FAINT)
	lv.add_child(legend)

	# ---- coluna de configurações
	var right := MenuKit.panel()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 10)
	scroll.add_child(rv)

	if survival:
		var sv := GameDB.get_mode("survival")
		rv.add_child(MenuKit.wrap_label(str(sv.get("desc", "")), 14))
		var hitems: Array = [["Aleatória por onda", ""]]
		for fid in GameDB.get_faction_ids():
			hitems.append([MenuKit.faction_short(fid) + " — " + str(GameDB.get_faction(fid).get("name", fid)), fid])
		_horde_opt = MenuKit.option(hitems, "")
		rv.add_child(MenuKit.field("Facção da horda", _horde_opt, 150))
		var witems: Array = []
		for w in MenuMatch.WAVE_OPTIONS:
			witems.append(["%d ondas" % w, w])
		_waves_opt = MenuKit.option(witems, 12)
		rv.add_child(MenuKit.field("Duração", _waves_opt, 150))
	else:
		var mitems: Array = []
		for m in MenuMatch.skirmish_modes():
			mitems.append([str((m as Dictionary).get("name", "")), str((m as Dictionary).get("id", ""))])
		_mode_opt = MenuKit.option(mitems)
		_mode_opt.item_selected.connect(func(_i: int) -> void: _on_mode())
		rv.add_child(MenuKit.field("Modo de jogo", _mode_opt, 150))
		_mode_desc = MenuKit.wrap_label("", 13)
		rv.add_child(_mode_desc)
		_on_mode()

	_count_opt = MenuKit.option([])
	_count_opt.item_selected.connect(func(_i: int) -> void: _on_count())
	rv.add_child(MenuKit.field("Aliados da IA" if survival else "Jogadores", _count_opt, 150))
	rv.add_child(MenuKit.hsep())
	rv.add_child(MenuKit.section("Comandantes"))
	for i in MAX_SLOTS:
		var row := MenuPlayerRow.new(i, survival)
		row.changed.connect(_refresh)
		row.human_chosen.connect(_on_human_chosen)
		row.color_chosen.connect(_on_color_chosen)
		rv.add_child(row)
		_rows.append(row)
		_last_colors.append(i)
	rv.add_child(MenuKit.hsep())

	var opts := HBoxContainer.new()
	opts.add_theme_constant_override("separation", 14)
	rv.add_child(opts)
	var ritems: Array = []
	for r in MenuMatch.RESOURCE_LEVELS:
		var res: Dictionary = Balance.START_RES.get(r[1], {})
		ritems.append(["%s (%s)" % [r[0], C.fmt_cost(res)], r[1]])
	_res_opt = MenuKit.option(ritems, "normal")
	opts.add_child(MenuKit.field("Recursos iniciais", _res_opt, 0))
	_fog_chk = CheckBox.new()
	_fog_chk.text = "Névoa de guerra"
	_fog_chk.button_pressed = true
	_fog_chk.focus_mode = Control.FOCUS_ALL
	MenuKit.hook_sounds(_fog_chk)
	opts.add_child(_fog_chk)
	if not survival:
		_spec_chk = CheckBox.new()
		_spec_chk.text = "Assistir IA vs IA"
		_spec_chk.tooltip_text = "Todos os jogadores viram IA e você observa a partida com a câmera livre."
		_spec_chk.focus_mode = Control.FOCUS_ALL
		MenuKit.hook_sounds(_spec_chk)
		_spec_chk.toggled.connect(_on_spectator)
		opts.add_child(_spec_chk)

	# ---- rodapé
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	root.add_child(MenuKit.spacer(14))
	root.add_child(foot)
	foot.add_child(MenuKit.back_button(request_back))
	_error_label = MenuKit.label("", 14, Color(1.0, 0.55, 0.5))
	_error_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(_error_label)
	_start_btn = MenuKit.primary_button("Iniciar operação", _on_start)
	foot.add_child(_start_btn)

	# valores iniciais dos slots
	var defaults := ["cet", "cx", "vs", "cet"]
	for i in MAX_SLOTS:
		var cfg := {"name": "Comandante" if i == 0 else "IA %d" % i, "faction": defaults[i], "is_ai": i != 0,
			"team": 0 if survival else (i % 2), "color_idx": i, "ai_difficulty": "normal"}
		_rows[i].set_cfg(cfg)


# ------------------------------------------------------------------ eventos

func _select_map(mid: String) -> void:
	_map_id = mid
	var md: Dictionary = GameDB.get_map(mid)
	if _map_buttons.has(mid):
		(_map_buttons[mid] as Button).set_pressed_no_signal(true)
	_preview.set_map(md)
	_map_title.text = str(md.get("name", mid)).to_upper()
	_map_desc.text = str(md.get("desc", ""))
	var rec: String = str(md.get("recommended", ""))
	_map_info.text = "%s · até %d jogadores%s" % [MenuKit.biome_label(str(md.get("biome", ""))), int(md.get("max_players", 2)),
		(" · Recomendado: " + rec) if rec != "" else ""]
	# opções de quantidade de jogadores
	var maxp: int = int(md.get("max_players", 2))
	if _count_opt == null:
		return
	var prev: int = int(MenuKit.option_value(_count_opt)) if _count_opt.item_count > 0 else 0
	_count_opt.clear()
	var items: Array = []
	if survival:
		for n in range(1, mini(maxp, MenuMatch.SURVIVAL_MAX_PLAYERS) + 1):
			items.append([("Sozinho" if n == 1 else "%d jogadores (você + %d IA)" % [n, n - 1]), n])
	else:
		for n in range(2, maxp + 1):
			items.append(["%d jogadores" % n, n])
	for i in items.size():
		_count_opt.add_item(str(items[i][0]))
		_count_opt.set_item_metadata(i, items[i][1])
	var want: int = prev if (prev > 0 and _has_count(prev)) else (1 if survival else MenuMatch.default_player_count(md))
	MenuKit.select_value(_count_opt, want)
	if _count_opt.selected < 0 and _count_opt.item_count > 0:
		_count_opt.select(0)
	_apply_default_teams()
	_refresh()


func _has_count(n: int) -> bool:
	for i in _count_opt.item_count:
		if _count_opt.get_item_metadata(i) == n:
			return true
	return false


func _on_mode() -> void:
	var m: Dictionary = GameDB.get_mode(str(MenuKit.option_value(_mode_opt)))
	_mode_desc.text = str(m.get("desc", ""))


func _on_count() -> void:
	_apply_default_teams()
	_refresh()


func _apply_default_teams() -> void:
	if survival or _count_opt == null or _count_opt.selected < 0:
		return
	var n: int = int(MenuKit.option_value(_count_opt))
	for i in MAX_SLOTS:
		_rows[i].set_team(MenuMatch.default_team(i, n))


func _on_human_chosen(row: MenuPlayerRow) -> void:
	for r in _rows:
		if r != row and r.is_human():
			r.set_human(false)


func _on_color_chosen(row: MenuPlayerRow) -> void:
	var now: int = row.get_color_idx()
	for r in _rows:
		if r != row and r.get_color_idx() == now:
			r.set_color_idx(_last_colors[row.slot_index])
			_last_colors[r.slot_index] = r.get_color_idx()
	_last_colors[row.slot_index] = now


func _on_spectator(on: bool) -> void:
	for r in _rows:
		r.set_spectator_lock(on)
	if not on:
		# volta a ter um humano no slot 1
		var any_h := false
		for i in _visible_count():
			if _rows[i].is_human():
				any_h = true
		if not any_h:
			_rows[0].set_human(true)
	_refresh()


func _visible_count() -> int:
	if _count_opt == null or _count_opt.selected < 0:
		return 2
	return int(MenuKit.option_value(_count_opt))


func _refresh() -> void:
	if _refreshing or _rows.is_empty():
		return
	_refreshing = true
	var n: int = _visible_count()
	for i in MAX_SLOTS:
		_rows[i].visible = i < n
	var cols: Array[Color] = []
	for i in MAX_SLOTS:
		cols.append(C.player_color(_rows[i].get_color_idx()))
	_preview.set_slots(cols, n)
	var errs := MenuMatch.validate(build_cfg())
	_error_label.text = errs[0] if not errs.is_empty() else ""
	_start_btn.disabled = not errs.is_empty()
	_refreshing = false


## Configuração atual da tela (formato de MenuMatch).
func build_cfg() -> Dictionary:
	var players: Array = []
	var n: int = _visible_count()
	for i in n:
		players.append(_rows[i].get_cfg())
	var cfg := {
		"map_id": _map_id,
		"mode_id": "survival" if survival else str(MenuKit.option_value(_mode_opt)),
		"players": players,
		"fog": _fog_chk.button_pressed,
		"resources": str(MenuKit.option_value(_res_opt)),
		"spectator": (_spec_chk != null and _spec_chk.button_pressed),
	}
	if survival:
		cfg["waves"] = int(MenuKit.option_value(_waves_opt))
		cfg["horde"] = str(MenuKit.option_value(_horde_opt))
	return cfg


func _on_start() -> void:
	var cfg := build_cfg()
	var errs := MenuMatch.validate(cfg)
	if not errs.is_empty():
		_error_label.text = errs[0]
		Sfx.play_ui("ui_error")
		return
	start_requested.emit(cfg)


## Usado em testes: seleciona mapa pelo id.
func select_map(mid: String) -> void:
	_select_map(mid)


func set_player_count(n: int) -> void:
	MenuKit.select_value(_count_opt, n)
	_on_count()


func get_row(i: int) -> MenuPlayerRow:
	return _rows[i]


func set_mode(mode_id: String) -> void:
	if _mode_opt != null:
		MenuKit.select_value(_mode_opt, mode_id)
		_on_mode()
		_refresh()
