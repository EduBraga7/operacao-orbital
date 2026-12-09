class_name HudEndScreen
extends Control
## Tela de fim de partida: banner VITÓRIA/DERROTA + tabela de estatísticas por jogador + botões. OWNER: agente ui-hud.
## Formato de `stats`: ver Game.end_match (duration, mode, map, winning_team, players[{id,name,faction,commander,team,
## color,is_ai,alive,local,stats{...}}]).

signal play_again_requested
signal main_menu_requested

const COLUMNS: Array = [
	["Jogador", 0, ""],
	["Equipe", 64, "team"],
	["Unid. criadas", 92, "units_built"],
	["Unid. perdidas", 96, "units_lost"],
	["Abates", 66, "kills"],
	["Prédios", 66, "buildings_built"],
	["Perdidos", 70, "buildings_lost"],
	["Suprimentos", 96, "supplies_gathered"],
	["Energia", 76, "energy_gathered"],
	["Dano", 76, "damage_dealt"],
	["Poderes", 62, "powers_used"],
]


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Constrói e exibe. spectator: sem jogador humano (mostra só o vencedor).
func present(won: bool, winning_team: int, stats: Dictionary, spectator: bool, local_team: int) -> void:
	for c in get_children():
		c.queue_free()
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.01, 0.03, 0.74)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PanelAccent"
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	# --- banner
	var banner_text := ""
	var banner_color := UITheme.ACCENT
	var sub_text := ""
	var plist: Array = stats.get("players", [])
	var winners: Array[String] = []
	for pd in plist:
		var d: Dictionary = pd
		if int(d.get("team", -2)) == winning_team:
			winners.append(str(d.get("name", "?")))
	if spectator:
		banner_text = "FIM DE PARTIDA"
		banner_color = UITheme.WARN
		if winning_team >= 0 and not winners.is_empty():
			sub_text = "Vitória de %s" % ", ".join(winners)
		else:
			sub_text = "A partida terminou sem vencedor"
	elif won:
		banner_text = "VITÓRIA"
		banner_color = UITheme.GOOD
		sub_text = "Missão cumprida, Comandante."
	else:
		banner_text = "DERROTA"
		banner_color = UITheme.DANGER
		if winning_team >= 0 and not winners.is_empty() and winning_team != local_team:
			sub_text = "Vencedor: %s" % ", ".join(winners)
		else:
			sub_text = "Sua base foi perdida."
	var banner := Label.new()
	banner.text = banner_text
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bf := FontVariation.new()
	bf.base_font = MenuStyle.display(200, 112)
	bf.spacing_glyph = 18
	banner.add_theme_font_override("font", bf)
	banner.add_theme_font_size_override("font_size", 88)
	banner.add_theme_color_override("font_color", banner_color.lerp(Color.WHITE, 0.35))
	banner.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	col.add_child(banner)
	var sub := UITheme.make_label(sub_text, 20, UITheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	col.add_child(sub)
	var meta := "%s · %s · duração %s" % [_mode_name(str(stats.get("mode", ""))), _map_name(str(stats.get("map", ""))), C.fmt_time(float(stats.get("duration", 0.0)))]
	col.add_child(UITheme.make_label(meta, 14, UITheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER))
	col.add_child(HSeparator.new())

	# --- tabela
	var grid := GridContainer.new()
	grid.columns = COLUMNS.size()
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	col.add_child(grid)
	for cdef in COLUMNS:
		var h := UITheme.make_label(str(cdef[0]), 13, UITheme.TEXT_DIM, HORIZONTAL_ALIGNMENT_LEFT if int(cdef[1]) == 0 else HORIZONTAL_ALIGNMENT_RIGHT)
		if int(cdef[1]) > 0:
			h.custom_minimum_size = Vector2(float(cdef[1]), 0)
		else:
			h.custom_minimum_size = Vector2(240, 0)
		grid.add_child(h)
	for pd in plist:
		var d: Dictionary = pd
		var st: Dictionary = d.get("stats", {})
		var pcol: Color = d.get("color", Color.WHITE)
		var is_win := int(d.get("team", -2)) == winning_team
		# célula do jogador
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 8)
		var sw := ColorRect.new()
		sw.color = pcol
		sw.custom_minimum_size = Vector2(10, 18)
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(sw)
		var fid := str(d.get("faction", ""))
		var fshort := str(GameDB.get_faction(fid).get("short", fid.to_upper()))
		var nm := "%s (%s)" % [str(d.get("name", "?")), fshort]
		if bool(d.get("local", false)):
			nm += " — você"
		var nl := UITheme.make_label(nm, 15, UITheme.GOOD if is_win else UITheme.TEXT)
		nl.clip_text = true
		nl.custom_minimum_size = Vector2(210, 0)
		cell.add_child(nl)
		grid.add_child(cell)
		for i in range(1, COLUMNS.size()):
			var key := str(COLUMNS[i][2])
			var txt := ""
			if key == "team":
				txt = "Eq. %d" % (int(d.get("team", 0)) + 1) if int(d.get("team", 0)) < 90 else "Horda"
			else:
				txt = UITheme.fmt_int(float(st.get(key, 0)))
			var l := UITheme.make_label(txt, 15, UITheme.GOOD if (is_win and key == "team") else UITheme.TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
			l.custom_minimum_size = Vector2(float(COLUMNS[i][1]), 0)
			grid.add_child(l)
	col.add_child(HSeparator.new())

	# --- botões
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	var again := Button.new()
	again.text = "Jogar novamente"
	again.theme_type_variation = &"ButtonPrimary"
	again.custom_minimum_size = Vector2(210, 46)
	again.add_theme_font_size_override("font_size", 18)
	again.pressed.connect(func() -> void:
		Sfx.play_ui("ui_click")
		play_again_requested.emit()
	)
	row.add_child(again)
	var menu := Button.new()
	menu.text = "Menu principal"
	menu.custom_minimum_size = Vector2(210, 46)
	menu.add_theme_font_size_override("font_size", 18)
	menu.pressed.connect(func() -> void:
		Sfx.play_ui("ui_click")
		main_menu_requested.emit()
	)
	row.add_child(menu)

	visible = true
	modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 1.0, 0.7)


static func _mode_name(mode_id: String) -> String:
	var m: Dictionary = GameDB.get_mode(mode_id)
	return str(m.get("name", mode_id))


static func _map_name(map_id: String) -> String:
	var m: Dictionary = GameDB.get_map(map_id)
	return str(m.get("name", map_id))
