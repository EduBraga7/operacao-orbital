class_name PowersSystem
extends Node
## Poderes de Líder: desbloqueio com Pontos de Líder (LP), custo, recarga e efeitos.
## OWNER: agente powers.
## Tipos de efeito (power.effect.type) — ver docs/ARCHITECTURE.md §6.10:
##   reveal, strike, beam, heal_zone, buff_zone, stun_zone, dot_zone, spawn, teleport.
## Requisitos (power.requires): {"hub_level": int (comparado com player.get_tech_level()), "upgrade": String (opcional)}.
## context de use(): {"units": Array (seleção, p/ teleport), "dir": Vector3 (direção XZ de ataques em linha; se ausente,
## usa a direção da base principal do jogador até o alvo)}.
## tick(): decrementa player.power_cooldowns, atualiza instâncias ativas (zonas, feixes, ataques atrasados).
## O feixe controlável ("beam" com controllable=true) segue set_beam_target(pid, pos) — o PlayerController
## chama a cada frame para o jogador local; para IA (ou se ninguém comandar o feixe), ele se dirige sozinho
## ao aglomerado de inimigos visíveis mais denso.
##
## Todo o tempo é tempo de jogo (delta de tick): seguro com pausa, time_scale e fps fixo headless.
## O dano dos poderes é creditado à base principal do jogador (abates, LP e estatísticas).

## Instância ativa (zona, feixe, buff global...).
class _Inst extends RefCounted:
	var kind: String = ""
	var pid: int = 0
	var power_id: String = ""
	var pos: Vector3 = Vector3.ZERO
	var goal: Vector3 = Vector3.ZERO
	var dur: float = 0.0
	var t: float = 0.0
	var acc: float = 0.0
	var acc2: float = 0.0
	var acc3: float = 0.0
	var steer_t: float = 0.0
	var radius: float = 0.0
	var v1: float = 0.0
	var v2: float = 0.0
	var v3: float = 0.0
	var flag: bool = false
	var mult: Dictionary = {}
	var affects: String = ""
	var color: Color = Color.WHITE
	var node: Node3D = null
	var supreme: bool = false


## Ação agendada (tempo de jogo).
class _Sched extends RefCounted:
	var t: float = 0.0
	var pid: int = 0
	var cb: Callable = Callable()


const BEAM_PERIOD := 0.2
const ZONE_PERIOD := 0.25
const DOT_PERIOD := 0.5
const STEER_PERIOD := 1.0
## Segundos sem set_beam_target() até o feixe controlável passar a se guiar sozinho.
const BEAM_MANUAL_GRACE := 1.5

var game: Game = null

var _insts: Array[_Inst] = []
var _sched: Array[_Sched] = []
var _beam_goal: Dictionary = {}
var _beam_stamp: Dictionary = {}
var _headless: bool = false


func setup(p_game: Game) -> void:
	game = p_game
	_insts.clear()
	_sched.clear()
	_beam_goal.clear()
	_beam_stamp.clear()
	_headless = DisplayServer.get_name() == "headless"


# ============================================================================ consulta

## Ids dos poderes do comandante do jogador (ordem da lista = F1..F4).
func get_player_powers(pid: int) -> Array[String]:
	var out: Array[String] = []
	var p := _player(pid)
	if p == null:
		return out
	var lst: Array = p.commander.get("powers", [])
	for s in lst:
		out.append(str(s))
	return out


## {"def": Dictionary, "unlocked": bool, "can_unlock": bool, "unlock_reason": String, "lp_cost": int,
##  "cooldown": float, "cooldown_total": float, "can_use": bool, "use_reason": String, "target": String}
func get_power_state(pid: int, power_id: String) -> Dictionary:
	var p := _player(pid)
	var def: Dictionary = _def(p, power_id)
	var st := {
		"def": def, "unlocked": false, "can_unlock": false, "unlock_reason": "Poder desconhecido",
		"lp_cost": 0, "cooldown": 0.0, "cooldown_total": 0.0, "can_use": false,
		"use_reason": "Poder desconhecido", "target": "point",
	}
	if p == null or def.is_empty():
		return st
	st["unlocked"] = bool(p.unlocked_powers.get(power_id, false))
	st["lp_cost"] = int(def.get("lp_cost", 1))
	st["cooldown"] = maxf(0.0, float(p.power_cooldowns.get(power_id, 0.0)))
	st["cooldown_total"] = float(def.get("cooldown", 0.0))
	st["target"] = str(def.get("target", "point"))
	var ur := _unlock_reason(p, power_id, def)
	st["unlock_reason"] = ur
	st["can_unlock"] = ur == ""
	var use_r := _use_reason(p, power_id, def)
	st["use_reason"] = use_r
	st["can_use"] = use_r == ""
	return st


## Segundos de recarga restantes do poder (0 = pronto).
func get_cooldown(pid: int, power_id: String) -> float:
	var p := _player(pid)
	if p == null:
		return 0.0
	return maxf(0.0, float(p.power_cooldowns.get(power_id, 0.0)))


## Poderes com efeito em andamento do jogador: [{"power_id", "kind", "time_left", "pos"}].
func get_active_powers(pid: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in _insts:
		if i.pid == pid:
			out.append({"power_id": i.power_id, "kind": i.kind, "time_left": maxf(0.0, i.dur - i.t), "pos": i.pos})
	return out


func is_beam_active(pid: int) -> bool:
	return _beam_of(pid) != null


## Posição atual (chão) do feixe do jogador; Vector3.INF se não houver.
func get_beam_position(pid: int) -> Vector3:
	var b := _beam_of(pid)
	return b.pos if b != null else Vector3.INF


## Segundos restantes do feixe do jogador (0 se inativo).
func get_beam_time_left(pid: int) -> float:
	var b := _beam_of(pid)
	return maxf(0.0, b.dur - b.t) if b != null else 0.0


## O PlayerController chama a cada frame (jogador local) para guiar o feixe controlável.
func set_beam_target(pid: int, pos: Vector3) -> void:
	if not pos.is_finite():
		return
	_beam_goal[pid] = Vector3(pos.x, 0.0, pos.z)
	_beam_stamp[pid] = game.elapsed if game != null else 0.0


func _beam_of(pid: int) -> _Inst:
	for i in _insts:
		if i.kind == "beam" and i.pid == pid:
			return i
	return null


# ============================================================================ regras

func _player(pid: int) -> PlayerState:
	if game == null:
		return null
	return game.get_player(pid)


func _def(p: PlayerState, power_id: String) -> Dictionary:
	if p == null:
		return {}
	var pw: Dictionary = p.faction.get("powers", {})
	var d: Dictionary = pw.get(power_id, {})
	return d


func _owns_power(p: PlayerState, power_id: String) -> bool:
	var lst: Array = p.commander.get("powers", [])
	return lst.has(power_id)


## "" se os requisitos (nível da base, pesquisa) estão cumpridos.
func _req_reason(p: PlayerState, def: Dictionary) -> String:
	var req: Dictionary = def.get("requires", {})
	var lvl := int(req.get("hub_level", 0))
	if lvl > 0 and p.get_tech_level() < lvl:
		return "Requer base nível %d" % lvl
	var up := str(req.get("upgrade", ""))
	if up != "" and not p.has_upgrade(up):
		var ups: Dictionary = p.faction.get("upgrades", {})
		var ud: Dictionary = ups.get(up, {})
		return "Requer pesquisa %s" % str(ud.get("name", up))
	return ""


func _unlock_reason(p: PlayerState, power_id: String, def: Dictionary) -> String:
	if not p.alive:
		return "Jogador derrotado"
	if not _owns_power(p, power_id):
		return "Poder indisponível para este comandante"
	if bool(p.unlocked_powers.get(power_id, false)):
		return "Já desbloqueado"
	var rr := _req_reason(p, def)
	if rr != "":
		return rr
	var cost := int(def.get("lp_cost", 1))
	if p.leader_points < cost:
		return "Pontos de Líder insuficientes"
	return ""


func _use_reason(p: PlayerState, power_id: String, def: Dictionary) -> String:
	if not p.alive:
		return "Jogador derrotado"
	if game.is_over:
		return "Partida encerrada"
	if not _owns_power(p, power_id):
		return "Poder indisponível para este comandante"
	if not bool(p.unlocked_powers.get(power_id, false)):
		return "Poder bloqueado"
	var rr := _req_reason(p, def)
	if rr != "":
		return rr
	var cd := float(p.power_cooldowns.get(power_id, 0.0))
	if cd > 0.0:
		return "Em recarga (%d s)" % ceili(cd)
	var cost: Dictionary = def.get("cost", {})
	var ar := p.afford_reason(cost)
	if ar != "":
		return ar
	return ""


func unlock(pid: int, power_id: String) -> Dictionary:
	var p := _player(pid)
	if p == null:
		return {"ok": false, "reason": "Jogador inválido"}
	var def: Dictionary = _def(p, power_id)
	if def.is_empty():
		return {"ok": false, "reason": "Poder desconhecido"}
	var why := _unlock_reason(p, power_id, def)
	if why != "":
		return {"ok": false, "reason": why}
	p.leader_points = maxi(0, p.leader_points - int(def.get("lp_cost", 1)))
	p.unlocked_powers[power_id] = true
	EventBus.resources_changed.emit(pid)
	EventBus.power_unlocked.emit(pid, power_id)
	if p.is_local and not _headless:
		Sfx.play_ui("power_ready")
	game.notify(pid, "Poder desbloqueado: %s" % str(def.get("name", power_id)), "good")
	return {"ok": true, "reason": ""}


## target: "point" usa target_pos; "none" ignora. context: {"units": Array} (teleport), {"dir": Vector3} (ataques em linha).
func use(pid: int, power_id: String, target_pos: Vector3, context: Dictionary = {}) -> Dictionary:
	var p := _player(pid)
	if p == null or game == null:
		return {"ok": false, "reason": "Jogador inválido"}
	var def: Dictionary = _def(p, power_id)
	if def.is_empty():
		return {"ok": false, "reason": "Poder desconhecido"}
	var why := _use_reason(p, power_id, def)
	if why != "":
		return {"ok": false, "reason": why}
	var eff: Dictionary = def.get("effect", {})
	var etype := str(eff.get("type", ""))
	var pos := target_pos
	if str(def.get("target", "point")) == "none":
		pos = _anchor(pid)
	elif not pos.is_finite():
		return {"ok": false, "reason": "Alvo inválido"}
	pos = _clamp(Vector3(pos.x, 0.0, pos.z))
	var ctx := context.duplicate()
	if etype == "teleport":
		var units := _teleport_units(pid, eff, pos, context)
		if units.is_empty():
			return {"ok": false, "reason": "Nenhuma unidade para teleportar"}
		ctx["_units"] = units
	if not p.spend(def.get("cost", {})):
		return {"ok": false, "reason": p.afford_reason(def.get("cost", {}))}
	p.power_cooldowns[power_id] = float(def.get("cooldown", 0.0))
	p.stats["powers_used"] = int(p.stats["powers_used"]) + 1
	EventBus.power_used.emit(pid, power_id, pos)
	_cast_feedback(pid, def, pos)
	_warn_enemy(pid, def, pos)
	_execute(pid, def, eff, pos, ctx)
	return {"ok": true, "reason": ""}


# ============================================================================ tick

func tick(delta: float) -> void:
	if game == null:
		return
	# recargas
	for p in game.players:
		if p.power_cooldowns.is_empty():
			continue
		var done: Array = []
		for k in p.power_cooldowns.keys():
			var left := float(p.power_cooldowns[k]) - delta
			if left <= 0.0:
				done.append(k)
			else:
				p.power_cooldowns[k] = left
		for k in done:
			p.power_cooldowns.erase(k)
	if game.is_over:
		return
	# ações agendadas
	if not _sched.is_empty():
		var due: Array[_Sched] = []
		var keep: Array[_Sched] = []
		for s in _sched:
			s.t -= delta
			if s.t <= 0.0:
				due.append(s)
			else:
				keep.append(s)
		_sched = keep
		for s in due:
			var sp := _player(s.pid)
			if sp != null and sp.alive and s.cb.is_valid():
				s.cb.call()
	# instâncias
	if not _insts.is_empty():
		var alive_list: Array[_Inst] = []
		for i in _insts.duplicate():
			var ip := _player(i.pid)
			if ip == null or not ip.alive or game.is_over:
				_free_inst(i)
				continue
			i.t += delta
			var finished := false
			match i.kind:
				"beam":
					finished = _tick_beam(i, delta)
				"heal", "buff", "dot":
					finished = _tick_zone(i, delta)
				"gbuff":
					finished = _tick_gbuff(i, delta)
				_:
					finished = true
			if finished or i.t >= i.dur:
				_end_inst(i)
			else:
				alive_list.append(i)
		_insts = alive_list


func _free_inst(i: _Inst) -> void:
	if i.node != null and is_instance_valid(i.node):
		i.node.queue_free()
	i.node = null


func _end_inst(i: _Inst) -> void:
	if i.kind == "beam":
		var fx := game.effects
		if fx != null:
			fx.explosion(i.pos, 1.6 if i.supreme else 1.0, i.color)
			fx.shockwave(i.pos, i.radius * 2.2, i.color, 0.6)
		_shake(i.pos, 0.35, 0.3)
	_free_inst(i)


func _after(t: float, pid: int, cb: Callable) -> void:
	if t <= 0.001:
		cb.call()
		return
	var s := _Sched.new()
	s.t = t
	s.pid = pid
	s.cb = cb
	_sched.append(s)


# ============================================================================ execução

func _execute(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, ctx: Dictionary) -> void:
	var supreme := bool(pdef.get("supreme", false)) or int(pdef.get("tier", 1)) >= 4
	match str(eff.get("type", "")):
		"reveal":
			_exec_reveal(pid, pdef, eff, pos)
		"strike":
			_exec_strike(pid, pdef, eff, pos, ctx, supreme)
		"beam":
			_exec_beam(pid, pdef, eff, pos, supreme)
		"heal_zone":
			_exec_zone(pid, pdef, eff, pos, "heal", supreme)
		"buff_zone":
			if bool(eff.get("global", false)):
				_exec_gbuff(pid, pdef, eff, supreme)
			else:
				_exec_zone(pid, pdef, eff, pos, "buff", supreme)
		"stun_zone":
			_exec_stun(pid, pdef, eff, pos, supreme)
		"dot_zone":
			_exec_zone(pid, pdef, eff, pos, "dot", supreme)
		"spawn":
			_exec_spawn(pid, pdef, eff, pos, supreme)
		"teleport":
			_exec_teleport(pid, pdef, eff, pos, ctx)
		_:
			push_warning("PowersSystem: tipo de efeito desconhecido '%s'" % str(eff.get("type", "")))


# ------------------------------------------------------------------ reveal

func _exec_reveal(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3) -> void:
	var p := _player(pid)
	var radius := float(eff.get("radius", 25.0))
	var duration := float(eff.get("duration", 15.0))
	if game.fog != null:
		game.fog.reveal(p.team, pos, radius, duration)
	var col := Color(0.35, 0.95, 1.0, 0.8)
	if _show(pid, pos) and game.effects != null:
		game.effects.zone(pos, radius, col, duration)
		game.effects.shockwave(pos, radius, col, 0.9)
	_sfx("reveal", pos, pid)


# ------------------------------------------------------------------ strike

func _exec_strike(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, ctx: Dictionary, supreme: bool) -> void:
	var count := maxi(1, int(eff.get("count", 1)))
	var delay := maxf(0.2, float(eff.get("delay", 1.0)))
	var interval := maxf(0.0, float(eff.get("interval", 0.2)))
	var visual := str(eff.get("visual", "orbital"))
	var pattern := str(eff.get("pattern", "random"))
	var radius := float(eff.get("radius", 4.0))
	var dir := _line_dir(pid, pos, ctx)
	var pts := _strike_points(eff, pdef, pos, dir, count)
	# telegrafia: zona de aviso (vermelha)
	var warn := Color(1.0, 0.28, 0.16, 0.85)
	var total := delay + float(count - 1) * interval + 0.5
	var fx := game.effects
	if fx != null and _show(pid, pos):
		if pattern == "random" and count > 1:
			var area := maxf(float(eff.get("spread", 0.0)) + radius, float(pdef.get("radius", radius)))
			fx.zone(pos, area, warn, total)
		elif visual != "orbital":
			var step := maxi(1, ceili(float(count) / 8.0))
			for i in range(0, pts.size(), step):
				fx.zone(pts[i], radius, warn, delay + float(i) * interval + 0.3)
	var flight := 1.0
	match visual:
		"bomb":
			flight = 1.25
		"plasma":
			flight = 0.9
		"drone":
			flight = 0.8
	for i in pts.size():
		var impact_t := delay + float(i) * interval
		if visual == "orbital":
			_after(float(i) * interval, pid, Callable(self, "_start_orbital").bind(pid, eff, pts[i], supreme))
		else:
			var fl := minf(flight, impact_t)
			_after(impact_t - fl, pid, Callable(self, "_launch_hit").bind(pid, eff, pts[i], visual, fl, dir, supreme))
	_sfx("power_strike", pos, pid)
	if supreme:
		_shake(pos, 0.3, 0.5)


func _line_dir(pid: int, pos: Vector3, ctx: Dictionary) -> Vector3:
	var d: Vector3 = Vector3.ZERO
	var raw: Variant = ctx.get("dir", null)
	if raw is Vector3:
		d = Vector3((raw as Vector3).x, 0.0, (raw as Vector3).z)
	if d.length() < 0.01:
		var hub := game.get_main_hub(pid)
		if hub != null:
			d = Vector3(pos.x - hub.global_position.x, 0.0, pos.z - hub.global_position.z)
	if d.length() < 0.01:
		d = Vector3(0.0, 0.0, 1.0)
	return d.normalized()


func _strike_points(eff: Dictionary, pdef: Dictionary, pos: Vector3, dir: Vector3, count: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if count <= 1:
		out.append(pos)
		return out
	var pattern := str(eff.get("pattern", "random"))
	var spread := float(eff.get("spread", 0.0))
	if pattern == "line":
		var length := float(eff.get("length", 30.0))
		var side := Vector3(-dir.z, 0.0, dir.x)
		for i in count:
			var u := float(i) / float(count - 1) - 0.5
			var q := pos + dir * (length * u)
			if spread > 0.0:
				q += side * game.rng.randf_range(-spread, spread)
			out.append(_clamp(q))
	else:
		var rad := spread if spread > 0.0 else float(pdef.get("radius", 10.0))
		for i in count:
			var r := rad * sqrt(game.rng.randf())
			var a := game.rng.randf() * TAU
			out.append(_clamp(pos + Vector3(cos(a) * r, 0.0, sin(a) * r)))
	return out


func _start_orbital(pid: int, eff: Dictionary, hpos: Vector3, supreme: bool) -> void:
	if game.is_over:
		return
	var radius := float(eff.get("radius", 4.0))
	var delay := maxf(0.3, float(eff.get("delay", 1.0)))
	var col := _fcolor(pid)
	if game.effects != null:
		game.effects.orbital_strike(hpos, radius, delay, col)
	_after(delay, pid, Callable(self, "_strike_impact").bind(hpos, pid, eff, supreme))


func _launch_hit(pid: int, eff: Dictionary, hpos: Vector3, visual: String, fl: float, dir: Vector3, supreme: bool) -> void:
	if game.is_over:
		return
	var fx := game.effects
	var impact := Callable(self, "_strike_impact").bind(pid, eff, supreme)
	if fx == null:
		_strike_impact(hpos, pid, eff, supreme)
		return
	var rng := game.rng
	var origin := hpos
	var kind := "rocket"
	var col := Color(1.0, 0.62, 0.25)
	var speed := 40.0
	match visual:
		"missile":
			origin = hpos - dir * 26.0 + Vector3(rng.randf_range(-10.0, 10.0), 50.0, rng.randf_range(-10.0, 10.0))
			kind = "rocket"
			speed = origin.distance_to(hpos) / maxf(fl, 0.3)
		"bomb":
			origin = hpos - dir * 10.0 + Vector3(0.0, 24.0, 0.0)
			kind = "bomb"
			speed = 28.0
		"plasma":
			origin = hpos + Vector3(rng.randf_range(-12.0, 12.0), 46.0, rng.randf_range(-12.0, 12.0))
			kind = "plasma"
			col = _fcolor(pid)
			speed = origin.distance_to(hpos) / maxf(fl, 0.3)
		"drone":
			origin = hpos + Vector3(rng.randf_range(-22.0, 22.0), 38.0, rng.randf_range(-22.0, 22.0))
			kind = "plasma"
			col = Color(0.75, 1.0, 0.3)
			speed = origin.distance_to(hpos) / maxf(fl, 0.3)
		_:
			origin = hpos + Vector3(0.0, 50.0, 0.0)
	fx.launch(origin, hpos, kind, speed, impact, null, 0.0, col)


## Impacto de um ataque: dano em área aos INIMIGOS (sem pedra-papel-tesoura) + atordoamento opcional.
func _strike_impact(pos: Vector3, pid: int, eff: Dictionary, supreme: bool) -> void:
	if game == null or game.is_over:
		return
	var radius := float(eff.get("radius", 4.0))
	var damage := float(eff.get("damage", 50.0))
	var stun := float(eff.get("stun", 0.0))
	var src := _source(pid)
	if stun > 0.0:
		for e in game.query_radius(pos, radius):
			if e.alive and e.targetable and game.are_enemies(pid, e.owner_id):
				e.apply_status("stun", stun, {"stun": true})
	CombatRules.damage_area(game, pos, radius, damage, pid, -1, src, {"no_rps": true})
	if supreme and game.effects != null:
		game.effects.shockwave(pos, radius * 1.5, _fcolor(pid), 0.6)
		_shake(pos, 0.2, 0.25)


# ------------------------------------------------------------------ beam

func _exec_beam(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, supreme: bool) -> void:
	var old := _beam_of(pid)
	if old != null:
		old.t = old.dur
	var b := _Inst.new()
	b.kind = "beam"
	b.pid = pid
	b.power_id = str(pdef.get("id", ""))
	b.pos = pos
	b.goal = pos
	b.dur = float(eff.get("duration", 10.0))
	b.radius = float(eff.get("radius", 4.0))
	b.v1 = float(eff.get("dps", 100.0))
	b.v2 = maxf(0.1, float(eff.get("speed", 8.0)))
	b.flag = bool(eff.get("controllable", false))
	b.supreme = supreme
	b.color = _fcolor(pid)
	b.steer_t = 0.0
	if game.effects != null:
		b.node = game.effects.zone(pos, b.radius, Color(b.color.r, b.color.g, b.color.b, 0.85), 0.0)
	_beam_goal[pid] = pos
	_beam_stamp[pid] = game.elapsed
	_insts.append(b)
	# anúncio grandioso
	if game.effects != null:
		game.effects.shockwave(pos, b.radius * 3.0, b.color, 0.8)
		game.effects.explosion(pos, 1.4, b.color)
	_sfx("power_beam", pos, pid, 3.0)
	_shake(pos, 0.45, 0.6)


## Retorna true se o feixe terminou.
func _tick_beam(b: _Inst, delta: float) -> bool:
	var p := _player(b.pid)
	var manual := false
	if b.flag and p != null and not p.is_ai:
		var stamp := float(_beam_stamp.get(b.pid, -1000.0))
		manual = game.elapsed - stamp <= BEAM_MANUAL_GRACE
	if manual:
		b.goal = _beam_goal.get(b.pid, b.pos)
	else:
		b.steer_t -= delta
		if b.steer_t <= 0.0:
			b.steer_t = STEER_PERIOD
			b.goal = _auto_beam_goal(b)
	# movimento
	var to := Vector3(b.goal.x - b.pos.x, 0.0, b.goal.z - b.pos.z)
	var d := to.length()
	if d > 0.01:
		b.pos += to / d * minf(b.v2 * delta, d)
	b.pos = _clamp(b.pos)
	if b.node != null and is_instance_valid(b.node):
		b.node.global_position = Vector3(b.pos.x, 0.0, b.pos.z)
		b.node.visible = _show(b.pid, b.pos)
	# dano
	b.acc += delta
	while b.acc >= BEAM_PERIOD:
		b.acc -= BEAM_PERIOD
		_beam_damage(b, BEAM_PERIOD)
	# visual
	var fx := game.effects
	if fx != null:
		var from := b.pos + Vector3(-12.0, 80.0, -12.0)
		fx.beam(from, b.pos, Color(b.color.r, b.color.g, b.color.b, 1.0), 0.25, maxf(b.radius * 0.55, 1.2))
		fx.beam(from, b.pos, Color(1.0, 1.0, 1.0, 1.0), 0.2, maxf(b.radius * 0.2, 0.5))
		b.acc2 += delta
		if b.acc2 >= 0.22:
			b.acc2 = 0.0
			var a := game.rng.randf() * TAU
			var r := b.radius * 0.7 * sqrt(game.rng.randf())
			fx.explosion(b.pos + Vector3(cos(a) * r, 0.0, sin(a) * r), 0.7 if b.supreme else 0.5, b.color)
		b.acc3 += delta
		if b.acc3 >= 1.2:
			b.acc3 = 0.0
			_sfx("power_beam", b.pos, b.pid)
			_shake(b.pos, 0.12, 0.3)
	return false


func _beam_damage(b: _Inst, dt: float) -> void:
	var src := _source(b.pid)
	for e in game.query_radius(b.pos, b.radius):
		if not e.alive or not e.targetable or not game.are_enemies(b.pid, e.owner_id):
			continue
		var d := C.dist2d(e.global_position, b.pos)
		var fall := lerpf(1.0, 0.7, clampf(d / maxf(b.radius, 0.1), 0.0, 1.0))
		e.take_damage(b.v1 * dt * fall, src, -1, {"no_rps": true})


## Escolhe o ponto do aglomerado de inimigos visíveis mais denso (perto do feixe como desempate).
func _auto_beam_goal(b: _Inst) -> Vector3:
	var p := _player(b.pid)
	if p == null:
		return b.pos
	var cands: Array[Entity] = []
	for e in game.entities:
		if not is_instance_valid(e) or not e.alive or not e.targetable:
			continue
		if e.owner_id < 0 or not game.are_enemies(b.pid, e.owner_id):
			continue
		if game.fog != null and not game.fog.is_entity_visible_to_team(p.team, e):
			continue
		cands.append(e)
	if cands.is_empty():
		# sem alvos visíveis: avança para a base inimiga mais próxima
		var best_hub: Vector3 = b.pos
		var best_d := INF
		for h in game.get_hubs(-2):
			if h.alive and game.are_enemies(b.pid, h.owner_id):
				var dd := C.dist2d(h.global_position, b.pos)
				if dd < best_d:
					best_d = dd
					best_hub = h.global_position
		return best_hub
	var step := maxi(1, ceili(float(cands.size()) / 40.0))
	var best_pos: Vector3 = b.pos
	var best_score := -INF
	var r2 := b.radius * 1.3
	r2 = r2 * r2
	var i := 0
	while i < cands.size():
		var c := cands[i]
		var score := 0.0
		for o in cands:
			if C.dist2d_sq(o.global_position, c.global_position) <= r2:
				score += maxf(o.value, 20.0)
		score -= C.dist2d(c.global_position, b.pos) * 1.5
		if score > best_score:
			best_score = score
			best_pos = c.global_position
		i += step
	return Vector3(best_pos.x, 0.0, best_pos.z)


# ------------------------------------------------------------------ zonas (cura, buff, veneno)

func _exec_zone(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, kind: String, supreme: bool) -> void:
	var z := _Inst.new()
	z.kind = kind
	z.pid = pid
	z.power_id = str(pdef.get("id", ""))
	z.pos = pos
	z.dur = float(eff.get("duration", 10.0))
	z.radius = float(eff.get("radius", float(pdef.get("radius", 10.0))))
	z.supreme = supreme
	var col := Color(0.3, 1.0, 0.5, 0.8)
	match kind:
		"heal":
			z.v1 = float(eff.get("hps", 40.0))
			z.v2 = float(eff.get("shield_hps", 0.0))
			z.flag = bool(eff.get("affects_buildings", false))
			col = Color(0.3, 1.0, 0.5, 0.8)
			_sfx("power_heal", pos, pid)
		"buff":
			z.mult = (eff.get("mult", {}) as Dictionary).duplicate()
			z.affects = str(eff.get("affects", "allies"))
			col = Color(0.4, 0.7, 1.0, 0.8) if z.affects == "allies" else Color(0.85, 0.35, 1.0, 0.8)
			_sfx("power_heal" if z.affects == "allies" else "power_emp", pos, pid)
		"dot":
			z.v1 = float(eff.get("dps", 20.0))
			col = Color(0.6, 1.0, 0.2, 0.8)
			_sfx("power_strike", pos, pid, -4.0)
	z.color = col
	if game.effects != null and _show(pid, pos):
		z.node = game.effects.zone(pos, z.radius, col, z.dur)
		game.effects.shockwave(pos, z.radius, col, 0.7)
	_insts.append(z)


func _tick_zone(z: _Inst, delta: float) -> bool:
	z.acc += delta
	var period := DOT_PERIOD if z.kind == "dot" else ZONE_PERIOD
	while z.acc >= period:
		z.acc -= period
		match z.kind:
			"heal":
				_heal_pulse(z, period)
			"buff":
				_buff_pulse(z)
			"dot":
				_dot_pulse(z, period)
	# pulso visual suave
	z.acc2 += delta
	if z.acc2 >= 1.6:
		z.acc2 = 0.0
		if game.effects != null and _show(z.pid, z.pos):
			game.effects.shockwave(z.pos, z.radius * 0.9, z.color, 0.9)
	return false


func _heal_pulse(z: _Inst, dt: float) -> void:
	for e in game.query_radius(z.pos, z.radius):
		if not e.alive or e.owner_id < 0 or not game.are_allies(z.pid, e.owner_id):
			continue
		if e.kind != C.Kind.UNIT and not z.flag:
			continue
		e.heal(z.v1 * dt)
		if z.v2 > 0.0:
			e.restore_shield(z.v2 * dt)


func _buff_pulse(z: _Inst) -> void:
	var sid := "power_" + z.power_id
	var enemies := z.affects == "enemies"
	for e in game.query_radius(z.pos, z.radius):
		if not e.alive or e.owner_id < 0 or not e.targetable:
			continue
		if enemies:
			if not game.are_enemies(z.pid, e.owner_id):
				continue
		elif not game.are_allies(z.pid, e.owner_id):
			continue
		e.apply_status(sid, 0.7, {"mult": z.mult})


func _dot_pulse(z: _Inst, dt: float) -> void:
	var src := _source(z.pid)
	for e in game.query_radius(z.pos, z.radius):
		if not e.alive or not e.targetable or not game.are_enemies(z.pid, e.owner_id):
			continue
		e.take_damage(z.v1 * dt, src, -1, {"no_rps": true, "is_dot": true})


# ------------------------------------------------------------------ buff global

func _exec_gbuff(pid: int, pdef: Dictionary, eff: Dictionary, supreme: bool) -> void:
	var z := _Inst.new()
	z.kind = "gbuff"
	z.pid = pid
	z.power_id = str(pdef.get("id", ""))
	z.pos = _anchor(pid)
	z.dur = float(eff.get("duration", 10.0))
	z.mult = (eff.get("mult", {}) as Dictionary).duplicate()
	z.supreme = supreme
	z.color = Color(1.0, 0.75, 0.25, 0.9)
	_insts.append(z)
	_gbuff_apply(z)
	var fx := game.effects
	if fx != null:
		var n := 0
		for u in game.get_units(pid):
			if n >= 24:
				break
			if u.alive and u.visible_to_local:
				fx.shockwave(u.global_position, 3.5, z.color, 0.6)
				n += 1
		fx.shockwave(z.pos, 22.0, z.color, 0.9)
	_sfx("power_heal", z.pos, pid)
	_shake(z.pos, 0.2, 0.3)


func _gbuff_apply(z: _Inst) -> void:
	var sid := "power_" + z.power_id
	for u in game.get_units(z.pid):
		if u.alive:
			u.apply_status(sid, 0.9, {"mult": z.mult})


func _tick_gbuff(z: _Inst, delta: float) -> bool:
	z.acc += delta
	if z.acc >= 0.5:
		z.acc = 0.0
		_gbuff_apply(z)
	return false


# ------------------------------------------------------------------ stun

func _exec_stun(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, supreme: bool) -> void:
	var radius := float(eff.get("radius", 12.0))
	var stun := float(eff.get("stun", 3.0))
	var damage := float(eff.get("damage", 0.0))
	var affects: Array = eff.get("affects", [])
	var col := _fcolor(pid)
	var fx := game.effects
	if fx != null:
		fx.shockwave(pos, radius, col, 0.7)
		fx.shockwave(pos, radius * 0.6, Color(1.0, 1.0, 1.0, 0.9), 0.5)
		fx.explosion(pos, 1.6 if supreme else 1.0, col)
		if supreme:
			fx.orbital_strike(pos, radius * 0.5, 0.4, col)
	for e in game.query_radius(pos, radius):
		if not e.alive or not e.targetable or not game.are_enemies(pid, e.owner_id):
			continue
		if not affects.is_empty() and not affects.has(C.uclass_to_string(e.uclass)):
			continue
		e.apply_status("stun", stun, {"stun": true})
	if damage > 0.0:
		CombatRules.damage_area(game, pos, radius, damage, pid, -1, _source(pid), {"no_rps": true}, affects)
	_sfx("power_emp", pos, pid, 3.0 if supreme else 0.0)
	_shake(pos, 0.5 if supreme else 0.3, 0.5)
	# segunda onda (feedback)
	_after(0.25, pid, Callable(self, "_stun_echo").bind(pos, radius, col))


func _stun_echo(pos: Vector3, radius: float, col: Color) -> void:
	if game.effects != null:
		game.effects.shockwave(pos, radius * 1.1, col, 0.6)


# ------------------------------------------------------------------ spawn

func _exec_spawn(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, supreme: bool) -> void:
	var list: Array[String] = []
	var entries: Array = eff.get("units", [])
	for entry in entries:
		var d: Dictionary = entry
		for k in maxi(1, int(d.get("count", 1))):
			list.append(str(d.get("id", "")))
	var n := list.size()
	if n == 0:
		return
	var pods := bool(eff.get("pods", false))
	var tmp := float(eff.get("temporary", 0.0))
	var idmg := float(eff.get("impact_damage", 0.0))
	var irad := float(eff.get("impact_radius", 0.0))
	# impact_damage = dano total aproximado a um alvo no centro: dividido entre as cápsulas
	var per_pod := idmg * 1.5 / float(n)
	var facing := _facing(pid, pos)
	var col := _fcolor(pid)
	var offs := _ring_offsets(n, 5.0 if pods else 4.0)
	for i in n:
		var q := _clamp(pos + offs[i])
		if pods:
			var delay := 1.5 + 0.22 * float(i)
			var cb := Callable(self, "_pod_landed").bind(pid, list[i], q, facing, tmp, per_pod, irad, supreme)
			if game.effects != null:
				game.effects.drop_pod(q, delay, col, cb)
			else:
				_after(delay, pid, cb)
		else:
			if game.effects != null:
				game.effects.teleport_flash(q, col)
			_spawn_one(pid, list[i], q, facing, tmp)
	if not pods:
		_sfx("power_spawn", pos, pid)
	if supreme:
		_shake(pos, 0.3, 0.6)


func _pod_landed(pid: int, unit_id: String, q: Vector3, facing: float, tmp: float, dmg: float, irad: float, supreme: bool) -> void:
	if game == null or game.is_over:
		return
	var p := _player(pid)
	if p == null or not p.alive:
		return
	if dmg > 0.0 and irad > 0.0:
		CombatRules.damage_area(game, q, irad, dmg, pid, -1, _source(pid), {"no_rps": true})
		if game.effects != null:
			game.effects.shockwave(q, irad, _fcolor(pid), 0.5)
			if supreme:
				game.effects.explosion(q, 1.8, _fcolor(pid))
	_spawn_one(pid, unit_id, q, facing, tmp)


func _spawn_one(pid: int, unit_id: String, q: Vector3, facing: float, tmp: float) -> void:
	var p := _player(pid)
	if p == null or not p.alive:
		return
	game.spawn_unit(pid, unit_id, q, facing, false, tmp)


## Posições (offsets) em anéis concêntricos: 1 no centro, depois 6, 12, 18...
func _ring_offsets(n: int, spacing: float) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if n <= 0:
		return out
	out.append(Vector3.ZERO)
	var ring := 1
	while out.size() < n:
		var cap := 6 * ring
		for k in cap:
			if out.size() >= n:
				break
			var a := TAU * float(k) / float(cap) + float(ring) * 0.5
			out.append(Vector3(cos(a), 0.0, sin(a)) * spacing * float(ring))
		ring += 1
	return out


func _facing(pid: int, pos: Vector3) -> float:
	var hub := game.get_main_hub(pid)
	if hub != null:
		var d := Vector3(pos.x - hub.global_position.x, 0.0, pos.z - hub.global_position.z)
		if d.length() > 0.5:
			return C.yaw_to(d)
	return 0.0


# ------------------------------------------------------------------ teleport

## Unidades (próprias, vivas) que serão teletransportadas: seleção do contexto ou o exército (até max_units).
func _teleport_units(pid: int, eff: Dictionary, pos: Vector3, context: Dictionary) -> Array[Unit]:
	var out: Array[Unit] = []
	var max_units := maxi(1, int(eff.get("max_units", 12)))
	var raw: Variant = context.get("units", [])
	if raw is Array:
		for o in (raw as Array):
			if o is Unit and is_instance_valid(o):
				var u: Unit = o
				if u.alive and u.owner_id == pid and not out.has(u):
					out.append(u)
					if out.size() >= max_units:
						return out
	if not out.is_empty():
		return out
	var army: Array[Unit] = []
	for u in game.get_units(pid):
		if u.alive and u.targetable:
			army.append(u)
	army.sort_custom(func(a: Unit, b: Unit) -> bool:
		return C.dist2d_sq(a.global_position, pos) > C.dist2d_sq(b.global_position, pos))
	for u in army:
		out.append(u)
		if out.size() >= max_units:
			break
	return out


func _exec_teleport(pid: int, pdef: Dictionary, eff: Dictionary, pos: Vector3, ctx: Dictionary) -> void:
	var units: Array = ctx.get("_units", [])
	var col := _fcolor(pid)
	var fx := game.effects
	var max_r := 1.0
	for o in units:
		var u: Unit = o
		max_r = maxf(max_r, u.radius)
	var spacing := maxf(3.0, max_r * 2.0 + 0.8)
	var origins: Array[Vector3] = []
	var idx := 0
	for o in units:
		var u: Unit = o
		if not is_instance_valid(u) or not u.alive:
			continue
		# flash na origem (um por aglomerado de ~8 m)
		var near := false
		for og in origins:
			if C.dist2d_sq(og, u.global_position) < 64.0:
				near = true
				break
		if not near and origins.size() < 6:
			origins.append(u.global_position)
			if fx != null:
				fx.teleport_flash(u.global_position, col)
		var r := spacing * sqrt(float(idx) + 0.5) * 0.9
		var a := float(idx) * 2.39996
		var dest := _clamp(pos + Vector3(cos(a) * r, 0.0, sin(a) * r))
		if not u.is_air:
			dest = game.pathfinder.nearest_free(dest)
		u.teleport_to(dest)
		u.order_stop()
		idx += 1
	if fx != null:
		fx.teleport_flash(pos, col)
		fx.shockwave(pos, float(eff.get("radius", 12.0)), col, 0.7)
	_sfx("teleport", pos, pid)


# ============================================================================ utilidades

func _anchor(pid: int) -> Vector3:
	var hub := game.get_main_hub(pid)
	if hub != null:
		return Vector3(hub.global_position.x, 0.0, hub.global_position.z)
	var p := _player(pid)
	if p != null:
		return Vector3(p.start_pos.x, 0.0, p.start_pos.z)
	return Vector3.ZERO


func _clamp(pos: Vector3) -> Vector3:
	if game != null and game.map != null:
		return game.map.clamp_to_bounds(pos, 1.0)
	return pos


## Entidade usada como "atacante" dos poderes (base principal): credita abates, LP e estatísticas.
func _source(pid: int) -> Entity:
	var hub := game.get_main_hub(pid)
	if hub != null and is_instance_valid(hub) and hub.alive:
		return hub
	for s in game.get_structures(pid):
		if is_instance_valid(s) and s.alive:
			return s
	for u in game.get_units(pid):
		if is_instance_valid(u) and u.alive:
			return u
	return null


## Cor do poder = brilho da facção do jogador.
func _fcolor(pid: int) -> Color:
	var p := _player(pid)
	if p == null:
		return Color(1.0, 0.7, 0.3)
	var cols: Dictionary = p.faction.get("colors", {})
	var c: Variant = cols.get("glow", null)
	if c is Color:
		return c
	return p.color


## O jogador local deve ver os efeitos desta área? (aliados sempre; inimigos só em área visível.)
func _show(pid: int, pos: Vector3) -> bool:
	var lp := game.get_local_player()
	var p := _player(pid)
	if lp == null or p == null:
		return true
	if lp.team == p.team:
		return true
	return game.is_visible_to(lp.id, pos)


func _sfx(snd: String, pos: Vector3, pid: int, vol: float = 0.0) -> void:
	if _headless or not _show(pid, pos):
		return
	Sfx.play(snd, pos, vol)


func _shake(pos: Vector3, intensity: float, duration: float) -> void:
	if _headless or game == null:
		return
	var rig: RTSCamera = game.camera_rig
	if rig == null or not is_instance_valid(rig) or not Settings.screen_shake:
		return
	var d := C.dist2d(rig.get_focus(), pos)
	if d > 90.0:
		return
	rig.shake(intensity * (1.0 - 0.6 * d / 90.0), duration)


## Feedback ao conjurar: texto flutuante e notificação do poder do jogador.
func _cast_feedback(pid: int, pdef: Dictionary, pos: Vector3) -> void:
	var p := _player(pid)
	if p == null:
		return
	var pname := str(pdef.get("name", ""))
	if game.effects != null and _show(pid, pos):
		game.effects.floating_text(pos + Vector3(0.0, 4.0, 0.0), pname, _fcolor(pid))
	if p.is_local or p == game.get_local_player():
		game.notify(pid, "%s!" % pname, "info", pos)


## Aviso ao jogador local quando um poder INIMIGO ofensivo cai perto de suas unidades/estruturas visíveis.
func _warn_enemy(pid: int, pdef: Dictionary, pos: Vector3) -> void:
	var lp := game.get_local_player()
	if lp == null or not lp.is_local or not game.are_enemies(lp.id, pid):
		return
	var eff: Dictionary = pdef.get("effect", {})
	var etype := str(eff.get("type", ""))
	var text := ""
	var reach := float(eff.get("radius", 8.0))
	match etype:
		"strike":
			match str(eff.get("visual", "orbital")):
				"orbital":
					text = "Ataque orbital inimigo!"
				"missile":
					text = "Bombardeio de mísseis inimigo!"
				"bomb":
					text = "Bombardeio aéreo inimigo!"
				"drone":
					text = "Enxame de drones inimigo!"
				_:
					text = "Ataque inimigo!"
			reach = float(eff.get("length", 0.0)) * 0.5 + float(eff.get("spread", 0.0)) + reach
		"beam":
			text = "Feixe orbital inimigo!"
			reach += 12.0
		"stun_zone":
			text = "Pulso inimigo detectado!"
		"dot_zone":
			text = "Nuvem tóxica inimiga!"
		"spawn":
			if float(eff.get("impact_damage", 0.0)) <= 0.0:
				return
			text = "Cápsulas de assalto inimigas!"
			reach = float(eff.get("impact_radius", 6.0)) + 8.0
		_:
			return
	if not game.is_visible_to(lp.id, pos):
		return
	var near := false
	for e in game.query_radius(pos, reach + 8.0):
		if e.alive and e.owner_id >= 0 and game.are_allies(lp.id, e.owner_id):
			near = true
			break
	if not near:
		return
	game.notify(lp.id, text, "alert", pos)
	EventBus.minimap_ping.emit(pos, Color(1.0, 0.25, 0.2))
	if not _headless:
		Sfx.play_ui("alert_attack")
