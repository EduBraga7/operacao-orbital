class_name HudPowers
extends PanelContainer
## Painel esquerdo: comandante (nome/título/passiva) e os 4 Poderes de Líder (F1..F4). OWNER: agente ui-hud.
## Clique: desbloqueia (se bloqueado) ou usa/mira o poder. O estado vem de game.powers.get_power_state(); se o
## PowersSystem ainda não responde, usa um cálculo de reserva a partir de PlayerState + dados da facção.

signal toast_requested(text: String, kind: String)

const KEYS: Array[String] = ["F1", "F2", "F3", "F4"]

var game: Game = null
var player: PlayerState = null

var _name_label: Label = null
var _title_label: Label = null
var _lp_label: Label = null
var _header: Control = null
var _buttons: Array[HudActionButton] = []
var _ids: Array[String] = []
var _prev_cd: Dictionary = {}


func setup(p_game: Game) -> void:
	game = p_game
	player = game.get_local_player()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	offset_left = 24.0
	offset_top = 78.0
	custom_minimum_size = Vector2(236, 0)
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	add_child(col)

	_header = VBoxContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(_header)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(top)
	_name_label = UITheme.make_label("Comandante", 14, UITheme.TEXT)
	var nf := FontVariation.new()
	nf.base_font = MenuStyle.display(500, 100)
	nf.spacing_glyph = 1
	_name_label.add_theme_font_override("font", nf)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_label.clip_text = false
	_name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	top.add_child(_name_label)
	var star := HudIcon.new("lp", UITheme.WARN, 18)
	star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(star)
	_lp_label = UITheme.make_label("0", 16, UITheme.WARN, HORIZONTAL_ALIGNMENT_RIGHT)
	top.add_child(_lp_label)
	_title_label = UITheme.make_label("", 12, UITheme.TEXT_DIM)
	_header.add_child(_title_label)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 6)
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sp)
	var rl := ColorRect.new()
	rl.color = UITheme.ACCENT
	rl.custom_minimum_size = Vector2(32, 2)
	rl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(rl)
	var sp2 := sp.duplicate()
	col.add_child(sp2)

	for i in 4:
		var b := HudActionButton.new(Vector2(236, 48))
		var idx := i
		b.pressed.connect(func() -> void: _on_power_pressed(idx))
		col.add_child(b)
		_buttons.append(b)

	_rebuild_header()
	refresh()


## Ids dos poderes do comandante (PowersSystem; reserva: lista do comandante).
func _power_ids() -> Array[String]:
	var ids: Array[String] = []
	if player == null:
		return ids
	if game.powers != null:
		ids = game.powers.get_player_powers(player.id)
	if ids.is_empty():
		for pid in player.commander.get("powers", []):
			ids.append(str(pid))
	return ids


func _rebuild_header() -> void:
	if player == null:
		return
	var cmd: Dictionary = player.commander
	var fcol: Color = player.faction.get("colors", {}).get("glow", UITheme.ACCENT)
	_name_label.text = str(cmd.get("name", player.player_name)).to_upper()
	_name_label.add_theme_color_override("font_color", fcol.lerp(Color.WHITE, 0.35))
	var fshort := str(player.faction.get("short", player.faction_id.to_upper()))
	_title_label.text = "%s · %s" % [fshort, str(cmd.get("title", ""))]
	var passive: Dictionary = cmd.get("passive", {})
	var mech: Dictionary = player.faction.get("mechanic", {})
	var tip := str(cmd.get("name", ""))
	if str(cmd.get("title", "")) != "":
		tip += " — " + str(cmd.get("title", ""))
	if str(passive.get("desc", "")) != "":
		tip += "\n\nPassiva: " + str(passive.get("desc", ""))
	if not mech.is_empty():
		tip += "\n\n%s (facção): %s" % [str(mech.get("name", "")), str(mech.get("desc", ""))]
	_header.tooltip_text = tip


func refresh() -> void:
	if game == null or player == null:
		return
	_lp_label.text = str(player.leader_points)
	var ids := _power_ids()
	_ids = ids
	for i in _buttons.size():
		var b := _buttons[i]
		if i >= ids.size():
			b.visible = false
			continue
		b.visible = true
		var st := _state(ids[i])
		b.apply_option(_to_option(i, ids[i], st))
		# brilho quando a recarga termina
		var cd := float(st.get("cooldown", 0.0))
		_prev_cd[ids[i]] = cd


## Estado do poder: PowersSystem se responder; senão cálculo de reserva.
func _state(power_id: String) -> Dictionary:
	var st: Dictionary = {}
	if game.powers != null:
		st = game.powers.get_power_state(player.id, power_id)
	if not st.is_empty() and st.has("def"):
		return st
	var def: Dictionary = GameDB.get_power(player.faction_id, power_id)
	var unlocked := bool(player.unlocked_powers.get(power_id, false))
	var cd := float(player.power_cooldowns.get(power_id, 0.0))
	var lp_cost := int(def.get("lp_cost", 1))
	var can_unlock := false
	var unlock_reason := ""
	if not unlocked:
		var need: Dictionary = def.get("requires", {})
		if player.get_tech_level() < int(need.get("hub_level", 1)):
			unlock_reason = "Requer base nível %d" % int(need.get("hub_level", 1))
		elif player.leader_points < lp_cost:
			unlock_reason = "Pontos de Líder insuficientes"
		else:
			can_unlock = true
	var use_reason := ""
	if not unlocked:
		use_reason = "Poder bloqueado"
	elif cd > 0.0:
		use_reason = "Em recarga"
	else:
		use_reason = player.afford_reason(def.get("cost", {}))
	var out := {
		"def": def, "unlocked": unlocked, "can_unlock": can_unlock, "unlock_reason": unlock_reason, "lp_cost": lp_cost,
		"cooldown": cd, "cooldown_total": float(def.get("cooldown", 1.0)), "can_use": unlocked and use_reason == "",
		"use_reason": use_reason, "target": str(def.get("target", "point")),
	}
	return out


func _to_option(i: int, power_id: String, st: Dictionary) -> Dictionary:
	var def: Dictionary = st.get("def", {})
	var unlocked := bool(st.get("unlocked", false))
	var cd := float(st.get("cooldown", 0.0))
	var cd_total := maxf(float(st.get("cooldown_total", def.get("cooldown", 1.0))), 0.1)
	var lp_cost := int(st.get("lp_cost", def.get("lp_cost", 1)))
	var cost: Dictionary = def.get("cost", {})
	var tier := int(def.get("tier", i + 1))
	var accent := Color(1.0, 0.85, 0.4) if bool(def.get("supreme", false)) else UITheme.ACCENT
	var o := {
		"label": str(def.get("name", power_id)), "icon": "power", "tier": tier, "hotkey": KEYS[i] if i < KEYS.size() else "",
		"accent": accent, "enabled": true, "sweep": 0.0, "sweep_text": "", "pulse": false,
	}
	var sub := ""
	if not unlocked:
		var can_unlock := bool(st.get("can_unlock", false))
		o["icon"] = "lock"
		o["enabled"] = can_unlock
		if can_unlock:
			sub = "Desbloquear: %d PL" % lp_cost
			o["pulse"] = true
			o["sub_color"] = UITheme.GOOD
		else:
			var why := str(st.get("unlock_reason", ""))
			sub = "%d PL" % lp_cost if why == "" or why.begins_with("Pontos") else why
			o["sub_color"] = UITheme.TEXT_DIM
			o["reason"] = why
	elif cd > 0.05:
		o["sweep"] = cd / cd_total
		o["sweep_text"] = "%d" % ceili(cd)
		sub = "Em recarga"
		o["sub_color"] = UITheme.TEXT_DIM
		o["enabled"] = false
		o["reason"] = "Em recarga (%d s)" % ceili(cd)
	else:
		var can_use := bool(st.get("can_use", false))
		sub = C.fmt_cost(cost) if not _cost_zero(cost) else "Pronto"
		if can_use:
			o["sub_color"] = UITheme.GOOD if _cost_zero(cost) else UITheme.WARN
		else:
			o["enabled"] = false
			o["reason"] = str(st.get("use_reason", ""))
			o["sub_color"] = UITheme.DANGER
	o["sublabel"] = sub
	o["tooltip"] = _tooltip(def, st, i)
	return o


static func _cost_zero(cost: Dictionary) -> bool:
	return int(cost.get("sup", 0)) == 0 and int(cost.get("ene", 0)) == 0


func _tooltip(def: Dictionary, st: Dictionary, i: int) -> String:
	var lines: Array[String] = []
	var tier_name := "Poder Supremo" if bool(def.get("supreme", false)) else "Poder de nível %d" % int(def.get("tier", i + 1))
	lines.append("%s  [%s]" % [str(def.get("name", "")), KEYS[i] if i < KEYS.size() else ""])
	lines.append(tier_name)
	lines.append(str(def.get("desc", "")))
	lines.append("")
	if not bool(st.get("unlocked", false)):
		lines.append("Desbloqueio: %d Ponto(s) de Líder" % int(def.get("lp_cost", 1)))
		var need: Dictionary = def.get("requires", {})
		if int(need.get("hub_level", 1)) > 1:
			lines.append("Requer base nível %d" % int(need.get("hub_level", 1)))
		lines.append("Clique para desbloquear.")
	else:
		var cost: Dictionary = def.get("cost", {})
		if not _cost_zero(cost):
			lines.append("Custo: %s" % UITheme.fmt_cost_long(cost))
		lines.append("Recarga: %d s" % int(def.get("cooldown", 0)))
		if str(def.get("target", "point")) == "point":
			lines.append("Clique e depois no mapa para escolher o alvo.")
		else:
			lines.append("Uso imediato.")
	return "\n".join(lines)


func _on_power_pressed(i: int) -> void:
	if game == null or player == null or i >= _ids.size():
		return
	var pid := _ids[i]
	var st := _state(pid)
	var def: Dictionary = st.get("def", {})
	if not bool(st.get("unlocked", false)):
		var r := Commands.unlock_power(game, player.id, pid)
		if bool(r.get("ok", false)):
			Sfx.play_ui("ui_click")
			toast_requested.emit("Poder desbloqueado: %s" % str(def.get("name", pid)), "good")
		else:
			Sfx.play_ui("ui_error")
			toast_requested.emit(str(r.get("reason", "Não foi possível desbloquear")), "warn")
		refresh()
		return
	if not bool(st.get("can_use", false)):
		Sfx.play_ui("ui_error")
		toast_requested.emit(str(st.get("use_reason", "Poder indisponível")), "warn")
		return
	if str(st.get("target", def.get("target", "point"))) == "point":
		if game.controller != null:
			Sfx.play_ui("ui_click")
			game.controller.begin_power_targeting(pid)
		return
	var ctx := {}
	if game.controller != null:
		ctx["units"] = game.controller.get_selected_units()
	var r2 := Commands.use_power(game, player.id, pid, Vector3.ZERO, ctx)
	if bool(r2.get("ok", false)):
		Sfx.play_ui("ui_click")
	else:
		Sfx.play_ui("ui_error")
		toast_requested.emit(str(r2.get("reason", "Não foi possível usar o poder")), "warn")
	refresh()
