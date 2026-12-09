class_name MenuPlayerRow
extends PanelContainer
## Linha de configuração de um jogador (Escaramuça/Resistência). OWNER: agente ui-menus.

signal changed
signal human_chosen(row: MenuPlayerRow)
signal color_chosen(row: MenuPlayerRow)

var slot_index: int = 0
## Resistência: sem seleção de equipe, só o slot 0 pode ser humano.
var survival: bool = false
var spectator_lock: bool = false

var _chip: ColorRect
var _name: LineEdit
var _type: OptionButton
var _diff: OptionButton
var _faction: OptionButton
var _commander: OptionButton
var _team: OptionButton
var _color: OptionButton
var _info: Label
var _team_box: Control
var _building: bool = true


func _init(p_index: int = 0, p_survival: bool = false) -> void:
	slot_index = p_index
	survival = p_survival
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.035)
	sb.set_corner_radius_all(2)
	sb.set_content_margin_all(10)
	sb.content_margin_left = 14
	add_theme_stylebox_override("panel", sb)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build()
	_building = false
	_refresh_commanders()
	_refresh_visibility()


func _build() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	# linha 1
	var h1 := HBoxContainer.new()
	h1.add_theme_constant_override("separation", 8)
	v.add_child(h1)
	_chip = ColorRect.new()
	_chip.custom_minimum_size = Vector2(3, 32)
	h1.add_child(_chip)
	var num := MenuStyle.caps("%02d" % (slot_index + 1), 20, MenuStyle.INK, 300, 2)
	num.custom_minimum_size.x = 34
	h1.add_child(num)
	_name = LineEdit.new()
	_name.custom_minimum_size = Vector2(170, 32)
	_name.max_length = 20
	_name.text = "Jogador %d" % (slot_index + 1)
	_name.text_changed.connect(func(_t: String) -> void: _emit_changed())
	h1.add_child(_name)
	_type = MenuKit.option([["Humano", false], ["IA", true]], true)
	_type.custom_minimum_size.x = 100
	_type.item_selected.connect(_on_type)
	h1.add_child(_type)
	var dl := MenuKit.label("Dificuldade", 13, MenuStyle.INK_DIM)
	h1.add_child(dl)
	var diffs: Array = []
	for d in C.DIFFICULTIES:
		diffs.append([C.DIFFICULTY_LABELS.get(d, d), d])
	_diff = MenuKit.option(diffs, "normal")
	_diff.custom_minimum_size.x = 100
	_diff.item_selected.connect(func(_i: int) -> void: _emit_changed())
	h1.add_child(_diff)
	_diff.set_meta("caption", dl)
	# linha 2
	var h2 := HBoxContainer.new()
	h2.add_theme_constant_override("separation", 8)
	v.add_child(h2)
	var fitems: Array = []
	for fid in GameDB.get_faction_ids():
		fitems.append([MenuKit.faction_short(fid) + " — " + str(GameDB.get_faction(fid).get("name", fid)), fid])
	fitems.append(["Aleatória", "random"])
	_faction = MenuKit.option(fitems)
	_faction.custom_minimum_size.x = 150
	_faction.fit_to_longest_item = false
	_faction.item_selected.connect(func(_i: int) -> void:
		_refresh_commanders()
		_emit_changed())
	h2.add_child(_faction)
	_commander = MenuKit.option([["—", ""]])
	_commander.custom_minimum_size.x = 210
	_commander.item_selected.connect(func(_i: int) -> void:
		_update_info()
		_emit_changed())
	h2.add_child(_commander)
	_team_box = HBoxContainer.new()
	h2.add_child(_team_box)
	var tl := MenuKit.label("Equipe", 13, MenuStyle.INK_DIM)
	_team_box.add_child(tl)
	var titems: Array = []
	for t in 4:
		titems.append(["Equipe %d" % (t + 1), t])
	_team = MenuKit.option(titems, 0)
	_team.item_selected.connect(func(_i: int) -> void: _emit_changed())
	_team_box.add_child(_team)
	var cl := MenuKit.label("Cor", 13, MenuStyle.INK_DIM)
	h2.add_child(cl)
	var citems: Array = []
	for i in C.PLAYER_COLORS.size():
		citems.append([C.COLOR_NAMES[i], i])
	_color = MenuKit.option(citems, slot_index)
	_color.item_selected.connect(func(_i: int) -> void:
		_update_chip()
		color_chosen.emit(self)
		_emit_changed())
	h2.add_child(_color)
	# info
	_info = MenuKit.wrap_label("", 12, MenuStyle.INK_DIM)
	v.add_child(_info)
	_update_chip()


func _emit_changed() -> void:
	if not _building:
		changed.emit()


func _on_type(_i: int) -> void:
	if not bool(MenuKit.option_value(_type)):
		human_chosen.emit(self)
	_refresh_visibility()
	_emit_changed()


func _refresh_visibility() -> void:
	var is_ai: bool = bool(MenuKit.option_value(_type))
	_diff.visible = is_ai
	(_diff.get_meta("caption") as Control).visible = is_ai
	_team_box.visible = not survival
	if survival:
		# Resistência: slot 0 humano; demais são aliados da IA
		_type.disabled = true
	else:
		_type.disabled = spectator_lock
	if spectator_lock and not is_ai:
		MenuKit.select_value(_type, true)


func _refresh_commanders() -> void:
	if _commander == null:
		return
	var fid: String = str(MenuKit.option_value(_faction))
	_commander.clear()
	if fid == "random":
		_commander.add_item("Comandante aleatório")
		_commander.set_item_metadata(0, "random")
	else:
		var cmds: Array = GameDB.get_commanders(fid)
		for i in cmds.size():
			var cd: Dictionary = cmds[i]
			_commander.add_item("%s" % str(cd.get("name", cd.get("id", "?"))))
			_commander.set_item_metadata(i, str(cd.get("id", "")))
			_commander.set_item_tooltip(i, commander_tooltip(fid, cd))
		if _commander.item_count > 0:
			_commander.select(0)
	_update_info()


## Texto de dica de um comandante (passiva + nomes dos poderes).
static func commander_tooltip(fid: String, cd: Dictionary) -> String:
	var passive: Dictionary = cd.get("passive", {})
	var names: Array[String] = []
	for pid in cd.get("powers", []):
		var pw: Dictionary = GameDB.get_power(fid, str(pid))
		names.append(str(pw.get("name", pid)))
	return "%s — %s\nPassiva: %s\nPoderes: %s" % [cd.get("name", ""), cd.get("title", ""), passive.get("desc", "—"), ", ".join(names)]


func _update_info() -> void:
	var fid: String = str(MenuKit.option_value(_faction))
	if fid == "random":
		_info.text = "Facção e comandante sorteados ao iniciar a partida."
		_commander.tooltip_text = ""
		_chip.color = C.player_color(int(MenuKit.option_value(_color)))
		return
	var cmd_id: String = str(MenuKit.option_value(_commander))
	var cd: Dictionary = GameDB.get_commander(fid, cmd_id)
	var passive: Dictionary = cd.get("passive", {})
	_info.text = "%s · Passiva: %s" % [cd.get("title", ""), passive.get("desc", "—")]
	_commander.tooltip_text = commander_tooltip(fid, cd)
	_faction.tooltip_text = "%s\nMecânica: %s — %s" % [GameDB.get_faction(fid).get("desc", ""),
		GameDB.get_faction(fid).get("mechanic", {}).get("name", ""), GameDB.get_faction(fid).get("mechanic", {}).get("desc", "")]


func _update_chip() -> void:
	_chip.color = C.player_color(int(MenuKit.option_value(_color)))


# ------------------------------------------------------------------ API pública

func get_cfg() -> Dictionary:
	var is_ai: bool = bool(MenuKit.option_value(_type))
	return {
		"name": _name.text.strip_edges() if _name.text.strip_edges() != "" else "Jogador %d" % (slot_index + 1),
		"faction": str(MenuKit.option_value(_faction)),
		"commander": str(MenuKit.option_value(_commander)),
		"team": 0 if survival else int(MenuKit.option_value(_team)),
		"color_idx": int(MenuKit.option_value(_color)),
		"is_ai": is_ai,
		"ai_difficulty": str(MenuKit.option_value(_diff)),
	}


func set_cfg(d: Dictionary) -> void:
	_building = true
	_name.text = str(d.get("name", _name.text))
	MenuKit.select_value(_type, bool(d.get("is_ai", true)))
	MenuKit.select_value(_faction, str(d.get("faction", "cet")))
	_refresh_commanders()
	if d.has("commander"):
		MenuKit.select_value(_commander, str(d["commander"]))
	MenuKit.select_value(_team, int(d.get("team", 0)))
	MenuKit.select_value(_color, int(d.get("color_idx", slot_index)))
	MenuKit.select_value(_diff, str(d.get("ai_difficulty", "normal")))
	_update_chip()
	_update_info()
	_refresh_visibility()
	_building = false


func set_human(h: bool) -> void:
	_building = true
	MenuKit.select_value(_type, not h)
	_refresh_visibility()
	_building = false


func is_human() -> bool:
	return not bool(MenuKit.option_value(_type))


func get_color_idx() -> int:
	return int(MenuKit.option_value(_color))


func set_color_idx(i: int) -> void:
	_building = true
	MenuKit.select_value(_color, i)
	_update_chip()
	_building = false


func set_team(t: int) -> void:
	_building = true
	MenuKit.select_value(_team, t)
	_building = false


func set_spectator_lock(on: bool) -> void:
	spectator_lock = on
	if on:
		_building = true
		MenuKit.select_value(_type, true)
		_building = false
	_refresh_visibility()
