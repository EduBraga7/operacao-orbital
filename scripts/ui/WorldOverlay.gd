class_name WorldOverlay
extends Control
## Camada 2D desenhada sobre o mundo 3D (dentro do HUD, atrás dos painéis). OWNER: agente ui-world.
## O HUD cria: var o := WorldOverlay.new(); add_child(o) (primeiro filho); o.setup(game).
## Full rect, mouse_filter = IGNORE, process_mode ALWAYS. Redesenha todo frame (_process -> queue_redraw) e desenha
## projetando posições 3D com game.camera_rig.camera (unproject_position; ignorar pontos atrás da câmera):
##  - barras de vida/escudo sobre entidades visíveis ao jogador local (e.visible_to_local): danificadas, selecionadas
##    ou sob o mouse; todas se Settings.always_show_healthbars. Cor pela relação (próprio/aliado/inimigo).
##    Divisas de veterania (Unit.veterancy), ícone de atordoado (e.is_stunned()).
##  - progresso de construção / upgrade / produção sobre estruturas próprias (get_progress / get_queue_progress).
##  - caixa de seleção (game.controller.drag_active / drag_rect).
##  - linha do ponto de reunião da base/prédio selecionado; linhas das ordens enfileiradas das unidades
##    selecionadas enquanto Shift estiver pressionado.
##  - prévia de mira (game.controller.get_targeting_preview()): círculo no chão (polilinha 3D projetada), linha
##    opcional (line_from), rótulo.
##  - pontos de captura: arco de progresso + nome; locais de expansão livres: marcador discreto.
##
## Notas: sem alocações por frame nos laços quentes (arrays de polilinha reaproveitados); itens fora da tela,
## mortos, ocultos pela névoa ou muito distantes são ignorados.

const COL_OWN := Color(0.35, 1.0, 0.55)
const COL_ALLY := Color(0.35, 0.8, 1.0)
const COL_ENEMY := Color(1.0, 0.3, 0.25)
const COL_SHIELD := Color(0.62, 0.88, 1.0)
const COL_RESEARCH := Color(0.8, 0.55, 1.0)
const COL_VET := Color(1.0, 0.85, 0.3)
const CIRCLE_N := 48
const FAR_CULL := 420.0
const MAX_ORDER_UNITS := 60

var game: Game = null

var _cam: Camera3D = null
var _vp: Vector2 = Vector2(1280, 720)
var _t: float = 0.0
var _font: Font = null
var _tag_font: FontVariation = null
var _lid: int = -1
var _lteam: int = -1
var _cam_pos: Vector3 = Vector3.ZERO
var _fwd: Vector3 = Vector3.FORWARD
var _k_persp: float = 600.0
var _ortho: bool = false
var _mouse: Vector2 = Vector2(-1, -1)
var _always: bool = false
var _circle: PackedVector2Array = PackedVector2Array()
var _circle_fill: PackedVector2Array = PackedVector2Array()
var _circle_in: PackedVector2Array = PackedVector2Array()
## Quantos desenhos completos já ocorreram (diagnóstico/testes).
var draw_count: int = 0


func setup(p_game: Game) -> void:
	game = p_game
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_circle.resize(CIRCLE_N + 1)
	_circle_fill.resize(CIRCLE_N)
	_circle_in.resize(CIRCLE_N)
	set_process(true)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _circle.is_empty():
		_circle.resize(CIRCLE_N + 1)
		_circle_fill.resize(CIRCLE_N)
		_circle_in.resize(CIRCLE_N)


func _process(_delta: float) -> void:
	if game == null:
		return
	queue_redraw()


# ------------------------------------------------------------------ desenho principal

func _draw() -> void:
	if game == null or not is_instance_valid(game):
		return
	var rig: RTSCamera = game.camera_rig
	if rig == null or not is_instance_valid(rig) or rig.camera == null or not is_instance_valid(rig.camera):
		return
	_cam = rig.camera
	if not _cam.is_inside_tree():
		return
	_vp = get_viewport_rect().size
	if size.x < 8.0 or size.y < 8.0:
		size = _vp
	_t = float(Time.get_ticks_msec()) * 0.001
	_font = MenuStyle.body(500)
	if _font == null:
		_font = ThemeDB.fallback_font
	var lp: PlayerState = game.get_local_player()
	_lid = lp.id if lp != null else -1
	_lteam = lp.team if lp != null else -1
	_cam_pos = _cam.global_position
	_fwd = -_cam.global_transform.basis.z
	_ortho = _cam.projection == Camera3D.PROJECTION_ORTHOGONAL
	_k_persp = _vp.y * 0.5 / maxf(0.05, tan(deg_to_rad(_cam.fov) * 0.5))
	_mouse = get_local_mouse_position()
	_always = Settings.always_show_healthbars
	var ctrl: PlayerController = game.controller
	draw_count += 1

	if ctrl != null and is_instance_valid(ctrl):
		_draw_rally_lines(ctrl)
		if Input.is_key_pressed(KEY_SHIFT):
			_draw_order_lines(ctrl)

	var ents: Array[Entity] = game.entities
	var n := ents.size()
	for i in range(n):
		var raw: Variant = ents[i]
		if not is_instance_valid(raw):
			continue
		var e: Entity = raw
		if not e.alive:
			continue
		if e.kind == C.Kind.NEUTRAL:
			if e is CapturePoint:
				_draw_capture(e as CapturePoint)
			elif e is ExpansionSite:
				_draw_site(e as ExpansionSite)
			continue
		if not e.visible_to_local or not e.visible:
			continue
		_draw_entity(e)

	if ctrl != null and is_instance_valid(ctrl):
		_draw_targeting(ctrl)
		if ctrl.drag_active:
			_draw_drag_box(ctrl.drag_rect)


# ------------------------------------------------------------------ utilitários

## Pixels por metro na profundidade `depth` (0 se atrás da câmera).
func _px_per_m(depth: float) -> float:
	if _ortho:
		return _vp.y / maxf(0.1, _cam.size)
	return _k_persp / maxf(depth, 0.1)


func _relation_color(e: Entity) -> Color:
	if e.owner_id == _lid and _lid >= 0:
		return COL_OWN
	if e.owner_id >= 0 and e.team == _lteam:
		return COL_ALLY
	if e.owner_id < 0:
		return Color(1.0, 0.9, 0.3)
	return COL_ENEMY


func _on_screen(p: Vector2, margin: float) -> bool:
	return p.x > -margin and p.y > -margin and p.x < _vp.x + margin and p.y < _vp.y + margin


func _text_c(p: Vector2, text: String, fsize: int, col: Color) -> void:
	var w := 240.0
	var pos := Vector2(p.x - w * 0.5, p.y)
	draw_string_outline(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, 4, Color(0, 0.01, 0.025, 0.55 * col.a))
	draw_string(_font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, w, fsize, col)


## Etiqueta discreta no mundo: caixa-alta espaçada sobre pílula de vidro escuro, com fio colorido à esquerda.
## p = centro da linha de base do texto.
func _tag(p: Vector2, text: String, col: Color) -> void:
	if _tag_font == null:
		_tag_font = FontVariation.new()
		_tag_font.base_font = MenuStyle.display(600, 106)
		_tag_font.spacing_glyph = 2
	var t := text.to_upper()
	var fs := 10
	var tw := _tag_font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var rect := Rect2(p.x - tw * 0.5 - 9.0, p.y - 12.0, tw + 16.0, 17.0)
	draw_rect(rect, Color(0.0, 0.01, 0.025, 0.72))
	draw_rect(Rect2(rect.position, Vector2(2.0, rect.size.y)), Color(col, 0.95))
	draw_string(_tag_font, Vector2(rect.position.x + 9.0, p.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.94, 0.96, 0.985, 0.95))


## Segmento 3D projetado (ignora se algum extremo está atrás da câmera).
func _seg3(a: Vector3, b: Vector3, col: Color, width: float, dashed: bool) -> void:
	if _cam.is_position_behind(a) or _cam.is_position_behind(b):
		return
	var pa := _cam.unproject_position(a)
	var pb := _cam.unproject_position(b)
	if not _on_screen(pa, 2000.0) and not _on_screen(pb, 2000.0):
		return
	if dashed:
		draw_dashed_line(pa, pb, col, width, 6.0, true, true)
	else:
		draw_line(pa, pb, col, width, true)


# ------------------------------------------------------------------ barras e progresso

func _draw_entity(e: Entity) -> void:
	var gp := e.global_position
	var depth := (gp - _cam_pos).dot(_fwd)
	if depth <= 0.5:
		return
	if depth > FAR_CULL and not e.selected:
		return
	var sp := _cam.unproject_position(gp + Vector3(0.0, e.height + 0.4, 0.0))
	if not _on_screen(sp, 120.0):
		return
	var pxm := _px_per_m(depth)
	var own: bool = e.owner_id == _lid and _lid >= 0
	var is_struct: bool = e.kind != C.Kind.UNIT

	# progresso (construção/melhoria/produção/pesquisa)
	var prog := -1.0
	var pcol := UITheme.WARN
	var qn := 0
	if e is Building:
		var b := e as Building
		if b.state == Building.State.CONSTRUCTING:
			prog = b.build_progress
		elif b.upgrading:
			prog = b.upgrade_progress
			pcol = UITheme.ACCENT
		elif own and not b.queue.is_empty():
			prog = b.get_queue_progress()
			pcol = UITheme.GOOD
			qn = b.queue.size()
		elif own and not b.research_queue.is_empty():
			prog = b.get_research_progress()
			pcol = COL_RESEARCH
			qn = b.research_queue.size()
	elif e is BaseHub:
		var h := e as BaseHub
		if h.constructing:
			prog = h.build_progress
		elif h.upgrading:
			prog = h.upgrade_progress
			pcol = UITheme.ACCENT
	elif e is Turret:
		var tu := e as Turret
		if tu.constructing:
			prog = tu.build_progress
		elif tu.upgrading:
			prog = tu.upgrade_progress
			pcol = UITheme.ACCENT
	var show_prog := prog >= 0.0 and prog < 0.999

	var show_hp := _always or e.selected or e.is_damaged()
	if not show_hp and not show_prog:
		var hw := maxf(e.radius * pxm, 12.0)
		if absf(_mouse.x - sp.x) <= hw and _mouse.y >= sp.y - 8.0 and _mouse.y <= sp.y + e.height * pxm + 6.0:
			show_hp = true
	var vet := 0
	if e is Unit:
		vet = (e as Unit).veterancy
	var stunned := e.is_stunned() if not e.statuses.is_empty() else false
	if not show_hp and not show_prog and not stunned:
		return

	var bw: float
	if is_struct:
		bw = clampf(e.radius * 2.0 * pxm * 0.9, 40.0, 150.0)
	else:
		bw = clampf(e.radius * 2.0 * pxm * 1.25, 24.0, 96.0)
	var bh := clampf(pxm * 0.32, 3.0, 6.0)
	var x0 := roundf(sp.x - bw * 0.5)
	var y_bottom := roundf(sp.y - 3.0)
	var pg := 3.0

	var y := y_bottom
	if show_prog:
		y -= pg
		_bar_rect(x0, y, bw, pg, prog, pcol, Color(0.05, 0.06, 0.08, 0.85))
		for q in range(mini(qn, 6)):
			draw_rect(Rect2(x0 + float(q) * 5.0, y + pg + 1.0, 3.0, 2.0), Color(pcol, 0.9))
		y -= 1.0
	if show_hp:
		y -= bh
		var rc := _relation_color(e)
		var ratio := e.get_hp_ratio()
		var fill := rc
		if ratio < 0.25 and own:
			fill = rc.lerp(UITheme.DANGER, 0.5 + 0.5 * sin(_t * 8.0))
		# moldura sutil
		draw_rect(Rect2(x0 - 1.0, y - 1.0, bw + 2.0, bh + 2.0), Color(0.0, 0.0, 0.0, 0.75))
		draw_rect(Rect2(x0 - 1.5, y - 1.5, bw + 3.0, bh + 3.0), Color(rc, 0.35), false, 1.0)
		draw_rect(Rect2(x0, y, bw, bh), Color(0.09, 0.1, 0.12, 0.9))
		draw_rect(Rect2(x0, y, bw * ratio, bh), fill)
		draw_rect(Rect2(x0, y, bw * ratio, 1.0), Color(1, 1, 1, 0.28))
		if e.max_shield > 0.0:
			var sh := maxf(2.0, bh * 0.55)
			y -= sh + 1.0
			draw_rect(Rect2(x0 - 1.0, y - 1.0, bw + 2.0, sh + 2.0), Color(0.0, 0.0, 0.0, 0.7))
			draw_rect(Rect2(x0, y, bw, sh), Color(0.08, 0.1, 0.14, 0.9))
			draw_rect(Rect2(x0, y, bw * e.get_shield_ratio(), sh), COL_SHIELD)
		if vet > 0:
			_draw_vet(Vector2(x0 + bw * 0.5, y_bottom + 4.0 if not show_prog else y_bottom + 7.0), vet)
	if stunned:
		_draw_stun(Vector2(sp.x, y - 9.0))


func _bar_rect(x: float, y: float, w: float, h: float, ratio: float, col: Color, bg: Color) -> void:
	draw_rect(Rect2(x - 1.0, y - 1.0, w + 2.0, h + 2.0), Color(0.0, 0.0, 0.0, 0.75))
	draw_rect(Rect2(x, y, w, h), bg)
	draw_rect(Rect2(x, y, w * clampf(ratio, 0.0, 1.0), h), col)


func _draw_vet(c: Vector2, level: int) -> void:
	var step := 6.0
	var x := c.x - (float(level) - 1.0) * step * 0.5
	for i in range(level):
		var cx := x + float(i) * step
		draw_polyline(PackedVector2Array([Vector2(cx - 2.5, c.y + 1.5), Vector2(cx, c.y - 1.5), Vector2(cx + 2.5, c.y + 1.5)]), Color(0, 0, 0, 0.8), 3.0)
		draw_polyline(PackedVector2Array([Vector2(cx - 2.5, c.y + 1.5), Vector2(cx, c.y - 1.5), Vector2(cx + 2.5, c.y + 1.5)]), COL_VET, 1.5)


func _draw_stun(c: Vector2) -> void:
	draw_circle(c, 6.0, Color(0.0, 0.0, 0.0, 0.55))
	for i in range(3):
		var a := _t * 5.0 + TAU * float(i) / 3.0
		draw_circle(c + Vector2(cos(a) * 4.5, sin(a) * 2.0 - 1.0), 1.6, UITheme.WARN)
	# raio
	draw_polyline(PackedVector2Array([Vector2(c.x + 1.0, c.y - 4.0), Vector2(c.x - 2.0, c.y + 0.5), Vector2(c.x + 1.0, c.y + 0.5), Vector2(c.x - 1.0, c.y + 4.5)]), UITheme.WARN, 1.3)


# ------------------------------------------------------------------ pontos de captura / expansões

func _draw_capture(cp: CapturePoint) -> void:
	if not (cp.visible_to_local or cp.seen_by_local):
		return
	var gp := cp.global_position
	var depth := (gp - _cam_pos).dot(_fwd)
	if depth <= 0.5 or depth > FAR_CULL * 1.5:
		return
	var sp := _cam.unproject_position(gp + Vector3(0.0, 0.5, 0.0))
	if not _on_screen(sp, 80.0):
		return
	var pxm := _px_per_m(depth)
	var r := clampf(1.7 * pxm, 11.0, 20.0)
	var base_col := Color(0.78, 0.8, 0.84)
	if cp.owner_id >= 0:
		var op: PlayerState = game.get_player(cp.owner_id)
		if op != null:
			base_col = op.color
	draw_circle(sp, r, Color(0.0, 0.01, 0.025, 0.55))
	draw_arc(sp, r, 0.0, TAU, 40, Color(base_col, 0.75), 1.5, true)
	var ic := Color(base_col.lightened(0.2), 0.95)
	var ikind := "energy" if cp.point_type == "energy" else ("rally" if cp.point_type == "control" else "supply")
	var itex := HudIconSet.get_tex(ikind)
	if itex != null:
		var isz := r * 1.15
		draw_texture_rect(itex, Rect2(sp - Vector2(isz, isz) * 0.5, Vector2(isz, isz)), false, ic)
	else:
		draw_rect(Rect2(sp.x - r * 0.3, sp.y - r * 0.3, r * 0.6, r * 0.6), ic)
	var prog := clampf(cp.capture_progress, 0.0, 1.0)
	if prog > 0.002 and cp.capturing_team >= 0:
		var tc := Color(1, 1, 1)
		for p in game.players:
			if p.team == cp.capturing_team:
				tc = p.color
				break
		draw_arc(sp, r + 4.0, 0.0, TAU, 40, Color(0, 0, 0, 0.35), 3.0, true)
		draw_arc(sp, r + 4.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 40, tc, 2.5, true)
	if cp.contested:
		var pl := 0.5 + 0.5 * sin(_t * 8.0)
		draw_arc(sp, r + 8.0, 0.0, TAU, 32, Color(UITheme.DANGER, 0.30 + 0.45 * pl), 1.5, true)
		_tag(sp + Vector2(0.0, r + 20.0), "Contestado", UITheme.DANGER)
	var near := sp.distance_squared_to(_mouse) < 3600.0
	if near or prog > 0.002:
		_tag(sp + Vector2(0.0, -r - 12.0), cp.point_name, base_col)


func _draw_site(s: ExpansionSite) -> void:
	if not s.is_free() or not (s.visible_to_local or s.seen_by_local):
		return
	var gp := s.global_position
	var depth := (gp - _cam_pos).dot(_fwd)
	if depth <= 0.5 or depth > FAR_CULL:
		return
	var sp := _cam.unproject_position(gp + Vector3(0.0, 0.3, 0.0))
	if not _on_screen(sp, 60.0):
		return
	var pxm := _px_per_m(depth)
	var r := clampf(1.3 * pxm, 8.0, 15.0)
	var a := 0.4 + 0.12 * sin(_t * 2.0)
	var col := Color(UITheme.ACCENT, a)
	draw_polyline(PackedVector2Array([Vector2(sp.x, sp.y - r), Vector2(sp.x + r, sp.y), Vector2(sp.x, sp.y + r), Vector2(sp.x - r, sp.y), Vector2(sp.x, sp.y - r)]), col, 1.5, true)
	draw_line(Vector2(sp.x - r * 0.4, sp.y), Vector2(sp.x + r * 0.4, sp.y), col, 1.5)
	draw_line(Vector2(sp.x, sp.y - r * 0.4), Vector2(sp.x, sp.y + r * 0.4), col, 1.5)
	if sp.distance_squared_to(_mouse) < 2500.0:
		_tag(sp + Vector2(0.0, -r - 12.0), "Local de expansão", UITheme.ACCENT)


# ------------------------------------------------------------------ ordens e pontos de reunião

func _draw_rally_lines(ctrl: PlayerController) -> void:
	var sel: Array[Entity] = ctrl.selected
	for i in range(mini(sel.size(), 24)):
		var raw: Variant = sel[i]
		if not is_instance_valid(raw):
			continue
		var e: Entity = raw
		if not e.alive or e.owner_id != _lid:
			continue
		var hub: BaseHub = null
		if e is BaseHub:
			hub = e as BaseHub
		elif e is Building:
			hub = (e as Building).hub
		if hub == null or not is_instance_valid(hub):
			continue
		var rp := hub.rally_point
		if rp.length_squared() < 0.01 or not rp.is_finite():
			continue
		var a := Vector3(e.global_position.x, 0.4, e.global_position.z)
		var b := Vector3(rp.x, 0.4, rp.z)
		_seg3(a, b, Color(UITheme.GOOD, 0.7), 1.6, true)
		if _cam.is_position_behind(b):
			continue
		var pb := _cam.unproject_position(b)
		var depth := (b - _cam_pos).dot(_fwd)
		var f := clampf(_px_per_m(depth) * 0.9, 9.0, 18.0)
		draw_line(pb, pb + Vector2(0.0, -f), Color(0, 0, 0, 0.7), 3.0)
		draw_line(pb, pb + Vector2(0.0, -f), UITheme.GOOD, 1.6)
		draw_colored_polygon(PackedVector2Array([pb + Vector2(0.0, -f), pb + Vector2(f * 0.7, -f * 0.72), pb + Vector2(0.0, -f * 0.45)]), UITheme.GOOD)
		draw_circle(pb, 2.5, UITheme.GOOD)


func _order_color(t: int) -> Color:
	match t:
		Unit.Order.ATTACK:
			return Color(1.0, 0.35, 0.3, 0.8)
		Unit.Order.ATTACK_MOVE:
			return Color(1.0, 0.65, 0.25, 0.8)
		Unit.Order.CAPTURE:
			return Color(1.0, 0.9, 0.35, 0.8)
		Unit.Order.ABILITY:
			return Color(0.8, 0.5, 1.0, 0.8)
	return Color(0.5, 0.95, 1.0, 0.75)


func _waypoint(p: Vector3, col: Color) -> void:
	if _cam.is_position_behind(p):
		return
	var sp := _cam.unproject_position(p)
	draw_circle(sp, 3.5, Color(0, 0, 0, 0.6))
	draw_circle(sp, 2.5, col)


func _draw_order_lines(ctrl: PlayerController) -> void:
	var sel: Array[Entity] = ctrl.selected
	for i in range(mini(sel.size(), MAX_ORDER_UNITS)):
		var raw: Variant = sel[i]
		if not is_instance_valid(raw):
			continue
		if not (raw is Unit):
			continue
		var u: Unit = raw
		if not u.alive or u.owner_id != _lid:
			continue
		var cur := Vector3(u.global_position.x, 0.4, u.global_position.z)
		if u.order != Unit.Order.IDLE:
			var dest := Vector3.INF
			if u.target != null and is_instance_valid(u.target) and u.target.alive and u.order == Unit.Order.ATTACK:
				dest = u.target.global_position
			elif u.capture_target != null and is_instance_valid(u.capture_target) and u.order == Unit.Order.CAPTURE:
				dest = u.capture_target.global_position
			else:
				dest = u._goal
			if dest.is_finite():
				dest = Vector3(dest.x, 0.4, dest.z)
				var col := _order_color(u.order)
				_seg3(cur, dest, col, 1.4, false)
				_waypoint(dest, col)
				cur = dest
		for q in range(u.order_queue.size()):
			var d: Dictionary = u.order_queue[q]
			var t: int = d.get("type", Unit.Order.MOVE)
			var p: Vector3 = d.get("pos", Vector3.INF)
			var tg: Variant = d.get("target", null)
			if tg != null and is_instance_valid(tg):
				p = (tg as Entity).global_position
			if not p.is_finite():
				continue
			p = Vector3(p.x, 0.4, p.z)
			var c2 := _order_color(t)
			_seg3(cur, p, c2, 1.4, false)
			_waypoint(p, c2)
			cur = p


# ------------------------------------------------------------------ mira e caixa de seleção

func _draw_targeting(ctrl: PlayerController) -> void:
	var pv: Dictionary = ctrl.get_targeting_preview()
	if not bool(pv.get("active", false)):
		return
	var pos: Vector3 = pv.get("pos", Vector3.INF)
	if not pos.is_finite():
		return
	var r: float = maxf(0.5, float(pv.get("radius", 3.0)))
	var col: Color = pv.get("color", UITheme.WARN)
	var pul := 0.5 + 0.5 * sin(_t * 5.0)
	var center := Vector3(pos.x, 0.12, pos.z)
	if _cam.is_position_behind(center):
		return
	var sc := _cam.unproject_position(center)
	var miny := sc.y
	var ok := true
	for i in range(CIRCLE_N):
		var a := TAU * float(i) / float(CIRCLE_N)
		var w := center + Vector3(cos(a) * r, 0.0, sin(a) * r)
		if _cam.is_position_behind(w):
			ok = false
			break
		var p := _cam.unproject_position(w)
		_circle_fill[i] = p
		_circle[i] = p
		miny = minf(miny, p.y)
	if ok:
		_circle[CIRCLE_N] = _circle[0]
		draw_colored_polygon(_circle_fill, Color(col, 0.10 + 0.06 * pul))
		# ondulação convergindo ao centro
		var k := 1.0 - fposmod(_t * 0.9, 1.0)
		for i in range(CIRCLE_N):
			_circle_in[i] = sc + (_circle_fill[i] - sc) * k
		_circle_in.append(_circle_in[0])
		draw_polyline(_circle_in, Color(col, 0.45 * k), 1.5, true)
		_circle_in.resize(CIRCLE_N)
		draw_polyline(_circle, Color(0, 0, 0, 0.5), 4.5 + pul, true)
		draw_polyline(_circle, Color(col, 0.7 + 0.3 * pul), 2.5 + pul, true)
	# mira central
	var cs := 7.0 + 2.0 * pul
	draw_line(sc + Vector2(-cs, 0.0), sc + Vector2(-cs * 0.4, 0.0), col, 2.0)
	draw_line(sc + Vector2(cs, 0.0), sc + Vector2(cs * 0.4, 0.0), col, 2.0)
	draw_line(sc + Vector2(0.0, -cs), sc + Vector2(0.0, -cs * 0.4), col, 2.0)
	draw_line(sc + Vector2(0.0, cs), sc + Vector2(0.0, cs * 0.4), col, 2.0)
	var lf: Vector3 = pv.get("line_from", Vector3.INF)
	if lf.is_finite():
		_seg3(Vector3(lf.x, 0.12, lf.z), center, Color(col, 0.75), 2.0, true)
	var label: String = pv.get("label", "")
	if label != "":
		_text_c(Vector2(sc.x, miny - 10.0), label, 14, Color(col.lightened(0.3), 1.0))


func _draw_drag_box(r: Rect2) -> void:
	if r.size.x < 3.0 and r.size.y < 3.0:
		return
	var rr := r.abs()
	draw_rect(rr, Color(UITheme.ACCENT, 0.12))
	draw_rect(rr, Color(UITheme.ACCENT, 0.9), false, 1.5)
	var L := minf(10.0, minf(rr.size.x, rr.size.y) * 0.5)
	var c := Color(1, 1, 1, 0.9)
	var p0 := rr.position
	var p1 := rr.end
	draw_line(p0, p0 + Vector2(L, 0), c, 2.0)
	draw_line(p0, p0 + Vector2(0, L), c, 2.0)
	draw_line(Vector2(p1.x, p0.y), Vector2(p1.x - L, p0.y), c, 2.0)
	draw_line(Vector2(p1.x, p0.y), Vector2(p1.x, p0.y + L), c, 2.0)
	draw_line(Vector2(p0.x, p1.y), Vector2(p0.x + L, p1.y), c, 2.0)
	draw_line(Vector2(p0.x, p1.y), Vector2(p0.x, p1.y - L), c, 2.0)
	draw_line(p1, p1 - Vector2(L, 0), c, 2.0)
	draw_line(p1, p1 - Vector2(0, L), c, 2.0)
