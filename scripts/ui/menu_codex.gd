class_name MenuCodex
extends Control
## Codex: facções, unidades, prédios, comandantes e guia "Como jogar". Tudo lido de GameDB. OWNER: agente ui-menus.

signal back_requested

const TABS := [["Facções", "factions"], ["Unidades", "units"], ["Prédios", "buildings"], ["Comandantes", "commanders"], ["Como jogar", "howto"]]
const DIM := "#8e9aab"
const ACC := "#85c7ff"
const WARNC := "#e9b866"

var _tab: String = "factions"
var _fid: String = ""
var _tab_buttons: Dictionary = {}
var _fac_buttons: Dictionary = {}
var _fac_row: HBoxContainer
var _browse: Control
var _howto: Control
var _list: ItemList
var _detail: RichTextLabel
var _model_view: MenuModelView
var _ids: Array[String] = []
var _back_btn: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var fids := GameDB.get_faction_ids()
	_fid = fids[0] if not fids.is_empty() else ""
	_build_ui()
	show_tab("factions")


func request_back() -> void:
	back_requested.emit()


func focus_first() -> void:
	if _tab_buttons.has(_tab):
		(_tab_buttons[_tab] as Button).grab_focus()


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", MenuStyle.MARGIN_X)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)
	root.add_child(MenuKit.header("Arquivo de campo", "Codex"))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 36)
	root.add_child(tabs)
	var group := ButtonGroup.new()
	for t in TABS:
		var b := Button.new()
		b.text = str(t[0])
		b.toggle_mode = true
		b.button_group = group
		_tab_style(b, 17)
		b.focus_mode = Control.FOCUS_ALL
		MenuKit.hook_sounds(b)
		b.pressed.connect(show_tab.bind(str(t[1])))
		tabs.add_child(b)
		_tab_buttons[str(t[1])] = b

	_fac_row = HBoxContainer.new()
	_fac_row.add_theme_constant_override("separation", 22)
	root.add_child(_fac_row)
	var fl := MenuKit.section("Facção")
	fl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_fac_row.add_child(fl)
	var fgroup := ButtonGroup.new()
	for fid in GameDB.get_faction_ids():
		var fb := Button.new()
		fb.text = MenuKit.faction_short(fid)
		fb.toggle_mode = true
		fb.button_group = fgroup
		_tab_style(fb, 14)
		fb.focus_mode = Control.FOCUS_ALL
		MenuKit.hook_sounds(fb)
		fb.pressed.connect(_set_faction.bind(fid))
		var col := MenuKit.faction_color(fid).lightened(0.45)
		fb.add_theme_color_override("font_pressed_color", col)
		fb.add_theme_color_override("font_hover_pressed_color", col)
		_fac_row.add_child(fb)
		_fac_buttons[fid] = fb

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	# ---- navegação lista + detalhe
	var hb := HBoxContainer.new()
	hb.set_anchors_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 14)
	body.add_child(hb)
	_browse = hb
	var lp := MenuKit.panel(Color(0.03, 0.055, 0.09, 0.86), 8)
	lp.custom_minimum_size.x = 330
	hb.add_child(lp)
	_list = ItemList.new()
	_list.focus_mode = Control.FOCUS_ALL
	_list.item_selected.connect(_on_list_selected)
	_list.add_theme_font_size_override("font_size", 16)
	lp.add_child(_list)
	var dp := MenuKit.panel(Color(0.03, 0.055, 0.09, 0.86), 14)
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(dp)
	var dh := HBoxContainer.new()
	dh.add_theme_constant_override("separation", 14)
	dp.add_child(dh)
	_detail = MenuKit.rich()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(_detail)
	_model_view = MenuModelView.new()
	_model_view.custom_minimum_size = Vector2(340, 300)
	_model_view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	dh.add_child(_model_view)

	# ---- Como jogar
	_howto = _build_howto()
	_howto.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.add_child(_howto)

	var foot := HBoxContainer.new()
	root.add_child(foot)
	_back_btn = MenuKit.back_button(request_back)
	foot.add_child(_back_btn)


func _build_howto() -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	var lp := MenuKit.panel(Color(0.03, 0.055, 0.09, 0.86), 14)
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.size_flags_stretch_ratio = 1.5
	hb.add_child(lp)
	var r := MenuKit.rich(_howto_controls_text())
	lp.add_child(r)
	var rp := MenuKit.panel(Color(0.03, 0.055, 0.09, 0.86), 14)
	rp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(rp)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	rp.add_child(v)
	v.add_child(MenuKit.section("Pedra, papel e tesoura"))
	var d := RpsDiagram.new()
	d.custom_minimum_size = Vector2(340, 260)
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	var rr := MenuKit.rich(_howto_rps_text())
	rr.custom_minimum_size = Vector2(0, 150)
	v.add_child(rr)
	return hb


func _howto_controls_text() -> String:
	var rows := [
		["Selecionar / adicionar", "Clique esq. ou arrastar / Shift"],
		["Mesmo tipo na tela", "Duplo clique ou Ctrl+clique"],
		["Todo o exército", "Ctrl+A"],
		["Mover / atacar / capturar", "Clique dir."],
		["Ataque em marcha", "F + clique esq. ou Ctrl + clique dir."],
		["Parar / Manter posição", "X / H"],
		["Habilidade da unidade", "R (mira com clique, se necessário)"],
		["Grupos de controle", "Ctrl+1..9 salva, 1..9 seleciona (2× centraliza)"],
		["Poderes de Líder", "F1..F4 ou clique no painel"],
		["Câmera", "WASD/setas, bordas, botão do meio, roda = zoom, Q/E giram"],
		["Base principal / último alerta", "Home ou Backspace / Espaço"],
		["Pausa / menu", "P / Esc"],
		["Menu da base", "Clique esq. na base, slot ou prédio"],
		["Ponto de reunião", "Base selecionada + clique dir."],
	]
	var s := "[font_size=20][color=%s][b]OBJETIVO[/b][/color][/font_size]\n" % ACC
	s += "Construa sua base, colete [color=#ffc84d]Suprimentos (S)[/color] e [color=#59d9ff]Energia (E)[/color], produza exércitos e destrua a base inimiga. " \
		+ "Capture pontos de recurso e expansões para crescer, e use os Poderes de Líder (PL) para virar a batalha.\n\n"
	s += "[font_size=20][color=%s][b]CONTROLES[/b][/color][/font_size]\n[table=2]" % ACC
	for r in rows:
		s += "[cell][color=%s]%s[/color]   [/cell][cell][b]%s[/b][/cell]" % [DIM, r[0], r[1]]
	s += "[/table]"
	return s


func _howto_rps_text() -> String:
	var adv: String = _fmt_mult(CombatRules.RPS_ADV)
	var dis: String = _fmt_mult(CombatRules.RPS_DIS)
	return ("[b]Infantaria[/b] causa %s de dano em Aeronaves, mas só %s em Veículos.\n" % [adv, dis]) \
		+ ("[b]Veículos[/b] causam %s em Infantaria e %s em Aeronaves; contra Estruturas, %s.\n" % [adv, dis, _fmt_mult(CombatRules.VEHICLE_VS_BUILDING)]) \
		+ ("[b]Aeronaves[/b] causam %s em Veículos e %s em Infantaria.\n" % [adv, dis]) \
		+ "[color=%s]Unidades anti-tanque têm bônus próprios contra a classe indicada. Monte um exército misto![/color]" % DIM


static func _fmt_mult(m: float) -> String:
	return str(snappedf(m, 0.01)).replace(".", ",") + "×"


# --------------------------------------------------------------------- navegação

func show_tab(tab: String) -> void:
	_tab = tab
	if _tab_buttons.has(tab):
		(_tab_buttons[tab] as Button).set_pressed_no_signal(true)
	var howto: bool = tab == "howto"
	_howto.visible = howto
	_browse.visible = not howto
	_fac_row.visible = tab in ["units", "buildings", "commanders"]
	if _fac_buttons.has(_fid):
		(_fac_buttons[_fid] as Button).set_pressed_no_signal(true)
	if not howto:
		_populate()


func _set_faction(fid: String) -> void:
	_fid = fid
	_populate()


func _populate() -> void:
	_list.clear()
	_ids.clear()
	match _tab:
		"factions":
			for fid in GameDB.get_faction_ids():
				_add_entry(fid, "%s — %s" % [MenuKit.faction_short(fid), GameDB.get_faction(fid).get("name", fid)])
		"units":
			var units: Dictionary = GameDB.get_faction(_fid).get("units", {})
			for uid in units.keys():
				var u: Dictionary = units[uid]
				_add_entry(str(uid), "%s  ·  %s" % [u.get("name", uid), _class_label(str(u.get("class", "infantry")))])
		"buildings":
			var f: Dictionary = GameDB.get_faction(_fid)
			_add_entry("hub", str(f.get("hub", {}).get("name", "Base")))
			for bid in f.get("buildings", {}).keys():
				_add_entry("b:" + str(bid), str(f["buildings"][bid].get("full_name", f["buildings"][bid].get("name", bid))))
			for tid in f.get("turrets", {}).keys():
				_add_entry("t:" + str(tid), str(f["turrets"][tid].get("name", tid)))
		"commanders":
			for cd in GameDB.get_commanders(_fid):
				_add_entry(str((cd as Dictionary).get("id", "")), "%s\n%s" % [cd.get("name", ""), cd.get("title", "")])
	if _list.item_count > 0:
		_list.select(0)
		_show_entry(_ids[0])
	else:
		_detail.text = ""
		_model_view.clear_model()


func _add_entry(id: String, text: String) -> void:
	_list.add_item(text)
	_ids.append(id)


func _on_list_selected(i: int) -> void:
	if i >= 0 and i < _ids.size():
		Sfx.play_ui("ui_click")
		_show_entry(_ids[i])


func _show_entry(id: String) -> void:
	var text := ""
	var model: Node3D = null
	match _tab:
		"factions":
			text = _faction_text(id)
			model = _hub_model(id)
		"units":
			text = _unit_text(_fid, id)
			var u: Dictionary = GameDB.get_unit(_fid, id)
			if not u.is_empty():
				model = Models.create_unit_visual(_fid, u, Models.faction_color(_fid).lightened(0.15))
		"buildings":
			if id == "hub":
				text = _hub_text(_fid)
				model = _hub_model(_fid)
			elif id.begins_with("b:"):
				var bid := id.substr(2)
				var bd: Dictionary = GameDB.get_building(_fid, bid)
				text = _building_text(_fid, bd)
				if not bd.is_empty():
					model = Models.create_building_visual(_fid, bid, bd, Models.faction_color(_fid).lightened(0.15))
			else:
				var tid := id.substr(2)
				var td: Dictionary = GameDB.get_turret(_fid, tid)
				text = _turret_text(td)
				if not td.is_empty():
					model = Models.create_turret_visual(_fid, td, Models.faction_color(_fid).lightened(0.15))
		"commanders":
			text = _commander_text(_fid, id)
			model = _hub_model(_fid)
	_detail.text = text
	_detail.scroll_to_line(0)
	_model_view.show_model(model)
	_model_view.visible = model != null


func _hub_model(fid: String) -> Node3D:
	var hub: Dictionary = GameDB.get_hub(fid)
	if hub.is_empty():
		return null
	return Models.create_hub_visual(fid, hub, Models.faction_color(fid).lightened(0.15), true)


# ----------------------------------------------------------------------- textos

static func _class_label(cls: String) -> String:
	return C.uclass_label(C.uclass_from_string(cls))


static func _kv(rows: Array) -> String:
	var s := "[table=2]"
	for r in rows:
		s += "[cell][color=%s]%s[/color]    [/cell][cell]%s[/cell]" % [DIM, r[0], r[1]]
	return s + "[/table]"


static func _head(name: String, sub: String, col: Color) -> String:
	return "[font_size=30][color=#%s]%s[/color][/font_size]\n[color=%s]%s[/color]\n\n" % [col.lightened(0.45).to_html(false), name, DIM, sub.to_upper()]


static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return str(snappedf(v, 0.1)).replace(".", ",")


func _faction_text(fid: String) -> String:
	var f: Dictionary = GameDB.get_faction(fid)
	if f.is_empty():
		return ""
	var col := MenuKit.faction_color(fid)
	var s := _head(str(f.get("name", fid)), "Facção " + MenuKit.faction_short(fid), col)
	s += str(f.get("desc", "")) + "\n\n"
	var mech: Dictionary = f.get("mechanic", {})
	s += "[color=%s][b]MECÂNICA: %s[/b][/color]\n%s\n\n" % [WARNC, mech.get("name", ""), mech.get("desc", "")]
	s += "[color=%s][b]HISTÓRIA[/b][/color]\n%s\n\n" % [ACC, f.get("lore", "")]
	var cols: Dictionary = f.get("colors", {})
	var chips := ""
	for k in ["primary", "secondary", "glow"]:
		var c: Variant = cols.get(k, null)
		if c is Color:
			chips += "[color=#%s]██[/color] " % (c as Color).to_html(false)
	s += "[color=%s]Paleta:[/color] %s\n" % [DIM, chips]
	var sn: Array[String] = []
	for uid in f.get("start_units", []):
		sn.append(str(GameDB.get_unit(fid, str(uid)).get("short", uid)))
	s += "[color=%s]Unidades iniciais:[/color] %s\n" % [DIM, ", ".join(sn)]
	var cn: Array[String] = []
	for cd in GameDB.get_commanders(fid):
		cn.append(str((cd as Dictionary).get("name", "")))
	s += "[color=%s]Comandantes:[/color] %s\n" % [DIM, ", ".join(cn)]
	s += "[color=%s]Unidades:[/color] %d   [color=%s]Prédios:[/color] %d   [color=%s]Poderes de Líder:[/color] %d" % [DIM,
		f.get("units", {}).size(), DIM, f.get("buildings", {}).size(), DIM, f.get("powers", {}).size()]
	return s


func _unit_text(fid: String, uid: String) -> String:
	var u: Dictionary = GameDB.get_unit(fid, uid)
	if u.is_empty():
		return ""
	var col := MenuKit.faction_color(fid)
	var bdef: Dictionary = GameDB.get_building(fid, str(u.get("building", "")))
	var sub := "%s · %s" % [_class_label(str(u.get("class", "infantry"))), str(u.get("role", "")).capitalize()]
	var s := _head(str(u.get("name", uid)), sub, col)
	s += str(u.get("desc", "")) + "\n\n"
	var hp: float = float(u.get("hp", 0))
	var sh: float = float(u.get("shield", 0))
	var rows: Array = []
	rows.append(["Vida", _num(hp) + ("  +  %s de escudo" % _num(sh) if sh > 0.0 else "")])
	if float(u.get("armor", 0.0)) > 0.0:
		rows.append(["Armadura", _num(float(u.get("armor", 0.0)))])
	var sq: int = int(u.get("squad_size", 1))
	if sq > 1:
		rows.append(["Esquadrão", "%d membros" % sq])
	rows.append(["Velocidade", "%s m/s" % _num(float(u.get("speed", 0.0)))])
	rows.append(["Visão", "%s m" % _num(float(u.get("vision", 0.0)))])
	rows.append(["Custo", "[color=#ffc84d]%s[/color]" % C.fmt_cost(u.get("cost", {}))])
	rows.append(["População", str(int(u.get("pop", 0)))])
	rows.append(["Tempo de produção", "%s s" % _num(float(u.get("build_time", 0.0)))])
	if not bdef.is_empty():
		var req := "%s (Tier %d)" % [bdef.get("name", ""), int(u.get("tier", 1))]
		if int(u.get("hub_level", 1)) > 1:
			req += ", Base nível %d" % int(u.get("hub_level", 1))
		rows.append(["Produzido em", req])
	elif float(u.get("temporary", 0.0)) > 0.0:
		rows.append(["Origem", "Invocada (dura %s s)" % _num(float(u.get("temporary", 0.0)))])
	if bool(u.get("can_capture", false)):
		rows.append(["Captura pontos", "Sim"])
	s += "[color=%s][b]ATRIBUTOS[/b][/color]\n" % ACC + _kv(rows) + "\n\n"
	var w: Dictionary = u.get("weapon", {})
	if not w.is_empty():
		var dmg: float = float(w.get("damage", 0.0))
		var cd: float = maxf(float(w.get("cooldown", 1.0)), 0.05)
		var wrows: Array = []
		wrows.append(["Dano por disparo", _num(dmg)])
		wrows.append(["Dano por segundo (DPS)", _num(dmg / cd)])
		wrows.append(["Alcance", "%s m" % _num(float(w.get("range", 0.0)))])
		if float(w.get("min_range", 0.0)) > 0.0:
			wrows.append(["Alcance mínimo", "%s m" % _num(float(w.get("min_range", 0.0)))])
		if float(w.get("splash", 0.0)) > 0.0:
			wrows.append(["Área de impacto", "%s m" % _num(float(w.get("splash", 0.0)))])
		var targets: Array[String] = []
		if bool(w.get("hits_ground", true)):
			targets.append("terrestres")
		if bool(w.get("hits_air", true)):
			targets.append("aéreos")
		wrows.append(["Atinge", " e ".join(targets)])
		var bonus: Dictionary = w.get("bonus_vs", {})
		var bn: Array[String] = []
		for k in bonus.keys():
			bn.append("%s %s" % [_class_label(str(k)), _fmt_mult(float(bonus[k]))])
		if not bn.is_empty():
			wrows.append(["Bônus contra", ", ".join(bn)])
		if bool(w.get("ignore_shield", false)):
			wrows.append(["Especial", "Ignora escudos"])
		s += "[color=%s][b]ARMA[/b][/color]\n" % ACC + _kv(wrows) + "\n\n"
	var ab: Dictionary = u.get("ability", {})
	if not ab.is_empty():
		s += "[color=%s][b]HABILIDADE (R): %s[/b][/color]   [color=%s]recarga %s s[/color]\n%s\n\n" % [WARNC, ab.get("name", ""), DIM,
			_num(float(ab.get("cooldown", 0.0))), ab.get("desc", "")]
	var ct: String = str(u.get("counters", ""))
	if ct != "":
		s += "[color=%s][b]CONTRAS E FRAQUEZAS[/b][/color]\n%s" % [ACC, ct]
	return s


func _building_text(fid: String, b: Dictionary) -> String:
	if b.is_empty():
		return ""
	var f: Dictionary = GameDB.get_faction(fid)
	var s := _head(str(b.get("full_name", b.get("name", ""))), _role_label(str(b.get("role", ""))), MenuKit.faction_color(fid))
	s += str(b.get("desc", "")) + "\n\n"
	var rows: Array = []
	rows.append(["Custo", "[color=#ffc84d]%s[/color]" % C.fmt_cost(b.get("cost", {}))])
	rows.append(["Tempo de construção", "%s s" % _num(float(b.get("build_time", 0.0)))])
	rows.append(["Vida", _num(float(b.get("hp", 0.0))) + ("  +  %s de escudo" % _num(float(b.get("shield", 0.0))) if float(b.get("shield", 0.0)) > 0.0 else "")])
	rows.append(["Nível mínimo da base", str(int(b.get("hub_level", 1)))])
	if int(b.get("max_per_player", 0)) > 0:
		rows.append(["Limite por jogador", str(int(b.get("max_per_player", 0)))])
	var inc: Dictionary = b.get("income", {})
	if float(inc.get("sup", 0.0)) > 0.0 or float(inc.get("ene", 0.0)) > 0.0:
		rows.append(["Renda", _income_text(inc)])
	var inc2: Dictionary = b.get("income_t2", {})
	if float(inc2.get("sup", 0.0)) > 0.0 or float(inc2.get("ene", 0.0)) > 0.0:
		rows.append(["Renda (Tier 2)", _income_text(inc2)])
	s += "[color=%s][b]ATRIBUTOS[/b][/color]\n" % ACC + _kv(rows) + "\n\n"
	var prod: Array = b.get("produces", [])
	if not prod.is_empty():
		s += "[color=%s][b]PRODUZ[/b][/color]\n" % ACC
		for uid in prod:
			var u: Dictionary = GameDB.get_unit(fid, str(uid))
			s += "• %s  [color=%s](Tier %d · %s)[/color]\n" % [u.get("name", uid), DIM, int(u.get("tier", 1)), C.fmt_cost(u.get("cost", {}))]
		s += "\n"
	var rs: Array = b.get("research", [])
	if not rs.is_empty():
		s += "[color=%s][b]PESQUISAS[/b][/color]\n" % ACC
		for uid in rs:
			var up: Dictionary = f.get("upgrades", {}).get(str(uid), {})
			s += "• [b]%s[/b] [color=%s](%s)[/color] — %s\n" % [up.get("name", uid), DIM, C.fmt_cost(up.get("cost", {})), up.get("desc", "")]
		s += "\n"
	var up2: Dictionary = b.get("upgrade", {})
	if not up2.is_empty():
		s += "[color=%s][b]MELHORIA PARA TIER 2[/b][/color]  [color=%s](%s · %s s)[/color]\n%s" % [WARNC, DIM,
			C.fmt_cost(up2.get("cost", {})), _num(float(up2.get("time", 0.0))), up2.get("desc", "")]
	return s


func _hub_text(fid: String) -> String:
	var hub: Dictionary = GameDB.get_hub(fid)
	if hub.is_empty():
		return ""
	var s := _head(str(hub.get("name", "Base")), "Base principal — o coração da sua operação", MenuKit.faction_color(fid))
	s += "Se a base cair, as estruturas ligadas a ela são perdidas. Subir de nível libera slots, população, renda e Pontos de Líder.\n\n"
	s += _kv([["Vida", _num(float(hub.get("hp", 0.0)))], ["Visão", "%s m" % _num(float(hub.get("vision", 0.0)))],
		["Slots de torreta", str(int(hub.get("turret_slots", 0)))]]) + "\n\n"
	s += "[color=%s][b]NÍVEIS[/b][/color]\n" % ACC
	for lv in hub.get("levels", []):
		var ld: Dictionary = lv
		var line := "[b]Nível %d[/b] — %d slots · população %d · renda %s" % [int(ld.get("level", 1)), int(ld.get("slots", 0)),
			int(ld.get("pop", 0)), _income_text(ld.get("income", {}))]
		if ld.has("cost"):
			line += "\n    [color=%s]Melhoria: %s · %s s[/color]" % [DIM, C.fmt_cost(ld["cost"]), _num(float(ld.get("time", 0.0)))]
		s += line + "\n"
	var ex: Dictionary = hub.get("expansion", {})
	if not ex.is_empty():
		s += "\n[color=%s][b]EXPANSÕES[/b][/color]\nBases menores em locais fixos do mapa. Custo %s, construção em %s s, até nível %d, renda %s.\n" % [ACC,
			C.fmt_cost(ex.get("cost", {})), _num(float(ex.get("build_time", 0.0))), int(ex.get("max_level", 2)), _income_text(ex.get("income", {}))]
	return s


func _turret_text(t: Dictionary) -> String:
	if t.is_empty():
		return ""
	var s := _head(str(t.get("name", "Torreta")), "Defesa estática", MenuKit.faction_color(_fid))
	var w: Dictionary = t.get("weapon", {})
	var rows: Array = [["Custo", "[color=#ffc84d]%s[/color]" % C.fmt_cost(t.get("cost", {}))], ["Construção", "%s s" % _num(float(t.get("build_time", 0.0)))],
		["Vida", _num(float(t.get("hp", 0.0)))]]
	if not w.is_empty():
		var cd: float = maxf(float(w.get("cooldown", 1.0)), 0.05)
		rows.append(["Dano / DPS", "%s / %s" % [_num(float(w.get("damage", 0.0))), _num(float(w.get("damage", 0.0)) / cd)]])
		rows.append(["Alcance", "%s m" % _num(float(w.get("range", 0.0)))])
	s += _kv(rows) + "\n\n"
	var up: Dictionary = t.get("upgrade", {})
	if not up.is_empty():
		s += "[color=%s][b]MELHORIA: %s[/b][/color]  [color=%s](%s · %s s)[/color]" % [WARNC, up.get("name", ""), DIM,
			C.fmt_cost(up.get("cost", {})), _num(float(up.get("time", 0.0)))]
	return s


func _commander_text(fid: String, cid: String) -> String:
	var cd: Dictionary = GameDB.get_commander(fid, cid)
	if cd.is_empty():
		return ""
	var s := _head(str(cd.get("name", "")), "%s · %s" % [cd.get("title", ""), MenuKit.faction_short(fid)], MenuKit.faction_color(fid))
	s += str(cd.get("desc", "")) + "\n\n"
	s += "[color=%s][b]PASSIVA[/b][/color]\n%s\n\n" % [WARNC, cd.get("passive", {}).get("desc", "—")]
	s += "[color=%s][b]PODERES DE LÍDER[/b][/color]\n" % ACC
	var n := 0
	for pid in cd.get("powers", []):
		n += 1
		var p: Dictionary = GameDB.get_power(fid, str(pid))
		var tag := "Supremo" if n == 4 else "Nível %d" % n
		var cost: Dictionary = p.get("cost", {})
		s += "\n[b]%d. %s[/b]  [color=%s](%s · %d PL)[/color]\n%s\n[color=%s]Custo %s · recarga %s s[/color]\n" % [n, p.get("name", pid), WARNC, tag,
			int(p.get("lp_cost", 1)), p.get("desc", ""), DIM, C.fmt_cost(cost) if (int(cost.get("sup", 0)) + int(cost.get("ene", 0))) > 0 else "grátis",
			_num(float(p.get("cooldown", 0.0)))]
	return s


static func _role_label(role: String) -> String:
	match role:
		"economy":
			return "Economia"
		"production":
			return "Produção"
		"tech":
			return "Tecnologia"
	return role.capitalize()


static func _income_text(inc: Dictionary) -> String:
	var parts: Array[String] = []
	if float(inc.get("sup", 0.0)) > 0.0:
		parts.append("%s S/s" % _num(float(inc.get("sup", 0.0))))
	if float(inc.get("ene", 0.0)) > 0.0:
		parts.append("%s E/s" % _num(float(inc.get("ene", 0.0))))
	return " · ".join(parts) if not parts.is_empty() else "—"


## Diagrama pedra-papel-tesoura (Infantaria → Aeronave → Veículo → Infantaria).
class RpsDiagram extends Control:
	func _draw() -> void:
		var c := size * 0.5 + Vector2(0, 6)
		var r: float = minf(size.x, size.y) * 0.36
		var pts: Array[Vector2] = [c + Vector2(0, -r), c + Vector2(r * 0.95, r * 0.62), c + Vector2(-r * 0.95, r * 0.62)]
		var names: Array[String] = ["Infantaria", "Aeronaves", "Veículos"]
		var cols: Array[Color] = [Color(0.45, 0.9, 0.5), Color(0.5, 0.8, 1.0), Color(1.0, 0.7, 0.35)]
		var font: Font = ThemeDB.fallback_font
		for i in 3:
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % 3]
			var dir := (b - a).normalized()
			var p0 := a + dir * 44.0
			var p1 := b - dir * 48.0
			draw_line(p0, p1, Color(1, 1, 1, 0.75), 2.5)
			var n := Vector2(-dir.y, dir.x)
			draw_colored_polygon(PackedVector2Array([p1 + dir * 2.0, p1 - dir * 12.0 + n * 7.0, p1 - dir * 12.0 - n * 7.0]), Color(1, 1, 1, 0.85))
			var mid := (p0 + p1) * 0.5 + n * 14.0
			if font != null:
				draw_string(font, mid - Vector2(14, 0), MenuCodex._fmt_mult(CombatRules.RPS_ADV), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, MenuStyle.ACCENT)
		for i in 3:
			draw_circle(pts[i], 40.0, Color(0.03, 0.06, 0.1, 0.95))
			draw_arc(pts[i], 40.0, 0.0, TAU, 32, cols[i], 2.5)
			if font != null:
				draw_string(font, pts[i] + Vector2(-34, 5), names[i], HORIZONTAL_ALIGNMENT_CENTER, 68, 14, cols[i])


## Aba só tipográfica: caixa-alta, sublinhado em destaque quando selecionada.
static func _tab_style(b: Button, size: int) -> void:
	b.text = b.text.to_upper()
	b.add_theme_font_override("font", MenuStyle.display(400, 110))
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", MenuStyle.INK_FAINT)
	b.add_theme_color_override("font_hover_color", MenuStyle.INK)
	b.add_theme_color_override("font_focus_color", MenuStyle.INK_DIM)
	b.add_theme_color_override("font_pressed_color", MenuStyle.INK)
	b.add_theme_color_override("font_hover_pressed_color", MenuStyle.INK)
	var e := StyleBoxEmpty.new()
	e.content_margin_top = 6
	e.content_margin_bottom = 8
	var on := StyleBoxFlat.new()
	on.draw_center = false
	on.border_color = MenuStyle.ACCENT
	on.border_width_bottom = 2
	on.content_margin_top = 6
	on.content_margin_bottom = 8
	var hv := on.duplicate() as StyleBoxFlat
	hv.border_color = Color(1, 1, 1, 0.25)
	for st in [["normal", e], ["hover", hv], ["pressed", on], ["hover_pressed", on], ["focus", StyleBoxEmpty.new()]]:
		b.add_theme_stylebox_override(st[0], st[1])
