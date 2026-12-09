class_name HudContext
extends RefCounted
## Lógica das opções do menu contextual (radial) e dos botões rápidos do painel de seleção. OWNER: agente ui-hud.
## build_options(): monta Array[Dictionary] no formato do RadialMenu (id, label, sublabel, enabled, payload, tooltip,
## reason, icon, cost, accent, badge, progress, hotkey). execute(): chama o Commands.* correspondente.
## Os motivos de indisponibilidade espelham as validações do Commands (que continuam sendo a fonte da verdade).

const BUILDING_ORDER: Array[String] = ["supply", "power", "barracks", "garage", "hangar", "armory"]
## A partir de quantas opções a pesquisa do arsenal vira um submenu.
const PAGE_THRESHOLD := 4


# ------------------------------------------------------------------ título

static func title_for(target: Object) -> String:
	if target == null or not is_instance_valid(target):
		return ""
	if target is BuildSlot:
		return "Construir"
	if target is TurretSlot:
		return "Torreta"
	if target is ExpansionSite:
		return "Expansão"
	if target is BaseHub:
		var h := target as BaseHub
		return "Base" if h.is_main else "Expansão"
	if target is Building:
		var b := target as Building
		return b.display_name
	if target is Turret:
		return (target as Turret).display_name
	return ""


## Dono (player id) do alvo; -1 para neutro/desconhecido.
static func owner_of(target: Object) -> int:
	if target == null or not is_instance_valid(target):
		return -1
	if target is BuildSlot:
		return (target as BuildSlot).get_owner_id()
	if target is TurretSlot:
		return (target as TurretSlot).get_owner_id()
	if target is Entity:
		return (target as Entity).owner_id
	return -1


# ------------------------------------------------------------------ opções

## page: "" (principal) | "research" (submenu de pesquisas do arsenal) | "confirm_recycle" | "panel" (lista plana,
## sem submenus — usado pelo painel de seleção).
static func build_options(game: Game, pid: int, target: Object, page: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p: PlayerState = game.get_player(pid) if game != null else null
	if p == null or target == null or not is_instance_valid(target):
		return out
	if page == "confirm_recycle":
		return _confirm_recycle(p, target)
	if target is BuildSlot:
		_slot_options(game, p, target as BuildSlot, out)
	elif target is TurretSlot:
		_turret_slot_options(game, p, target as TurretSlot, out)
	elif target is BaseHub:
		_hub_options(game, p, target as BaseHub, out)
	elif target is Building:
		_building_options(game, p, target as Building, page, out)
	elif target is Turret:
		_turret_options(game, p, target as Turret, out)
	elif target is ExpansionSite:
		_expansion_options(game, p, target as ExpansionSite, out)
	return out


static func _opt(id: String, label: String, sublabel: String, enabled: bool, payload: Variant, tooltip: String = "", reason: String = "", icon: String = "", cost: Dictionary = {}) -> Dictionary:
	var d := {
		"id": id, "label": label, "sublabel": sublabel, "enabled": enabled, "payload": payload,
		"tooltip": tooltip, "reason": "" if enabled else reason, "icon": icon,
	}
	if not cost.is_empty():
		d["cost"] = cost
	return d


static func _pay(target: Object, extra: Dictionary = {}) -> Dictionary:
	var d := {"target": target}
	d.merge(extra)
	return d


# ----- slot de construção

static func _slot_options(game: Game, p: PlayerState, slot: BuildSlot, out: Array[Dictionary]) -> void:
	if not slot.unlocked:
		var need := slot.get_required_level()
		out.append(_opt("info", "Slot bloqueado", "Base nível %d" % need, false, null,
			"Suba o nível da base para liberar este slot de construção.", "Requer base nível %d" % need, "lock"))
		return
	if not slot.is_empty():
		out.append(_opt("info", "Ocupado", "", false, null, "", "Este slot já tem um prédio.", "building"))
		return
	var hub: BaseHub = slot.hub
	var hub_ready: bool = hub != null and is_instance_valid(hub) and hub.is_ready()
	var bdefs: Dictionary = p.faction.get("buildings", {})
	var ids: Array[String] = []
	for bid in BUILDING_ORDER:
		if bdefs.has(bid):
			ids.append(bid)
	for k in bdefs.keys():
		if not ids.has(str(k)):
			ids.append(str(k))
	for bid in ids:
		var def: Dictionary = bdefs[bid]
		var cost := p.get_cost(def.get("cost", {}), "building")
		var reason := ""
		var need_level := int(def.get("hub_level", 1))
		var max_n := int(def.get("max_per_player", 0))
		if not hub_ready:
			reason = "Base ainda em construção"
		elif p.get_tech_level() < need_level:
			reason = "Requer base nível %d" % need_level
		elif max_n > 0 and game.get_buildings_of_type(p.id, bid).size() >= max_n:
			reason = "Limite deste prédio atingido"
		else:
			reason = p.afford_reason(cost)
		var o := _opt("build", str(def.get("name", bid)), C.fmt_cost(cost), reason == "", _pay(slot, {"building_id": bid}),
			_building_tooltip(p, def, cost), reason, bid, cost)
		o["accent"] = _role_color(str(def.get("role", "")))
		out.append(o)


static func _role_color(role: String) -> Color:
	match role:
		"economy":
			return UITheme.SUPPLY
		"production":
			return UITheme.ACCENT
		"tech":
			return Color(0.75, 0.55, 1.0)
	return UITheme.ACCENT


static func _building_tooltip(p: PlayerState, def: Dictionary, cost: Dictionary) -> String:
	var lines: Array[String] = []
	lines.append(str(def.get("full_name", def.get("name", ""))))
	var desc := str(def.get("desc", ""))
	if desc != "":
		lines.append(desc)
	lines.append("")
	lines.append("Custo: %s" % UITheme.fmt_cost_long(cost))
	lines.append("Tempo de construção: %d s" % int(def.get("build_time", 0)))
	var inc: Dictionary = def.get("income", {})
	var inc_parts: Array[String] = []
	if float(inc.get("sup", 0.0)) > 0.0:
		inc_parts.append("+%s Suprimentos/s" % _num(float(inc.get("sup", 0.0))))
	if float(inc.get("ene", 0.0)) > 0.0:
		inc_parts.append("+%s Energia/s" % _num(float(inc.get("ene", 0.0))))
	if not inc_parts.is_empty():
		lines.append("Renda: " + ", ".join(inc_parts))
	var produces: Array = def.get("produces", [])
	if not produces.is_empty():
		var names: Array[String] = []
		for uid in produces:
			var ud: Dictionary = p.faction.get("units", {}).get(str(uid), {})
			var t2 := " (tier 2)" if int(ud.get("tier", 1)) >= 2 else ""
			names.append(str(ud.get("short", ud.get("name", str(uid)))) + t2)
		lines.append("Produz: " + ", ".join(names))
	if not (def.get("research", []) as Array).is_empty():
		lines.append("Pesquisa melhorias para o exército.")
	var req: Array[String] = []
	if int(def.get("hub_level", 1)) > 1:
		req.append("base nível %d" % int(def.get("hub_level", 1)))
	if int(def.get("max_per_player", 0)) > 0:
		req.append("máx. %d por jogador" % int(def.get("max_per_player", 0)))
	if not req.is_empty():
		lines.append("Requisitos: " + ", ".join(req))
	return "\n".join(lines)


# ----- prédio construído

static func _building_options(game: Game, p: PlayerState, b: Building, page: String, out: Array[Dictionary]) -> void:
	if not b.is_ready():
		var rv := _recycle_option(b)
		rv["label"] = "Cancelar obra"
		rv["sublabel"] = "devolve " + _refund_text(b)
		rv["tooltip"] = "Cancela a construção e devolve metade do custo investido."
		out.append(rv)
		return
	var produce: Array = b.get_produce_list()
	var research: Array = b.get_research_list()
	if page == "research":
		_research_options(p, b, research, out)
		var back := _opt("page", "Voltar", "", true, _pay(b, {"page": ""}), "Volta ao menu do prédio.", "", "info")
		out.append(back)
		return
	for uid in produce:
		out.append(_train_option(p, b, str(uid)))
	if not research.is_empty():
		if research.size() > PAGE_THRESHOLD and page != "panel":
			var avail := 0
			var running := b.research_queue.size()
			for rid in research:
				if not p.has_upgrade(str(rid)) and not p.researching.has(str(rid)):
					avail += 1
			var po := _opt("page", "Pesquisas", "%d disponíveis" % avail, true, _pay(b, {"page": "research"}),
				"Melhorias permanentes para o seu exército.", "", "research")
			if running > 0:
				po["badge"] = str(running)
			out.append(po)
		else:
			_research_options(p, b, research, out)
	var up: Dictionary = b.def.get("upgrade", {})
	if not up.is_empty() and b.tier < 2:
		var cost := p.get_cost(up.get("cost", {}), "building")
		var reason := ""
		if b.upgrading:
			reason = "Melhoria em andamento"
		else:
			var need_level := int(up.get("hub_level", 1))
			if p.get_tech_level() < need_level:
				reason = "Requer base nível %d" % need_level
			else:
				reason = p.afford_reason(cost)
		var tip := "Melhorar para o nível 2\n%s\n\nCusto: %s\nTempo: %d s" % [str(up.get("desc", "")), UITheme.fmt_cost_long(cost), int(up.get("time", 0))]
		if not b.queue.is_empty() or not b.research_queue.is_empty():
			tip += "\nA produção e a pesquisa ficam pausadas durante a melhoria."
		var uo := _opt("upgrade_building", "Melhorar", C.fmt_cost(cost), reason == "", _pay(b), tip, reason, "upgrade", cost)
		uo["accent"] = UITheme.WARN
		if b.upgrading:
			uo["progress"] = b.upgrade_progress
		out.append(uo)
	out.append(_recycle_option(b))


static func _train_option(p: PlayerState, b: Building, uid: String) -> Dictionary:
	var ud: Dictionary = p.faction.get("units", {}).get(uid, {})
	if ud.is_empty():
		return _opt("info", uid, "", false, null, "", "Unidade desconhecida", "infantry")
	var cls := str(ud.get("class", "infantry"))
	var cost := p.get_cost(ud.get("cost", {}), cls)
	var pop_cost := int(ud.get("pop", 0))
	var tier := int(ud.get("tier", 1))
	var need_level := int(ud.get("hub_level", 1))
	var reason := ""
	if tier > b.tier:
		reason = "Requer prédio tier %d" % tier
	elif p.get_tech_level() < need_level:
		reason = "Requer base nível %d" % need_level
	elif b.queue.size() >= Balance.QUEUE_MAX:
		reason = "Fila cheia"
	else:
		reason = p.afford_reason(cost, pop_cost)
	var queued := 0
	for it in b.queue:
		if str(it.get("unit_id", "")) == uid:
			queued += 1
	var sub := C.fmt_cost(cost)
	if pop_cost > 0:
		sub += " · %d pop" % pop_cost
	var o := _opt("train", str(ud.get("short", ud.get("name", uid))), sub, reason == "", _pay(b, {"unit_id": uid}),
		unit_tooltip(ud, cost, tier > b.tier), reason, cls, cost)
	if queued > 0:
		o["badge"] = "x%d" % queued
	o["accent"] = _class_color(cls)
	return o


static func _class_color(cls: String) -> Color:
	match cls:
		"infantry":
			return Color(0.55, 0.95, 0.60)
		"vehicle":
			return Color(1.0, 0.82, 0.40)
		"aircraft":
			return Color(0.55, 0.85, 1.0)
	return UITheme.ACCENT


## Tooltip multilinha de uma unidade (também usado nos cartões do painel).
static func unit_tooltip(ud: Dictionary, cost: Dictionary, tier_locked: bool = false) -> String:
	var lines: Array[String] = []
	lines.append(str(ud.get("name", "")))
	var role := str(ud.get("role", ""))
	var cls_label := C.uclass_label(C.uclass_from_string(str(ud.get("class", "infantry"))))
	lines.append("%s%s" % [cls_label, " · " + role if role != "" else ""])
	var desc := str(ud.get("desc", ""))
	if desc != "":
		lines.append(desc)
	lines.append("")
	if not cost.is_empty():
		lines.append("Custo: %s · %d pop · %d s" % [UITheme.fmt_cost_long(cost), int(ud.get("pop", 0)), int(float(ud.get("build_time", 0.0)))])
	var hp := int(ud.get("hp", 0))
	var sh := int(ud.get("shield", 0))
	var stat := "Vida %d" % hp
	if sh > 0:
		stat += " · Escudo %d" % sh
	var w: Dictionary = ud.get("weapon", {})
	if not w.is_empty():
		var cd := maxf(float(w.get("cooldown", 1.0)), 0.05)
		var squad := maxi(1, int(ud.get("squad_size", 1)))
		stat += " · Dano %.0f/s · Alcance %d" % [float(w.get("damage", 0.0)) / cd * (float(squad) if squad > 1 else 1.0), int(float(w.get("range", 0.0)))]
	lines.append(stat)
	var ab: Dictionary = ud.get("ability", {})
	if not ab.is_empty():
		lines.append("Habilidade (R): %s — %s" % [str(ab.get("name", "")), str(ab.get("desc", ""))])
	var counters := str(ud.get("counters", ""))
	if counters != "":
		lines.append(counters)
	if tier_locked:
		lines.append("")
		lines.append("Melhore o prédio para liberar esta unidade.")
	return "\n".join(lines)


static func _research_options(p: PlayerState, b: Building, research: Array, out: Array[Dictionary]) -> void:
	var udefs: Dictionary = p.faction.get("upgrades", {})
	for rid in research:
		var id := str(rid)
		var d: Dictionary = udefs.get(id, {})
		if d.is_empty():
			continue
		var cost := p.get_cost(d.get("cost", {}), "all")
		var tier := int(d.get("tier", 1))
		var reason := ""
		var done := p.has_upgrade(id)
		var running := p.researching.has(id)
		if done:
			reason = "Já pesquisado"
		elif running:
			reason = "Pesquisa em andamento"
		elif tier > b.tier:
			reason = "Requer prédio tier %d" % tier
		elif p.get_tech_level() < int(d.get("hub_level", 1)):
			reason = "Requer base nível %d" % int(d.get("hub_level", 1))
		elif b.research_queue.size() >= Balance.RESEARCH_QUEUE_MAX:
			reason = "Fila de pesquisa cheia"
		else:
			reason = p.afford_reason(cost)
		var sub := C.fmt_cost(cost)
		if done:
			sub = "Concluído"
		elif running:
			sub = "Em pesquisa"
		var tip := "%s\n%s\n\nCusto: %s\nTempo: %d s" % [str(d.get("name", id)), str(d.get("desc", "")), UITheme.fmt_cost_long(cost), int(d.get("time", 0))]
		var o := _opt("research", str(d.get("name", id)), sub, reason == "", _pay(b, {"upgrade_id": id}), tip, reason, "research", cost)
		o["accent"] = Color(0.75, 0.55, 1.0)
		if done:
			o["sub_color"] = UITheme.GOOD
		out.append(o)


static func _recycle_option(structure: Entity) -> Dictionary:
	return _opt("recycle", "Reciclar", "+" + _refund_text(structure), true, _pay(structure),
		"Destrói a estrutura e devolve %d%% do custo investido. Libera o slot." % int(Balance.RECYCLE_REFUND * 100.0), "", "recycle")


static func _refund_text(structure: Entity) -> String:
	var inv: Dictionary = {}
	var raw: Variant = structure.get("invested")
	if raw is Dictionary:
		inv = raw
	var rs := int(floor(float(inv.get("sup", 0)) * Balance.RECYCLE_REFUND))
	var re := int(floor(float(inv.get("ene", 0)) * Balance.RECYCLE_REFUND))
	return C.fmt_cost({"sup": rs, "ene": re})


static func _confirm_recycle(_p: PlayerState, target: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (target is Entity):
		return out
	var e := target as Entity
	out.append(_opt("recycle_confirm", "Confirmar", "+" + _refund_text(e), true, _pay(e),
		"Recicla %s e devolve parte do custo. Não pode ser desfeito." % e.display_name, "", "recycle"))
	var no := _opt("cancel", "Cancelar", "", true, null, "Mantém a estrutura.", "", "info")
	out.append(no)
	return out


# ----- base

static func _hub_options(_game: Game, p: PlayerState, hub: BaseHub, out: Array[Dictionary]) -> void:
	if not hub.is_ready():
		out.append(_opt("info", "Em construção", "%d%%" % int(hub.get_progress() * 100.0), false, null,
			"A expansão está sendo erguida.", "Aguarde a conclusão", "hub"))
		return
	var info := hub.get_next_level_info()
	if info.is_empty():
		out.append(_opt("info", "Nível máximo", "Nível %d" % hub.level, false, null, "Esta base já está no nível máximo.", "Nível máximo", "hub"))
	else:
		var cost := p.get_cost(info.get("cost", {}), "building")
		var reason := ""
		if hub.upgrading:
			reason = "Melhoria em andamento"
		else:
			reason = p.afford_reason(cost)
		var tip := "%s\n\nCusto: %s\nTempo: %d s" % [str(info.get("desc", "")), UITheme.fmt_cost_long(cost), int(float(info.get("time", 0.0)))]
		var o := _opt("upgrade_hub", "Subir nível", "Nível %d · %s" % [int(info.get("level", 2)), C.fmt_cost(cost)], reason == "",
			_pay(hub), tip, reason, "hub", cost)
		o["accent"] = UITheme.WARN
		if hub.upgrading:
			o["progress"] = hub.upgrade_progress
		out.append(o)
	out.append(_opt("info", "Slots livres", "%d" % hub.get_free_slots().size(), false, null,
		"Clique nas plataformas ao redor da base para construir.", "", "building"))


# ----- torretas

static func _turret_slot_options(_game: Game, p: PlayerState, ts: TurretSlot, out: Array[Dictionary]) -> void:
	if not ts.is_empty():
		out.append(_opt("info", "Ocupado", "", false, null, "", "Este soquete já tem uma torreta.", "turret"))
		return
	var hub: BaseHub = ts.hub
	var hub_ready: bool = hub != null and is_instance_valid(hub) and hub.is_ready()
	var tdefs: Dictionary = p.faction.get("turrets", {})
	for tid in tdefs.keys():
		var d: Dictionary = tdefs[tid]
		var cost := p.get_cost(d.get("cost", {}), "turret")
		var reason := ""
		if not hub_ready:
			reason = "Base ainda em construção"
		elif p.get_tech_level() < int(d.get("hub_level", 1)):
			reason = "Requer base nível %d" % int(d.get("hub_level", 1))
		else:
			reason = p.afford_reason(cost)
		var tip := _turret_tooltip(d, cost)
		var o := _opt("build_turret", str(d.get("name", tid)), C.fmt_cost(cost), reason == "", _pay(ts, {"turret_id": str(tid)}), tip, reason, "turret", cost)
		o["accent"] = UITheme.DANGER
		out.append(o)


static func _turret_tooltip(d: Dictionary, cost: Dictionary) -> String:
	var lines: Array[String] = [str(d.get("name", "")), "Defesa fixa automática."]
	var w: Dictionary = d.get("weapon", {})
	if not w.is_empty():
		var cd := maxf(float(w.get("cooldown", 1.0)), 0.05)
		lines.append("Dano %.0f/s · Alcance %d" % [float(w.get("damage", 0.0)) / cd, int(float(w.get("range", 0.0)))])
	lines.append("Vida %d" % int(d.get("hp", 0)))
	lines.append("")
	lines.append("Custo: %s · %d s" % [UITheme.fmt_cost_long(cost), int(d.get("build_time", 0))])
	return "\n".join(lines)


static func _turret_options(_game: Game, p: PlayerState, t: Turret, out: Array[Dictionary]) -> void:
	if not t.is_ready():
		var rv := _recycle_option(t)
		rv["label"] = "Cancelar obra"
		out.append(rv)
		return
	var up: Dictionary = t.def.get("upgrade", {})
	if not up.is_empty() and t.tier < 2:
		var cost := p.get_cost(up.get("cost", {}), "turret")
		var reason := ""
		if t.upgrading:
			reason = "Melhoria em andamento"
		elif p.get_tech_level() < int(up.get("hub_level", 1)):
			reason = "Requer base nível %d" % int(up.get("hub_level", 1))
		else:
			reason = p.afford_reason(cost)
		var tip := "%s\n\nCusto: %s\nTempo: %d s" % [str(up.get("name", "Melhorar torreta")), UITheme.fmt_cost_long(cost), int(up.get("time", 0))]
		var o := _opt("upgrade_turret", "Melhorar", C.fmt_cost(cost), reason == "", _pay(t), tip, reason, "upgrade", cost)
		o["accent"] = UITheme.WARN
		if t.upgrading:
			o["progress"] = t.upgrade_progress
		out.append(o)
	out.append(_recycle_option(t))


# ----- expansão

static func _expansion_options(game: Game, p: PlayerState, site: ExpansionSite, out: Array[Dictionary]) -> void:
	var hub_def: Dictionary = p.faction.get("hub", {})
	var exp: Dictionary = hub_def.get("expansion", {})
	if exp.is_empty():
		out.append(_opt("info", "Indisponível", "", false, null, "", "Sua facção não pode expandir", "hub"))
		return
	var cost := p.get_cost(exp.get("cost", {}), "building")
	var reason := ""
	if not site.is_free():
		reason = "Local já ocupado"
	else:
		var has_unit := false
		for e in game.query_radius(site.global_position, Balance.EXPANSION_CONTROL_RADIUS):
			if e is Unit and e.alive and e.owner_id == p.id:
				has_unit = true
				break
		if not has_unit:
			reason = "Envie uma unidade ao local primeiro"
		else:
			reason = p.afford_reason(cost)
	var tip := "Constrói uma base de expansão: mais população, renda e slots de construção.\n\nCusto: %s\nTempo: %d s\nExige uma unidade sua por perto e nenhum inimigo na área." % [
		UITheme.fmt_cost_long(cost), int(exp.get("build_time", 0))]
	var o := _opt("build_expansion", "Construir Base", C.fmt_cost(cost), reason == "", _pay(site), tip, reason, "hub", cost)
	o["accent"] = UITheme.SUPPLY
	out.append(o)


# ------------------------------------------------------------------ execução

## Executa uma opção. Retorna {"ok": bool, "reason": String, "keep_open": bool, "action": String}.
## action: "" | "page" (payload.page) | "confirm_recycle" | "close" — o HUD decide o que fazer com o menu.
static func execute(game: Game, pid: int, option_id: String, payload: Variant) -> Dictionary:
	var d: Dictionary = payload if payload is Dictionary else {}
	var target: Object = _valid_obj(d.get("target", null))
	var r: Dictionary = {"ok": false, "reason": "Ação inválida"}
	var res := {"ok": false, "reason": "", "keep_open": false, "action": "", "page": ""}
	match option_id:
		"build":
			r = Commands.build(game, pid, target as BuildSlot, str(d.get("building_id", "")))
		"train":
			r = Commands.train(game, pid, target as Building, str(d.get("unit_id", "")))
			res["keep_open"] = true
		"upgrade_building":
			r = Commands.upgrade_building(game, pid, target as Building)
		"research":
			r = Commands.research(game, pid, target as Building, str(d.get("upgrade_id", "")))
			res["keep_open"] = true
		"upgrade_hub":
			r = Commands.upgrade_hub(game, pid, target as BaseHub)
		"build_turret":
			r = Commands.build_turret(game, pid, target as TurretSlot, str(d.get("turret_id", "")))
		"upgrade_turret":
			r = Commands.upgrade_turret(game, pid, target as Turret)
		"build_expansion":
			r = Commands.build_expansion(game, pid, target as ExpansionSite)
		"recycle":
			# pede confirmação antes de destruir
			res["ok"] = true
			res["action"] = "confirm_recycle"
			return res
		"recycle_confirm":
			r = Commands.recycle(game, pid, target as Entity)
		"page":
			res["ok"] = true
			res["action"] = "page"
			res["keep_open"] = true
			res["page"] = str(d.get("page", ""))
			return res
		"cancel":
			res["ok"] = true
			res["action"] = "close"
			return res
		"info":
			res["ok"] = true
			res["keep_open"] = true
			res["action"] = "noop"
			return res
	res["ok"] = bool(r.get("ok", false))
	res["reason"] = str(r.get("reason", ""))
	return res


static func _valid_obj(v: Variant) -> Object:
	if v is Object and is_instance_valid(v):
		return v as Object
	return null


static func _num(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(v))
	return ("%.1f" % v).replace(".", ",")
