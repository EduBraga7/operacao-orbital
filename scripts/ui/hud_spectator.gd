class_name HudSpectator
extends PanelContainer
## Painel do modo espectador (sem jogador humano): recursos de todos os jogadores + estado das IAs. OWNER: agente ui-hud.

var game: Game = null
var _rows: Dictionary = {}
var _col: VBoxContainer = null


func setup(p_game: Game) -> void:
	game = p_game
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	offset_left = 8.0
	offset_top = 54.0
	custom_minimum_size = Vector2(330, 0)
	add_theme_stylebox_override("panel", UITheme.box(Color(0.03, 0.055, 0.09, 0.86), UITheme.BORDER, 1, 6, 10.0, 8.0))
	mouse_filter = Control.MOUSE_FILTER_STOP
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 6)
	add_child(_col)
	var head := UITheme.make_label("MODO ESPECTADOR", 14, UITheme.WARN)
	_col.add_child(head)
	var hint := UITheme.make_label("WASD move a câmera · roda do mouse aproxima · Esc abre o menu", 11, UITheme.TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_col.add_child(hint)
	_col.add_child(HSeparator.new())
	for p in game.players:
		if p.team == C.HORDE_TEAM and not _is_horde_visible():
			continue
		_add_row(p)
	refresh()


func _is_horde_visible() -> bool:
	return true


func _add_row(p: PlayerState) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	_col.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	var sw := ColorRect.new()
	sw.color = p.color
	sw.custom_minimum_size = Vector2(8, 16)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(sw)
	var name_l := UITheme.make_label("", 14, UITheme.TEXT)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.clip_text = true
	head.add_child(name_l)
	var res_l := UITheme.make_label("", 13, UITheme.SUPPLY, HORIZONTAL_ALIGNMENT_RIGHT)
	head.add_child(res_l)
	var info_l := UITheme.make_label("", 11, UITheme.TEXT_DIM)
	info_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info_l)
	_rows[p.id] = {"name": name_l, "res": res_l, "info": info_l}


func refresh() -> void:
	if game == null:
		return
	for p in game.players:
		if not _rows.has(p.id):
			continue
		var r: Dictionary = _rows[p.id]
		var fshort := str(p.faction.get("short", p.faction_id.to_upper()))
		var state := "" if p.alive else " (derrotado)"
		(r["name"] as Label).text = "%s · %s · Eq.%d%s" % [p.player_name, fshort, p.team + 1, state]
		(r["res"] as Label).text = "%s S  %s E  %d/%d" % [UITheme.fmt_int(p.supplies), UITheme.fmt_int(p.energy), p.pop, p.pop_cap]
		var dbg := ""
		for ai in game.ai_directors:
			if is_instance_valid(ai) and ai.player != null and ai.player.id == p.id:
				dbg = ai.get_debug_state()
				break
		var units := game.get_units(p.id).size()
		var structs := game.get_structures(p.id).size()
		var line := "Unidades %d · Estruturas %d · +%s S/s +%s E/s" % [units, structs, ("%.1f" % p.supply_rate).replace(".", ","), ("%.1f" % p.energy_rate).replace(".", ",")]
		if dbg != "":
			line += "\n" + dbg
		var info := r["info"] as Label
		if info.text != line:
			info.text = line
