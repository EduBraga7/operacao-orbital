class_name PlayerController
extends Node
## Entrada do jogador humano local: seleção, ordens, grupos de controle, modos de mira, atalhos.
## OWNER: agente input.
##
## Controles (pt-BR, ver docs/ARCHITECTURE.md §Controles):
##  Clique esq / arrastar: selecionar (Shift adiciona; duplo clique ou Ctrl+clique = mesmo tipo na tela)
##  Clique esq em base/prédio/slot/torreta/local de expansão próprio: seleciona e abre menu radial (hud.open_context_menu)
##  Clique dir: mover / atacar inimigo / capturar ponto; com base selecionada: ponto de reunião
##  F + clique esq ou Ctrl + clique dir: ataque em marcha | X: parar | H: manter posição | R: habilidade
##  Ctrl+1..9 salvar grupo, 1..9 selecionar (toque duplo centraliza) | Ctrl+A: todo o exército
##  F1..F4: poderes de líder (na ordem da lista do comandante) | Tab: alterna subgrupo de tipo na seleção
##  Espaço: ir ao último alerta | Home/Backspace: ir à base principal | Esc: cancelar mira / menu de pausa
##  P ou Pause: pausar | + / -: velocidade (só com 1 humano)
## Não processa cliques quando hud.is_mouse_over_ui().
## Só emite ordens se o jogador local NÃO for IA e a partida não estiver encerrada.
##
## Testes: use handle_event(ev) (equivale a _unhandled_input) e set_virtual_mouse(pos).

enum Mode { NORMAL, ATTACK_MOVE, ABILITY_TARGET, POWER_TARGET, RALLY }

const DRAG_THRESHOLD := 6.0
const DOUBLE_CLICK_S := 0.35
const DOUBLE_TAP_S := 0.45
const MIN_PICK_PX := 15.0
const PICK_SLACK_PX := 5.0
const SPEED_STEPS: Array[float] = [0.5, 1.0, 1.5, 2.0]

var game: Game = null
var player: PlayerState = null
var selected: Array[Entity] = []
## grupo (1..9) -> Array[Entity]
var control_groups: Dictionary = {}
var mode: int = Mode.NORMAL
## poder em mira (Mode.POWER_TARGET)
var pending_power: String = ""
## Caixa de arrasto ativa (coordenadas de tela) para o WorldOverlay desenhar.
var drag_active: bool = false
var drag_rect: Rect2 = Rect2()
var last_alert_pos: Vector3 = Vector3.INF
## Subgrupo ativo (unit_id) dentro da seleção — a habilidade (R) usa as unidades desse tipo.
var active_unit_id: String = ""
## Testes: permite ordens mesmo com MatchConfig.is_test/spectator.
var allow_in_test: bool = false

var _lmb_down: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _mouse: Vector2 = Vector2.ZERO
var _virtual_mouse: bool = false
var _last_click_t: float = -10.0
var _last_click_pos: Vector2 = Vector2(-999, -999)
var _last_click_ent: Entity = null
var _last_group_key: int = 0
var _last_group_t: float = -10.0
var _last_select_sfx: float = -10.0
var _fake_now: float = -1.0
var _ability_units: Array[Unit] = []
var _prune_t: float = 0.0
var _cursor_shape: int = -1
var _hover_t: float = 0.0
var _hover_ent: Entity = null
var _headless: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	if not EventBus.entity_died.is_connected(_on_entity_died):
		EventBus.entity_died.connect(_on_entity_died)
	if not EventBus.notify.is_connected(_on_notify):
		EventBus.notify.connect(_on_notify)
	if not EventBus.match_ended.is_connected(_on_match_ended):
		EventBus.match_ended.connect(_on_match_ended)


func _exit_tree() -> void:
	if EventBus.entity_died.is_connected(_on_entity_died):
		EventBus.entity_died.disconnect(_on_entity_died)
	if EventBus.notify.is_connected(_on_notify):
		EventBus.notify.disconnect(_on_notify)
	if EventBus.match_ended.is_connected(_on_match_ended):
		EventBus.match_ended.disconnect(_on_match_ended)
	if _cursor_shape != -1 and not _headless:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func setup(p_game: Game, p_player: PlayerState) -> void:
	game = p_game
	player = p_player
	selected.clear()
	control_groups.clear()
	mode = Mode.NORMAL
	pending_power = ""
	drag_active = false
	_lmb_down = false
	last_alert_pos = Vector3.INF
	active_unit_id = ""
	_ability_units.clear()


# ====================================================================== estado

## O jogador local pode emitir ordens agora?
func can_order() -> bool:
	if game == null or not is_instance_valid(game) or player == null or not is_instance_valid(player):
		return false
	if player.is_ai or not player.alive or game.is_over:
		return false
	if not allow_in_test and (MatchConfig.spectator or MatchConfig.is_test):
		return false
	return true


func _paused() -> bool:
	return is_inside_tree() and get_tree().paused


func _pid() -> int:
	return player.id if player != null else -1


func _now() -> float:
	if _fake_now >= 0.0:
		return _fake_now
	return float(Time.get_ticks_msec()) / 1000.0


## Testes: fixa o relógio usado em duplo clique/toque.
func set_fake_time(t: float) -> void:
	_fake_now = t


## Testes: fixa a posição do mouse (ignora o mouse real).
func set_virtual_mouse(pos: Vector2) -> void:
	_virtual_mouse = true
	_mouse = pos


func get_mouse_screen_pos() -> Vector2:
	if _virtual_mouse:
		return _mouse
	if is_inside_tree():
		return get_viewport().get_mouse_position()
	return _mouse


func _rig() -> RTSCamera:
	if game == null or not is_instance_valid(game):
		return null
	var r: RTSCamera = game.camera_rig
	if r == null or not is_instance_valid(r):
		return null
	return r


func _cam() -> Camera3D:
	var r := _rig()
	if r == null or r.camera == null or not r.camera.is_inside_tree():
		return null
	return r.camera


func _hud() -> HUD:
	if game == null or not is_instance_valid(game):
		return null
	var h: HUD = game.hud
	if h == null or not is_instance_valid(h):
		return null
	return h


func _toast(text: String, kind: String = "info") -> void:
	var h := _hud()
	if h != null:
		h.show_toast(text, kind)


func _mouse_over_ui() -> bool:
	var h := _hud()
	return h != null and h.is_mouse_over_ui()


func _menu_open() -> bool:
	var h := _hud()
	return h != null and h.is_context_menu_open()


# ===================================================================== seleção

func _prune() -> void:
	var changed := false
	var keep: Array[Entity] = []
	for e in selected:
		if is_instance_valid(e) and e.alive:
			keep.append(e)
		else:
			changed = true
	if changed:
		for e in selected:
			if is_instance_valid(e) and e.selected and not keep.has(e):
				e.set_selected(false)
		selected = keep
		_refresh_active()
		EventBus.selection_changed.emit(selected.duplicate())
	for k in control_groups.keys():
		var arr: Array = control_groups[k]
		var out: Array = []
		for e in arr:
			if is_instance_valid(e) and (e as Entity).alive:
				out.append(e)
		control_groups[k] = out


func _is_own(e: Entity) -> bool:
	return e != null and is_instance_valid(e) and e.owner_id >= 0 and e.owner_id == _pid()


## Reduz uma lista candidata às regras de seleção: unidades próprias (várias) ou uma única entidade.
func _normalize(list: Array) -> Array[Entity]:
	var own_units: Array[Entity] = []
	var first: Entity = null
	for e in list:
		if not is_instance_valid(e) or not (e is Entity):
			continue
		var ent: Entity = e
		if not ent.alive or not ent.selectable:
			continue
		if first == null:
			first = ent
		if ent is Unit and _is_own(ent) and not own_units.has(ent):
			own_units.append(ent)
	if not own_units.is_empty():
		return own_units
	var out: Array[Entity] = []
	if first != null:
		out.append(first)
	return out


## Define/atualiza a seleção. additive = adiciona à seleção atual (unidades próprias).
func select_entities(list: Array, additive: bool = false) -> void:
	_prune()
	var cand: Array = []
	if additive:
		cand.append_array(selected)
	cand.append_array(list)
	_set_selection(_normalize(cand))


func _set_selection(new_sel: Array[Entity]) -> void:
	var same := new_sel.size() == selected.size()
	if same:
		for i in new_sel.size():
			if new_sel[i] != selected[i]:
				same = false
				break
	if same:
		return
	for e in selected:
		if is_instance_valid(e) and e.selected and not new_sel.has(e):
			e.set_selected(false)
	for e in new_sel:
		if is_instance_valid(e) and not e.selected:
			e.set_selected(true)
	selected = new_sel
	_refresh_active()
	EventBus.selection_changed.emit(selected.duplicate())


func clear_selection() -> void:
	if selected.is_empty():
		return
	for e in selected:
		if is_instance_valid(e) and e.selected:
			e.set_selected(false)
	selected = []
	active_unit_id = ""
	EventBus.selection_changed.emit(selected.duplicate())


func get_selected_units() -> Array[Unit]:
	_prune()
	var out: Array[Unit] = []
	for e in selected:
		if e is Unit:
			out.append(e)
	return out


## Unidades selecionadas que pertencem ao jogador local.
func get_own_selected_units() -> Array[Unit]:
	var out: Array[Unit] = []
	for u in get_selected_units():
		if _is_own(u):
			out.append(u)
	return out


## Se a seleção atual é uma estrutura única (BaseHub/Building/Turret), retorna-a; senão null.
func get_selected_structure() -> Entity:
	_prune()
	if selected.size() != 1:
		return null
	var e: Entity = selected[0]
	if e.kind == C.Kind.HUB or e.kind == C.Kind.BUILDING or e.kind == C.Kind.TURRET:
		return e
	return null


## Unidades do subgrupo ativo (tipo escolhido com Tab).
func get_active_units() -> Array[Unit]:
	var out: Array[Unit] = []
	var own := get_own_selected_units()
	for u in own:
		if u.unit_id == active_unit_id:
			out.append(u)
	if out.is_empty():
		return own
	return out


func get_subgroup_ids() -> Array[String]:
	var ids: Array[String] = []
	for u in get_own_selected_units():
		if not ids.has(u.unit_id):
			ids.append(u.unit_id)
	return ids


func _refresh_active() -> void:
	var ids := get_subgroup_ids()
	if ids.is_empty():
		active_unit_id = ""
		return
	if ids.has(active_unit_id):
		return
	# padrão: primeiro tipo com habilidade
	for u in get_own_selected_units():
		if u.has_ability():
			active_unit_id = u.unit_id
			return
	active_unit_id = ids[0]


func cycle_subgroup() -> void:
	var ids := get_subgroup_ids()
	if ids.size() < 2:
		return
	var i := ids.find(active_unit_id)
	active_unit_id = ids[(i + 1) % ids.size()]
	var nm := active_unit_id
	for u in get_own_selected_units():
		if u.unit_id == active_unit_id:
			nm = str(u.def.get("short", u.def.get("name", active_unit_id)))
			break
	_toast("Subgrupo ativo: %s" % nm)
	EventBus.selection_changed.emit(selected.duplicate())


func _on_entity_died(e: Entity, _killer: Entity) -> void:
	if e == null:
		return
	if selected.has(e):
		selected.erase(e)
		if is_instance_valid(e) and e.selected:
			e.set_selected(false)
		_refresh_active()
		EventBus.selection_changed.emit(selected.duplicate())
	for k in control_groups.keys():
		(control_groups[k] as Array).erase(e)
	if e is Unit and _ability_units.has(e):
		_ability_units.erase(e)


func _on_notify(pid: int, _text: String, kind: String, world_pos: Vector3) -> void:
	if kind != "alert" and kind != "warn":
		return
	if pid != -1 and pid != _pid():
		return
	if world_pos != Vector3.INF and is_finite(world_pos.x):
		last_alert_pos = world_pos


func _on_match_ended(_team: int, _stats: Dictionary) -> void:
	cancel_targeting()
	drag_active = false
	_lmb_down = false


func _play_select_sfx() -> void:
	var t := _now()
	if t - _last_select_sfx < 0.12:
		return
	_last_select_sfx = t
	Sfx.play_ui("select")
	var pid := _pid()
	for e in selected:
		if is_instance_valid(e) and e is Unit and e.alive and e.owner_id == pid:
			Sfx.play_unit_voice(e, "select")
			break


# ======================================================================= picking

## Ponto do chão sob o mouse (Vector3.INF se nenhum).
func get_mouse_world_pos() -> Vector3:
	var r := _rig()
	if r == null:
		return Vector3.INF
	return r.screen_to_ground(get_mouse_screen_pos())


func _ground_at(screen: Vector2) -> Vector3:
	var r := _rig()
	if r == null:
		return Vector3.INF
	return r.screen_to_ground(screen)


func _pickable(e: Entity) -> bool:
	if not is_instance_valid(e) or not e.alive or not e.selectable:
		return false
	if e is ExpansionSite or e is SupplyCrate:
		return false
	if e.owner_id == _pid() or e.owner_id < 0:
		return true
	if e is Unit:
		return e.visible_to_local
	return e.visible_to_local or e.seen_by_local


## Raio de seleção em pixels da entidade (mínimo forgiving).
func _screen_radius(cam: Camera3D, e: Entity, center: Vector3) -> float:
	var right: Vector3 = cam.global_transform.basis.x
	var a: Vector2 = cam.unproject_position(center)
	var b: Vector2 = cam.unproject_position(center + right * maxf(e.radius, 0.5))
	return maxf(a.distance_to(b), MIN_PICK_PX)


## Melhor entidade sob a posição de tela: unidades próprias > outras unidades > estruturas/neutros.
func pick_entity(screen: Vector2) -> Entity:
	var cam := _cam()
	if cam == null or game == null:
		return null
	var ground := _ground_at(screen)
	var best: Entity = null
	var best_key: float = INF
	for e in game.entities:
		if not _pickable(e):
			continue
		var bucket: int = 2
		if e is Unit:
			bucket = 0 if e.owner_id == _pid() else 1
		var center: Vector3 = e.global_position + Vector3.UP * (e.height * 0.5)
		var d: float = INF
		if not cam.is_position_behind(center):
			var sp: Vector2 = cam.unproject_position(center)
			var rr: float = _screen_radius(cam, e, center) + PICK_SLACK_PX
			var dd: float = sp.distance_to(screen)
			if dd <= rr:
				d = dd / rr
		if bucket == 2 and ground != Vector3.INF:
			var er: float = e.radius + 0.4
			var gd: float = C.dist2d(ground, e.global_position)
			if gd <= er:
				d = minf(d, gd / er)
		if d > 1.0:
			continue
		var key: float = float(bucket) * 10.0 + d
		if key < best_key:
			best_key = key
			best = e
	return best


## Slot de construção/torreta vazio de uma base própria, ou local de expansão livre, perto do ponto do chão.
func pick_slot(ground: Vector3) -> Object:
	if game == null or ground == Vector3.INF:
		return null
	var best: Object = null
	var best_d: float = INF
	for hub in game.get_hubs(_pid()):
		if not is_instance_valid(hub) or not hub.alive:
			continue
		for s in hub.slots:
			if is_instance_valid(s) and s.is_empty():
				var d: float = C.dist2d(ground, s.global_position)
				if d <= s.get_pick_radius() and d < best_d:
					best_d = d
					best = s
		for ts in hub.turret_slots:
			if is_instance_valid(ts) and ts.is_empty():
				var d2: float = C.dist2d(ground, ts.global_position)
				if d2 <= ts.get_pick_radius() and d2 < best_d:
					best_d = d2
					best = ts
	for site in game.get_expansion_sites():
		if is_instance_valid(site) and site.is_free():
			var d3: float = C.dist2d(ground, site.global_position)
			if d3 <= site.get_pick_radius() and d3 < best_d:
				best_d = d3
				best = site
	return best


# ================================================================ entrada (eventos)

func _input(event: InputEvent) -> void:
	# solta o botão esquerdo mesmo se o mouse estiver sobre a GUI (não consome)
	if event is InputEventMouseButton and _lmb_down:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			handle_event(event)


func _unhandled_input(event: InputEvent) -> void:
	handle_event(event)


## Despacha um evento de entrada (usado por _unhandled_input/_input e pelos testes).
func handle_event(event: InputEvent) -> void:
	if game == null or not is_instance_valid(game):
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		_mouse = mm.position
		_on_motion(mm.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		_mouse = mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_on_left_press(mb)
			else:
				_on_left_release(mb)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_on_right_press(mb)
	elif event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and not k.echo:
			_on_key(k)


func _consume() -> void:
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func _on_motion(pos: Vector2) -> void:
	if _lmb_down and mode == Mode.NORMAL:
		if not drag_active and pos.distance_to(_press_pos) > DRAG_THRESHOLD:
			drag_active = true
		if drag_active:
			drag_rect = Rect2(_press_pos, Vector2.ZERO).expand(pos)


func _on_left_press(mb: InputEventMouseButton) -> void:
	if _paused() or _mouse_over_ui():
		return
	if mode != Mode.NORMAL:
		_confirm_target(mb.position, mb.shift_pressed)
		_consume()
		return
	if _menu_open():
		var h := _hud()
		if h != null:
			h.close_context_menu()
	_lmb_down = true
	_press_pos = mb.position
	drag_active = false
	drag_rect = Rect2(mb.position, Vector2.ZERO)


func _on_left_release(mb: InputEventMouseButton) -> void:
	if not _lmb_down:
		return
	_lmb_down = false
	var was_drag := drag_active
	var rect := drag_rect
	drag_active = false
	drag_rect = Rect2()
	if _paused():
		return
	if was_drag:
		box_select(rect, mb.shift_pressed)
		return
	var t := _now()
	var ent := pick_entity(mb.position)
	var dbl := ent != null and ent == _last_click_ent and (t - _last_click_t) <= DOUBLE_CLICK_S \
			and mb.position.distance_to(_last_click_pos) < 14.0
	click_at(mb.position, mb.shift_pressed, mb.ctrl_pressed, dbl)
	_last_click_t = t
	_last_click_pos = mb.position
	_last_click_ent = ent


func _on_right_press(mb: InputEventMouseButton) -> void:
	if _paused():
		return
	if mode != Mode.NORMAL:
		cancel_targeting()
		_consume()
		return
	if _mouse_over_ui():
		return
	if _menu_open():
		var h := _hud()
		if h != null:
			h.close_context_menu()
		return
	order_at(mb.position, mb.shift_pressed, mb.ctrl_pressed)


# ------------------------------------------------------------- cliques (lógica)

## Clique esquerdo "seco" (sem arrasto) no modo normal.
func click_at(pos: Vector2, shift: bool = false, ctrl: bool = false, double: bool = false) -> void:
	_prune()
	var ground := _ground_at(pos)
	var ent := pick_entity(pos)
	var slot: Object = pick_slot(ground)
	if slot != null and not (ent is Unit):
		var blocked := false
		if ent != null and ground != Vector3.INF:
			blocked = C.dist2d(ground, ent.global_position) <= ent.radius
		if not blocked:
			var h := _hud()
			if h != null:
				h.open_context_menu(slot, pos)
			return
	if ent == null:
		if not shift:
			clear_selection()
		return
	if ent is Unit:
		var own := _is_own(ent)
		if own and (ctrl or double):
			_select_same_type(ent, shift)
		elif shift and own:
			_toggle(ent)
		else:
			select_entities([ent])
		if own:
			_play_select_sfx()
		return
	# estrutura / neutro
	select_entities([ent])
	if _is_own(ent) and (ent.kind == C.Kind.HUB or ent.kind == C.Kind.BUILDING or ent.kind == C.Kind.TURRET):
		var h2 := _hud()
		if h2 != null:
			h2.open_context_menu(ent, pos)


func _toggle(e: Entity) -> void:
	var cur: Array[Entity] = selected.duplicate()
	if cur.has(e):
		cur.erase(e)
		_set_selection(cur)
	else:
		select_entities([e], true)


func _viewport_rect() -> Rect2:
	if is_inside_tree():
		return get_viewport().get_visible_rect()
	return Rect2(0, 0, 1152, 648)


func _select_same_type(ref: Entity, additive: bool) -> void:
	var cam := _cam()
	if cam == null or not (ref is Unit):
		return
	var uid: String = (ref as Unit).unit_id
	var vr := _viewport_rect()
	var list: Array = []
	for u in game.get_units(_pid()):
		if not is_instance_valid(u) or not u.alive or not u.selectable or u.unit_id != uid:
			continue
		var c: Vector3 = u.global_position + Vector3.UP * (u.height * 0.5)
		if cam.is_position_behind(c):
			continue
		if vr.has_point(cam.unproject_position(c)):
			list.append(u)
	if list.is_empty():
		list.append(ref)
	select_entities(list, additive)


## Seleção por caixa (coordenadas de tela): unidades próprias dentro do retângulo.
func box_select(rect: Rect2, additive: bool = false) -> void:
	var cam := _cam()
	if cam == null or game == null:
		return
	var list: Array = []
	var r := rect.abs().grow(3.0)
	for u in game.get_units(_pid()):
		if not is_instance_valid(u) or not u.alive or not u.selectable:
			continue
		var c: Vector3 = u.global_position + Vector3.UP * (u.height * 0.5)
		if cam.is_position_behind(c):
			continue
		if r.has_point(cam.unproject_position(c)):
			list.append(u)
	if list.is_empty():
		if not additive:
			clear_selection()
		return
	select_entities(list, additive)
	_play_select_sfx()


## Seleciona todo o exército (unidades próprias).
func select_all_army() -> void:
	if game == null:
		return
	var list: Array = []
	for u in game.get_units(_pid()):
		if is_instance_valid(u) and u.alive and u.selectable:
			list.append(u)
	if list.is_empty():
		_toast("Nenhuma unidade para selecionar", "warn")
		return
	select_entities(list)
	_play_select_sfx()


# ------------------------------------------------------------------------- ordens

## Clique direito no mundo (modo normal).
func order_at(pos: Vector2, shift: bool = false, ctrl: bool = false) -> void:
	_prune()
	if not can_order():
		return
	var ground := _ground_at(pos)
	var units := get_own_selected_units()
	if not units.is_empty():
		var ent := pick_entity(pos)
		if ent != null and not ctrl:
			if ent is CapturePoint:
				Commands.capture(game, units, ent)
				return
			if ent.owner_id >= 0 and ent.targetable and game.are_enemies(_pid(), ent.owner_id):
				Commands.attack(game, units, ent, shift)
				return
		if ground == Vector3.INF:
			return
		Commands.move(game, units, ground, ctrl, shift)
		return
	var st := get_selected_structure()
	if st != null and _is_own(st) and ground != Vector3.INF:
		_set_rally(st, ground)


func _rally_hub(st: Entity) -> BaseHub:
	if st is BaseHub:
		return st
	if st is Building:
		var b: Building = st
		if str(b.def.get("role", "")) == "production" and b.hub != null and is_instance_valid(b.hub):
			return b.hub
	return null


func _set_rally(st: Entity, ground: Vector3) -> void:
	var hub := _rally_hub(st)
	if hub == null:
		return
	Commands.set_rally(game, _pid(), hub, ground)
	if game.effects != null:
		game.effects.order_marker(ground, false)
	Sfx.play_ui("move_ack")
	_toast("Ponto de reunião definido")


func order_stop() -> void:
	if not can_order():
		return
	var units := get_own_selected_units()
	if units.is_empty():
		return
	Commands.stop(game, units)
	Sfx.play_ui("move_ack")


func order_hold() -> void:
	if not can_order():
		return
	var units := get_own_selected_units()
	if units.is_empty():
		return
	Commands.hold(game, units)
	Sfx.play_ui("move_ack")


# ------------------------------------------------------------------- modos de mira

## Chamado pelo HUD ao clicar num botão de poder (alvo "point"). Poderes "none" o HUD usa direto via Commands.
func begin_power_targeting(power_id: String) -> void:
	if game == null or game.powers == null or player == null:
		return
	if not can_order():
		return
	var st: Dictionary = game.powers.get_power_state(_pid(), power_id)
	if not st.is_empty():
		if not bool(st.get("unlocked", true)):
			_try_unlock(power_id)
			return
		if not bool(st.get("can_use", true)):
			_toast(str(st.get("use_reason", "Poder indisponível")), "warn")
			Sfx.play_ui("ui_error")
			return
		if str(st.get("target", "point")) == "none":
			_use_power_now(power_id)
			return
	cancel_targeting()
	mode = Mode.POWER_TARGET
	pending_power = power_id
	Sfx.play_ui("ui_click")


func begin_ability_targeting() -> void:
	if not can_order():
		return
	var units: Array[Unit] = []
	for u in get_active_units():
		if u.has_ability():
			units.append(u)
	if units.is_empty():
		_toast("Nenhuma unidade selecionada com habilidade", "warn")
		return
	var ready_units: Array[Unit] = []
	for u in units:
		if u.can_use_ability():
			ready_units.append(u)
	if ready_units.is_empty():
		_toast("Habilidade em recarga", "warn")
		Sfx.play_ui("ui_error")
		return
	var ttype: String = ready_units[0].ability_target_type()
	if ttype == "self":
		var r: Dictionary = Commands.ability(game, ready_units, Vector3.INF)
		if not bool(r.get("ok", false)):
			_toast(str(r.get("reason", "Não foi possível usar a habilidade")), "warn")
		return
	cancel_targeting()
	_ability_units = ready_units
	mode = Mode.ABILITY_TARGET
	Sfx.play_ui("ui_click")


func begin_attack_move() -> void:
	if not can_order():
		return
	if get_own_selected_units().is_empty():
		return
	cancel_targeting()
	mode = Mode.ATTACK_MOVE


## Modo de definir ponto de reunião com o clique esquerdo (base/prédio de produção selecionado).
func begin_rally() -> void:
	if not can_order():
		return
	var st := get_selected_structure()
	if st == null or _rally_hub(st) == null:
		return
	cancel_targeting()
	mode = Mode.RALLY


func cancel_targeting() -> void:
	mode = Mode.NORMAL
	pending_power = ""
	_ability_units.clear()


func _confirm_target(pos: Vector2, shift: bool) -> void:
	if not can_order():
		cancel_targeting()
		return
	var ground := _ground_at(pos)
	match mode:
		Mode.ATTACK_MOVE:
			var units := get_own_selected_units()
			if units.is_empty():
				cancel_targeting()
				return
			if ground == Vector3.INF:
				return
			Commands.move(game, units, ground, true, shift)
			if not shift:
				cancel_targeting()
		Mode.RALLY:
			var st := get_selected_structure()
			if st == null or ground == Vector3.INF:
				cancel_targeting()
				return
			_set_rally(st, ground)
			cancel_targeting()
		Mode.ABILITY_TARGET:
			_confirm_ability(pos, ground, shift)
		Mode.POWER_TARGET:
			if ground == Vector3.INF:
				return
			var id := pending_power
			cancel_targeting()
			var res: Dictionary = Commands.use_power(game, _pid(), id, ground, _power_context())
			if not bool(res.get("ok", false)):
				_toast(str(res.get("reason", "Não foi possível usar o poder")), "warn")
				Sfx.play_ui("ui_error")


func _confirm_ability(pos: Vector2, ground: Vector3, shift: bool) -> void:
	var units: Array[Unit] = []
	for u in _ability_units:
		if is_instance_valid(u) and u.alive:
			units.append(u)
	if units.is_empty():
		cancel_targeting()
		return
	var target_ent: Entity = null
	if units[0].ability_target_type() == "enemy":
		var e := pick_entity(pos)
		if e != null and e.owner_id >= 0 and e.targetable and game.are_enemies(_pid(), e.owner_id):
			target_ent = e
	if ground == Vector3.INF and target_ent == null:
		return
	var res: Dictionary = Commands.ability(game, units, ground, target_ent)
	if bool(res.get("ok", false)):
		if shift:
			# mantém a mira para múltiplas conjurações; só unidades ainda prontas
			var still: Array[Unit] = []
			for u in units:
				if u.can_use_ability():
					still.append(u)
			_ability_units = still
			if still.is_empty():
				cancel_targeting()
		else:
			cancel_targeting()
	else:
		_toast(str(res.get("reason", "Não foi possível usar a habilidade")), "warn")
		Sfx.play_ui("ui_error")
		cancel_targeting()


func _power_context() -> Dictionary:
	var dir := Vector3(0, 0, -1)
	var r := _rig()
	if r != null:
		dir = r.get_forward_flat()
	var us: Array = []
	for u in get_own_selected_units():
		us.append(u)
	return {"units": us, "dir": dir}


func _use_power_now(power_id: String) -> void:
	var gp := get_mouse_world_pos()
	if gp == Vector3.INF:
		gp = Vector3.ZERO
	var res: Dictionary = Commands.use_power(game, _pid(), power_id, gp, _power_context())
	if not bool(res.get("ok", false)):
		_toast(str(res.get("reason", "Não foi possível usar o poder")), "warn")
		Sfx.play_ui("ui_error")


func _try_unlock(power_id: String) -> void:
	var res: Dictionary = Commands.unlock_power(game, _pid(), power_id)
	if bool(res.get("ok", false)):
		var st: Dictionary = game.powers.get_power_state(_pid(), power_id)
		var d: Dictionary = st.get("def", {})
		_toast("Poder desbloqueado: %s" % str(d.get("name", power_id)), "good")
	else:
		_toast(str(res.get("reason", "Não foi possível desbloquear")), "warn")
		Sfx.play_ui("ui_error")


## Tecla de poder (índice 0..3 → F1..F4).
func press_power_key(idx: int) -> void:
	if game == null or game.powers == null or player == null or not can_order():
		return
	var ids: Array[String] = game.powers.get_player_powers(_pid())
	if idx < 0 or idx >= ids.size():
		return
	var pid_str: String = ids[idx]
	if mode == Mode.POWER_TARGET and pending_power == pid_str:
		cancel_targeting()
		return
	var st: Dictionary = game.powers.get_power_state(_pid(), pid_str)
	if st.is_empty():
		return
	if not bool(st.get("unlocked", false)):
		_try_unlock(pid_str)
		return
	if str(st.get("target", "point")) == "none":
		if not bool(st.get("can_use", true)):
			_toast(str(st.get("use_reason", "Poder indisponível")), "warn")
			Sfx.play_ui("ui_error")
			return
		_use_power_now(pid_str)
		return
	begin_power_targeting(pid_str)


# ------------------------------------------------------------------ pré-visualização

func _power_color(effect: Dictionary) -> Color:
	match str(effect.get("type", "")):
		"strike", "beam", "dot_zone":
			return Color(1.0, 0.45, 0.15)
		"heal_zone":
			return Color(0.3, 1.0, 0.45)
		"buff_zone", "spawn", "teleport":
			return Color(0.25, 0.9, 1.0)
		"stun_zone":
			return Color(0.72, 0.4, 1.0)
		"reveal":
			return Color(0.6, 0.85, 1.0)
	return Color(1, 1, 1)


func _ability_color(ab: Dictionary) -> Color:
	match str(ab.get("type", "")):
		"aoe_damage", "single_shot", "dot_cone", "salvo", "beam_channel":
			return Color(1.0, 0.45, 0.15)
		"heal_pulse":
			return Color(0.3, 1.0, 0.45)
		"self_buff", "aura_buff", "spawn_drones", "deploy_mode":
			return Color(0.25, 0.9, 1.0)
		"emp_pulse":
			return Color(0.72, 0.4, 1.0)
	return Color(0.6, 0.85, 1.0)


## Prévia de mira para o WorldOverlay: {"active": bool, "pos": Vector3, "radius": float, "color": Color,
##  "line_from": Vector3 e "line_to": Vector3 (poderes em linha; a linha passa por "pos"), "label": String,
##  "range_from": Vector3 e "range_radius": float (anel de alcance das unidades, habilidades)}.
func get_targeting_preview() -> Dictionary:
	if mode == Mode.NORMAL:
		return {"active": false}
	var gp := get_mouse_world_pos()
	if gp == Vector3.INF:
		return {"active": false}
	var out := {"active": true, "pos": gp, "radius": 1.5, "color": Color(1, 1, 1), "label": ""}
	match mode:
		Mode.POWER_TARGET:
			if game == null or game.powers == null:
				return {"active": false}
			var st: Dictionary = game.powers.get_power_state(_pid(), pending_power)
			var d: Dictionary = st.get("def", {})
			var eff: Dictionary = d.get("effect", {})
			var rad: float = float(d.get("radius", eff.get("radius", 8.0)))
			out["radius"] = maxf(rad, 1.0)
			out["color"] = _power_color(eff)
			out["label"] = str(d.get("name", pending_power))
			if str(eff.get("type", "")) == "strike" and str(eff.get("pattern", "")) == "line":
				var dir := Vector3(0, 0, -1)
				var r := _rig()
				if r != null:
					dir = r.get_forward_flat()
				var half: float = float(eff.get("length", 40.0)) * 0.5
				out["line_from"] = gp - dir * half
				out["line_to"] = gp + dir * half
		Mode.ABILITY_TARGET:
			var ab: Dictionary = {}
			var center := Vector3.ZERO
			var n := 0
			for u in _ability_units:
				if is_instance_valid(u) and u.alive:
					if ab.is_empty():
						ab = u.ability
					center += u.global_position
					n += 1
			if n == 0:
				return {"active": false}
			center /= float(n)
			var arad: float = float(ab.get("radius", 0.0))
			out["radius"] = arad if arad > 0.0 else 1.6
			out["color"] = _ability_color(ab)
			out["label"] = str(ab.get("name", "Habilidade"))
			var rng: float = float(ab.get("range", 0.0))
			if rng > 0.0:
				out["range_from"] = C.flat(center)
				out["range_radius"] = rng
		Mode.ATTACK_MOVE:
			out["color"] = Color(1.0, 0.3, 0.25)
			out["label"] = "Ataque em marcha"
		Mode.RALLY:
			out["color"] = Color(0.4, 1.0, 0.6)
			out["label"] = "Ponto de reunião"
	return out


## Texto de dica do modo atual ("Clique para lançar Bombardeio de Satélite", "") — HUD exibe.
func get_mode_hint() -> String:
	match mode:
		Mode.POWER_TARGET:
			var nm := pending_power
			if game != null and game.powers != null:
				var st: Dictionary = game.powers.get_power_state(_pid(), pending_power)
				var d: Dictionary = st.get("def", {})
				nm = str(d.get("name", pending_power))
			return "Clique esquerdo para lançar %s · Botão direito cancela" % nm
		Mode.ABILITY_TARGET:
			var an := "habilidade"
			for u in _ability_units:
				if is_instance_valid(u):
					an = str(u.ability.get("name", an))
					break
			return "Clique esquerdo para usar %s · Botão direito cancela" % an
		Mode.ATTACK_MOVE:
			return "Clique esquerdo para atacar em marcha · Botão direito cancela"
		Mode.RALLY:
			return "Clique esquerdo para definir o ponto de reunião · Botão direito cancela"
	return ""


# -------------------------------------------------------------------------- teclado

func _on_key(k: InputEventKey) -> void:
	var kc: int = k.keycode
	var ctrl := k.ctrl_pressed
	# pausa/menu sempre disponíveis
	if kc == KEY_ESCAPE:
		_on_escape()
		_consume()
		return
	if kc == KEY_P or kc == KEY_PAUSE:
		if not ctrl:
			_toggle_pause()
			_consume()
		return
	if _paused():
		return
	if kc >= KEY_1 and kc <= KEY_9:
		_group_key(kc - KEY_0, ctrl, k.shift_pressed)
		_consume()
		return
	if kc >= KEY_F1 and kc <= KEY_F4:
		press_power_key(kc - KEY_F1)
		_consume()
		return
	if ctrl:
		if kc == KEY_A:
			select_all_army()
			_consume()
		return
	if k.alt_pressed:
		return
	match kc:
		KEY_X:
			order_stop()
		KEY_H:
			order_hold()
		KEY_F:
			begin_attack_move()
		KEY_R:
			begin_ability_targeting()
		KEY_TAB:
			cycle_subgroup()
			_consume()
		KEY_SPACE:
			go_to_last_alert()
			_consume()
		KEY_HOME, KEY_BACKSPACE:
			go_to_main_base()
			_consume()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			change_speed(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			change_speed(-1)
		_:
			if k.unicode == 43:
				change_speed(1)
			elif k.unicode == 45:
				change_speed(-1)


func _on_escape() -> void:
	if mode != Mode.NORMAL:
		cancel_targeting()
		return
	if _menu_open():
		var h := _hud()
		if h != null:
			h.close_context_menu()
		return
	_toggle_pause()


func _toggle_pause() -> void:
	var h := _hud()
	if h != null:
		h.toggle_pause_menu()


func _group_key(n: int, ctrl: bool, shift: bool) -> void:
	if ctrl:
		assign_group(n)
	else:
		select_group(n, shift)


func assign_group(n: int) -> void:
	_prune()
	if selected.is_empty():
		control_groups.erase(n)
		return
	var arr: Array = []
	for e in selected:
		if _is_own(e):
			arr.append(e)
	if arr.is_empty():
		return
	control_groups[n] = arr
	_toast("Grupo %d definido (%d)" % [n, arr.size()])


func select_group(n: int, additive: bool = false) -> void:
	_prune()
	var arr: Array = control_groups.get(n, [])
	if arr.is_empty():
		return
	var t := _now()
	var tap2 := (_last_group_key == n and t - _last_group_t <= DOUBLE_TAP_S)
	_last_group_key = n
	_last_group_t = t
	if mode != Mode.NORMAL:
		cancel_targeting()
	select_entities(arr, additive)
	_play_select_sfx()
	if tap2:
		var c := Vector3.ZERO
		var cnt := 0
		for e in arr:
			if is_instance_valid(e):
				c += (e as Entity).global_position
				cnt += 1
		var r := _rig()
		if r != null and cnt > 0:
			r.focus_on(c / float(cnt))


func go_to_last_alert() -> void:
	var r := _rig()
	if r == null:
		return
	if last_alert_pos == Vector3.INF:
		_toast("Nenhum alerta recente")
		return
	r.focus_on(last_alert_pos)


func go_to_main_base() -> void:
	var r := _rig()
	if r == null or game == null or player == null:
		return
	var hub := game.get_main_hub(_pid())
	if hub == null or not is_instance_valid(hub):
		var hubs := game.get_hubs(_pid())
		if not hubs.is_empty():
			hub = hubs[0]
	if hub != null and is_instance_valid(hub):
		r.focus_on(hub.global_position)
	else:
		r.focus_on(player.start_pos)


func _human_count() -> int:
	var n := 0
	for p in MatchConfig.players:
		if not bool(p.get("is_ai", true)):
			n += 1
	return n


## Muda a velocidade do jogo (passos 0.5, 1, 1.5, 2) — só com no máximo um humano.
func change_speed(dir: int) -> void:
	if game == null:
		return
	if _human_count() > 1:
		_toast("Velocidade só pode mudar com um jogador humano", "warn")
		return
	var cur: float = Engine.time_scale
	var idx := 1
	var best: float = INF
	for i in SPEED_STEPS.size():
		var d: float = absf(SPEED_STEPS[i] - cur)
		if d < best:
			best = d
			idx = i
	idx = clampi(idx + dir, 0, SPEED_STEPS.size() - 1)
	game.set_game_speed(SPEED_STEPS[idx])
	_toast("Velocidade: %sx" % str(SPEED_STEPS[idx]))


# ----------------------------------------------------------------------- por frame

func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game) or player == null:
		return
	_prune_t -= delta
	if _prune_t <= 0.0:
		_prune_t = 0.2
		_prune()
	if mode != Mode.NORMAL and (not can_order() or game.is_over):
		cancel_targeting()
	if mode == Mode.ABILITY_TARGET:
		var any := false
		for u in _ability_units:
			if is_instance_valid(u) and u.alive:
				any = true
				break
		if not any:
			cancel_targeting()
	# feixe controlável acompanha o mouse
	if game.powers != null and can_order() and game.powers.is_beam_active(_pid()):
		var gp := get_mouse_world_pos()
		if gp != Vector3.INF:
			game.powers.set_beam_target(_pid(), gp)
	if not _headless:
		_update_cursor(delta)


func _update_cursor(delta: float) -> void:
	_hover_t -= delta
	var shape: int = Input.CURSOR_ARROW
	if _paused() or _mouse_over_ui():
		_set_cursor(shape)
		return
	if mode != Mode.NORMAL:
		_set_cursor(Input.CURSOR_CROSS)
		return
	if drag_active:
		_set_cursor(Input.CURSOR_ARROW)
		return
	if _hover_t <= 0.0:
		_hover_t = 0.06
		_hover_ent = pick_entity(get_mouse_screen_pos())
	var e := _hover_ent
	if e != null and is_instance_valid(e) and e.alive:
		var has_units := not get_own_selected_units().is_empty()
		if e is CapturePoint:
			shape = Input.CURSOR_CAN_DROP if has_units else Input.CURSOR_ARROW
		elif e.owner_id >= 0 and game.are_enemies(_pid(), e.owner_id):
			shape = Input.CURSOR_CROSS if has_units else Input.CURSOR_POINTING_HAND
		elif _is_own(e):
			shape = Input.CURSOR_POINTING_HAND
	_set_cursor(shape)


func _set_cursor(shape: int) -> void:
	if shape == _cursor_shape:
		return
	_cursor_shape = shape
	Input.set_default_cursor_shape(shape as Input.CursorShape)
