class_name RadialMenu
extends Control
## Menu radial contextual animado (construção/produção/melhorias). OWNER: agente ui-world. CONTRATO:
## mantenha open_menu/close_menu e os sinais. O HUD (agente ui-hud) monta as opções e trata option_selected.
## Chaves de cada opção (Dictionary):
##   "id": String, "label": String, "sublabel": String (ex.: custo "150 S · 50 E"), "enabled": bool,
##   "payload": Variant (devolvido em option_selected),
##   opcionais: "tooltip": String (multilinha: descrição, stats, requisitos), "reason": String (por que está
##   desabilitada), "icon": String (dica de ícone: "infantry"|"vehicle"|"aircraft"|"building"|"upgrade"|"power"|
##   "turret"|"recycle"|"rally"|"hub"|<building_id>), "cost": Dictionary {"sup","ene"}, "progress": float 0..1
##   (item em andamento), "hotkey": String, "accent": Color.
## Comportamento: abre animado na posição (presa à tela), clique numa opção emite option_selected(id, payload)
## (o HUD decide se fecha); Esc/clique direito/clique fora fecha (menu_closed). Opção desabilitada clicada:
## NÃO emite — toca "ui_error" e mostra a "reason" no tooltip.
##
## Extras: o nó cobre a tela inteira enquanto aberto (bloqueia cliques no mundo; roda/botão do meio passam).
## Reabrir com o MESMO título enquanto aberto = atualização sem re-animar. Teclas 1–9 (ou "hotkey" da opção)
## escolhem a opção. Fechar anima ~0.1 s; menu_closed é emitido imediatamente. Use is_open() para saber o estado.

signal option_selected(option_id: String, payload: Variant)
signal menu_closed

@export var radius: float = 112.0

const TILE := Vector2(132.0, 62.0)
const CHAMFER := 8.0
const HUB_R := 38.0
const TIP_W := 252.0
const OPEN_TIME := 0.12
const CLOSE_TIME := 0.09
const HOVER_GAP_MS := 55

var _opts: Array[Dictionary] = []
var _title: String = ""
var _pos: Vector2 = Vector2.ZERO
var _open: bool = false
var _amt: float = 0.0
var _last_us: int = 0
var _hover: int = -1
var _hover_v: PackedFloat32Array = PackedFloat32Array()
var _shake: PackedFloat32Array = PackedFloat32Array()
var _flash: PackedFloat32Array = PackedFloat32Array()
var _centers: PackedVector2Array = PackedVector2Array()
var _ring_r: PackedFloat32Array = PackedFloat32Array()
var _bounds: Rect2 = Rect2()
var _labels: PackedStringArray = PackedStringArray()
var _line2: PackedStringArray = PackedStringArray()
var _reasons: PackedStringArray = PackedStringArray()
var _keys: PackedStringArray = PackedStringArray()
var _cost_txt: Array = []
var _title_lines: Array[String] = []
var _poly_fill: PackedVector2Array = PackedVector2Array()
var _poly_line: PackedVector2Array = PackedVector2Array()
var _tip: Array[Dictionary] = []
var _tip_h: float = 0.0
var _tip_idx: int = -2
var _last_mouse: Vector2 = Vector2(-9999, -9999)
var _last_hover_ms: int = 0
var _tmp_pts: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 60
	_build_polys()
	set_process(false)


func _build_polys() -> void:
	var h := TILE * 0.5
	var c := CHAMFER
	_poly_fill = PackedVector2Array([
		Vector2(-h.x + c, -h.y), Vector2(h.x - c, -h.y), Vector2(h.x, -h.y + c), Vector2(h.x, h.y - c),
		Vector2(h.x - c, h.y), Vector2(-h.x + c, h.y), Vector2(-h.x, h.y - c), Vector2(-h.x, -h.y + c)])
	_poly_line = _poly_fill.duplicate()
	_poly_line.append(_poly_fill[0])


# ------------------------------------------------------------------ API pública

func is_open() -> bool:
	return _open


## Retângulo (coords de tela) ocupado pelo menu (sem o tooltip). Vazio se fechado.
func get_menu_rect() -> Rect2:
	if not _open:
		return Rect2()
	return Rect2(_pos + _bounds.position, _bounds.size)


## Posição de tela da seleção atual de hover (para testes/HUD): índice da opção sob o ponto, ou -1.
func option_index_at(screen_pos: Vector2) -> int:
	var rel := screen_pos - _pos
	for i in range(_centers.size()):
		var c := _centers[i]
		if absf(rel.x - c.x) <= TILE.x * 0.5 and absf(rel.y - c.y) <= TILE.y * 0.5:
			return i
	return -1


## Simula o mouse sobre um ponto (usado pelo mouse real e por testes).
func set_hover_at(screen_pos: Vector2) -> void:
	_set_hover(option_index_at(screen_pos))


## Ativa a opção i (clique ou tecla). Desabilitada: som de erro, sem sinal.
func activate_option(i: int) -> void:
	if not _open or i < 0 or i >= _opts.size():
		return
	var opt: Dictionary = _opts[i]
	if not bool(opt.get("enabled", true)):
		_play("ui_error")
		_shake[i] = 0.3
		_set_hover(i)
		return
	_play("ui_click")
	_flash[i] = 0.25
	var oid: String = str(opt.get("id", ""))
	var payload: Variant = opt.get("payload", null)
	option_selected.emit(oid, payload)


func open_menu(screen_pos: Vector2, title: String, options: Array[Dictionary]) -> void:
	var refresh := _open and title == _title
	var old_ids: PackedStringArray = PackedStringArray()
	for o in _opts:
		old_ids.append(str(o.get("id", "")))
	var old_hv := _hover_v
	var old_fl := _flash
	_opts = options.duplicate()
	_title = title
	var vp := _viewport_size()
	size = vp
	global_position = Vector2.ZERO
	_rebuild_texts()
	_layout(vp)
	var n := _opts.size()
	_hover_v = PackedFloat32Array()
	_shake = PackedFloat32Array()
	_flash = PackedFloat32Array()
	_hover_v.resize(n)
	_shake.resize(n)
	_flash.resize(n)
	if refresh:
		# preserva estados visuais das opções que continuam (por id)
		for i in range(n):
			var idx := old_ids.find(str(_opts[i].get("id", "")))
			if idx >= 0 and idx < old_hv.size():
				_hover_v[i] = old_hv[idx]
				_flash[i] = old_fl[idx]
		var target := _clamp_center(screen_pos)
		if target.distance_to(_pos) > 24.0:
			_pos = target
		else:
			_pos = _clamp_center(_pos)
		if _hover >= n:
			_hover = -1
		_tip_idx = -2
	else:
		_pos = _clamp_center(screen_pos)
		_hover = -1
		_tip_idx = -2
		_amt = 0.0 if not _open else _amt
		_last_mouse = Vector2(-9999, -9999)
		_play("ui_open")
	_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_PASS
	_last_us = Time.get_ticks_usec()
	set_process(true)
	queue_redraw()


func close_menu() -> void:
	if not _open:
		return
	_open = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover = -1
	menu_closed.emit()


# ------------------------------------------------------------------ construção de textos/layout

func _font() -> Font:
	var f: Font = get_theme_default_font()
	if f == null:
		f = ThemeDB.fallback_font
	return f


func _viewport_size() -> Vector2:
	if is_inside_tree():
		return get_viewport_rect().size
	return Vector2(1280, 720)


func _fit(text: String, fsize: int, max_w: float) -> String:
	var f := _font()
	if f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x <= max_w:
		return text
	var s := text
	while s.length() > 1:
		s = s.substr(0, s.length() - 1)
		if f.get_string_size(s + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x <= max_w:
			return s.strip_edges() + "…"
	return "…"


func _wrap(text: String, fsize: int, max_w: float) -> Array[String]:
	var out: Array[String] = []
	var f := _font()
	for para in text.split("\n"):
		var words := para.split(" ", false)
		if words.is_empty():
			out.append("")
			continue
		var cur := ""
		for w in words:
			var trial: String = w if cur == "" else cur + " " + w
			if cur != "" and f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w:
				out.append(cur)
				cur = w
			else:
				cur = trial
		out.append(cur)
	return out


func _rebuild_texts() -> void:
	var n := _opts.size()
	_labels = PackedStringArray()
	_line2 = PackedStringArray()
	_reasons = PackedStringArray()
	_keys = PackedStringArray()
	_cost_txt.clear()
	var text_w := TILE.x - 52.0
	for i in range(n):
		var o: Dictionary = _opts[i]
		_labels.append(_fit(str(o.get("label", "")), 13, text_w))
		_line2.append(_fit(str(o.get("sublabel", "")), 11, text_w))
		_reasons.append(_fit(str(o.get("reason", "")), 10, TILE.x - 14.0))
		var hk: String = str(o.get("hotkey", ""))
		if hk == "" and i < 9:
			hk = str(i + 1)
		_keys.append(hk)
		var cost: Dictionary = o.get("cost", {})
		var sup := int(cost.get("sup", 0))
		var ene := int(cost.get("ene", 0))
		_cost_txt.append([str(sup) if sup > 0 else "", str(ene) if ene > 0 else ""])
	_title_lines = _wrap(_title, 12, HUB_R * 1.7)
	if _title_lines.size() > 2:
		var merged: String = _title_lines[1] + " " + _title_lines[2]
		_title_lines = [_title_lines[0], _fit(merged, 12, HUB_R * 1.7)]


func _layout(_vp: Vector2) -> void:
	var n := _opts.size()
	_centers = PackedVector2Array()
	_centers.resize(n)
	_ring_r = PackedFloat32Array()
	if n == 0:
		_bounds = Rect2(-HUB_R, -HUB_R, HUB_R * 2.0, HUB_R * 2.0)
		return
	var inner := n
	if n > 8:
		inner = maxi(3, n / 2)
	var outer := n - inner
	var k := 1.0
	for _it in range(60):
		_place(inner, outer, radius * k, (radius + 82.0) * k)
		if not _overlaps():
			break
		k += 0.04
	_ring_r.append(radius * k)
	if outer > 0:
		_ring_r.append((radius + 82.0) * k)
	var minp := Vector2(INF, INF)
	var maxp := Vector2(-INF, -INF)
	for c in _centers:
		minp = Vector2(minf(minp.x, c.x - TILE.x * 0.5), minf(minp.y, c.y - TILE.y * 0.5))
		maxp = Vector2(maxf(maxp.x, c.x + TILE.x * 0.5), maxf(maxp.y, c.y + TILE.y * 0.5))
	minp = Vector2(minf(minp.x, -HUB_R), minf(minp.y, -HUB_R))
	maxp = Vector2(maxf(maxp.x, HUB_R), maxf(maxp.y, HUB_R))
	_bounds = Rect2(minp, maxp - minp)


func _place(inner: int, outer: int, r0: float, r1: float) -> void:
	var start := -PI * 0.5
	if inner == 2 and outer == 0:
		start = 0.0
	for i in range(inner):
		var a := start + TAU * float(i) / float(inner)
		_centers[i] = Vector2(cos(a), sin(a)) * r0
	for j in range(outer):
		var a2 := start + TAU * (float(j) + 0.5) / float(outer)
		_centers[inner + j] = Vector2(cos(a2), sin(a2)) * r1


func _overlaps() -> bool:
	var gap := 6.0
	var n := _centers.size()
	for i in range(n):
		for j in range(i + 1, n):
			var d := _centers[i] - _centers[j]
			if absf(d.x) < TILE.x + gap and absf(d.y) < TILE.y + gap:
				return true
	return false


func _clamp_center(p: Vector2) -> Vector2:
	var vp := _viewport_size()
	var m := 10.0
	var lo := Vector2(m - _bounds.position.x, m - _bounds.position.y)
	var hi := Vector2(vp.x - m - _bounds.end.x, vp.y - m - _bounds.end.y)
	return Vector2(clampf(p.x, lo.x, maxf(lo.x, hi.x)), clampf(p.y, lo.y, maxf(lo.y, hi.y)))


# ------------------------------------------------------------------ entrada

func _input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if k.keycode == KEY_ESCAPE:
			close_menu()
			get_viewport().set_input_as_handled()
			return
		if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
			return
		var idx := -1
		var ch := ""
		if k.unicode > 32:
			ch = String.chr(k.unicode).to_upper()
		if ch != "":
			for i in range(_opts.size()):
				var hk: String = str(_opts[i].get("hotkey", ""))
				if hk != "" and hk.to_upper() == ch:
					idx = i
					break
		if idx < 0:
			var kc: int = k.keycode
			if kc >= KEY_1 and kc <= KEY_9:
				idx = kc - KEY_1
			elif kc >= KEY_KP_1 and kc <= KEY_KP_9:
				idx = kc - KEY_KP_1
			else:
				return
			get_viewport().set_input_as_handled()
			if idx >= _opts.size():
				return
		else:
			get_viewport().set_input_as_handled()
		activate_option(idx)


func _gui_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_last_mouse = mm.position
		set_hover_at(mm.position)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
				accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			var i := option_index_at(mb.position)
			if i >= 0:
				activate_option(i)
			elif not _inside_hub_or_tip(mb.position):
				close_menu()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			accept_event()
			close_menu()


func _inside_hub_or_tip(p: Vector2) -> bool:
	if p.distance_to(_pos) <= HUB_R:
		return true
	var tr := _tip_rect()
	return tr.size.x > 0.0 and tr.has_point(p)


func _set_hover(i: int) -> void:
	if i == _hover:
		return
	_hover = i
	_tip_idx = -2
	if i >= 0:
		var now := Time.get_ticks_msec()
		if now - _last_hover_ms >= HOVER_GAP_MS:
			_last_hover_ms = now
			_play("ui_hover")


func _play(sound: String) -> void:
	if is_inside_tree():
		Sfx.play_ui(sound)


# ------------------------------------------------------------------ animação

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := clampf(float(now - _last_us) / 1000000.0, 0.0, 0.1)
	_last_us = now
	if _open:
		_amt = minf(1.0, _amt + dt / OPEN_TIME)
	else:
		_amt = maxf(0.0, _amt - dt / CLOSE_TIME)
		if _amt <= 0.0:
			visible = false
			set_process(false)
			return
	var vp := _viewport_size()
	if size != vp:
		size = vp
		global_position = Vector2.ZERO
		_pos = _clamp_center(_pos)
	if _open:
		var mp := get_viewport().get_mouse_position()
		if mp != _last_mouse:
			_last_mouse = mp
			set_hover_at(mp)
	var kh := clampf(dt * 14.0, 0.0, 1.0)
	for i in range(_hover_v.size()):
		_hover_v[i] = lerpf(_hover_v[i], 1.0 if (i == _hover and _open) else 0.0, kh)
		_shake[i] = maxf(0.0, _shake[i] - dt)
		_flash[i] = maxf(0.0, _flash[i] - dt)
	queue_redraw()


# ------------------------------------------------------------------ desenho

func _draw() -> void:
	if _amt <= 0.001 or _opts.is_empty() and _title == "":
		return
	var t := _amt
	var e := 1.0 - pow(1.0 - t, 3.0)
	var sc := lerpf(0.55, 1.0, e) if _open else lerpf(0.8, 1.0, e)
	modulate = Color(1, 1, 1, clampf(t * 1.4, 0.0, 1.0))
	var f := _font()
	var n := _opts.size()
	# guias: anéis e raios
	draw_set_transform(_pos, 0.0, Vector2(sc, sc))
	for r in _ring_r:
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(UITheme.ACCENT, 0.10), 1.5, true)
	for i in range(n):
		var c := _centers[i]
		var dirv := c.normalized()
		draw_line(dirv * (HUB_R + 2.0), c - dirv * 20.0, Color(UITheme.ACCENT, 0.12 + 0.3 * (_hover_v[i] if i < _hover_v.size() else 0.0)), 1.5, true)
	_draw_hub(f)
	for i in range(n):
		_draw_tile(i, f, sc)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if _open and _amt >= 0.95 and _hover >= 0 and _hover < n:
		_draw_tooltip(f)


func _draw_hub(f: Font) -> void:
	draw_circle(Vector2.ZERO, HUB_R, Color(0.016, 0.026, 0.044, 0.92))
	draw_arc(Vector2.ZERO, HUB_R, 0.0, TAU, 48, Color(1, 1, 1, 0.16), 1.0, true)
	draw_arc(Vector2.ZERO, HUB_R + 4.0, -PI * 0.5 - 0.35, -PI * 0.5 + 0.35, 16, Color(UITheme.ACCENT, 0.9), 2.0, true)
	var lines := _title_lines
	var lh := 14.0
	var y0 := -(float(lines.size()) - 1.0) * lh * 0.5 + 4.0
	for i in range(lines.size()):
		var p := Vector2(-HUB_R, y0 + float(i) * lh)
		draw_string(f, p, lines[i], HORIZONTAL_ALIGNMENT_CENTER, HUB_R * 2.0, 12, UITheme.TEXT)


func _draw_tile(i: int, f: Font, sc: float) -> void:
	var o: Dictionary = _opts[i]
	var enabled: bool = bool(o.get("enabled", true))
	var hv: float = _hover_v[i]
	var fl: float = _flash[i]
	var accent: Color = o.get("accent", UITheme.ACCENT)
	var c := _centers[i]
	var shake := 0.0
	if _shake[i] > 0.0:
		shake = sin(_shake[i] * 70.0) * 4.0 * (_shake[i] / 0.3)
	var s := sc * (1.0 + 0.05 * hv - 0.04 * fl)
	draw_set_transform(_pos + (c + Vector2(shake, 0.0)) * sc, 0.0, Vector2(s, s))
	var h := TILE * 0.5
	# fundo
	var bg: Color
	var border: Color
	if enabled:
		bg = Color(0.016, 0.026, 0.044, 0.90).lerp(Color(0.07, 0.10, 0.15, 0.95), hv)
		border = Color(1, 1, 1, 0.10).lerp(Color(UITheme.ACCENT, 0.9), hv)
	else:
		bg = Color(0.016, 0.026, 0.044, 0.78).lerp(Color(0.05, 0.06, 0.08, 0.85), hv)
		border = Color(1, 1, 1, 0.06)
	if fl > 0.0:
		bg = bg.lerp(Color(accent, 0.9), fl * 2.0)
	draw_colored_polygon(_poly_fill, bg)
	if hv > 0.02 and enabled:
		draw_rect(Rect2(-h.x + 2.0, -h.y + 2.0, 3.0, TILE.y - 4.0), Color(accent, 0.5 * hv))
	draw_polyline(_poly_line, border, 1.5 + hv * 0.8, true)
	# insígnia do ícone
	var ic := Vector2(-h.x + 26.0, 0.0)
	var base_col: Color = accent if enabled else Color(0.5, 0.54, 0.6)
	draw_circle(ic, 18.0, Color(1, 1, 1, 0.04))
	var prog: float = float(o.get("progress", 0.0))
	if prog > 0.0:
		draw_arc(ic, 18.5, 0.0, TAU, 32, Color(1, 1, 1, 0.12), 2.5, true)
		draw_arc(ic, 18.5, -PI * 0.5, -PI * 0.5 + TAU * clampf(prog, 0.0, 1.0), 32, UITheme.GOOD, 3.0, true)
	else:
		draw_arc(ic, 18.0, 0.0, TAU, 32, Color(base_col, 0.18), 1.0, true)
	_draw_icon(str(o.get("icon", "building")), ic, 10.5, base_col if enabled else Color(0.5, 0.54, 0.6, 0.8))
	# hotkey
	if _keys[i] != "":
		draw_string(f, Vector2(-h.x + 6.0, -h.y + 11.0), _keys[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(UITheme.ACCENT, 0.6 if enabled else 0.3))
	# textos
	var tx := -h.x + 48.0
	var has_reason: bool = (not enabled) and _reasons[i] != ""
	var y1 := -6.0 if has_reason else -1.0
	var y2 := 10.0 if has_reason else 15.0
	draw_string(f, Vector2(tx, y1), _labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.TEXT if enabled else Color(UITheme.TEXT_DIM, 0.75))
	if prog > 0.0:
		draw_string(f, Vector2(tx, y2), "%d%%" % int(prog * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UITheme.GOOD)
	elif not (_cost_txt[i][0] == "" and _cost_txt[i][1] == ""):
		_draw_cost(f, Vector2(tx, y2), _cost_txt[i][0], _cost_txt[i][1], 11, 1.0 if enabled else 0.5)
	elif _line2[i] != "":
		draw_string(f, Vector2(tx, y2), _line2[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UITheme.TEXT_DIM)
	if has_reason:
		draw_string(f, Vector2(-h.x + 8.0, h.y - 5.0), _reasons[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(UITheme.DANGER, 0.9))
	if prog > 0.0:
		draw_rect(Rect2(-h.x + 4.0, h.y - 4.0, (TILE.x - 8.0) * clampf(prog, 0.0, 1.0), 2.0), UITheme.GOOD)


## Desenha "■ 150  ◆ 50" a partir de `p` (baseline). Retorna a largura usada.
func _draw_cost(f: Font, p: Vector2, sup: String, ene: String, fsize: int, a: float) -> float:
	var x := p.x
	if sup != "":
		var col := Color(UITheme.SUPPLY, a)
		draw_rect(Rect2(x, p.y - 8.0, 7.0, 7.0), col)
		x += 10.0
		draw_string(f, Vector2(x, p.y), sup, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
		x += f.get_string_size(sup, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 8.0
	if ene != "":
		var col2 := Color(UITheme.ENERGY, a)
		var cy := p.y - 4.5
		draw_colored_polygon(PackedVector2Array([Vector2(x + 4.0, cy - 4.5), Vector2(x + 8.0, cy), Vector2(x + 4.0, cy + 4.5), Vector2(x, cy)]), col2)
		x += 11.0
		draw_string(f, Vector2(x, p.y), ene, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col2)
		x += f.get_string_size(ene, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x + 4.0
	return x - p.x


# ------------------------------------------------------------------ tooltip

func _tip_rect() -> Rect2:
	if not _open or _hover < 0 or _hover >= _opts.size() or _amt < 0.95:
		return Rect2()
	_ensure_tip()
	var vp := _viewport_size()
	var menu_r := Rect2(_pos + _bounds.position, _bounds.size)
	var x := menu_r.end.x + 10.0
	if x + TIP_W > vp.x - 8.0:
		x = menu_r.position.x - 10.0 - TIP_W
	x = maxf(8.0, x)
	var y := _pos.y + _centers[_hover].y - _tip_h * 0.5
	y = clampf(y, 8.0, maxf(8.0, vp.y - 8.0 - _tip_h))
	return Rect2(x, y, TIP_W, _tip_h)


func _ensure_tip() -> void:
	if _tip_idx == _hover:
		return
	_tip_idx = _hover
	_tip.clear()
	var o: Dictionary = _opts[_hover]
	var enabled: bool = bool(o.get("enabled", true))
	var inner := TIP_W - 22.0
	_tip.append({"k": "title", "t": str(o.get("label", "")), "h": 20.0})
	var cost: Dictionary = o.get("cost", {})
	if int(cost.get("sup", 0)) > 0 or int(cost.get("ene", 0)) > 0:
		_tip.append({"k": "cost", "sup": str(int(cost.get("sup", 0))) if int(cost.get("sup", 0)) > 0 else "",
			"ene": str(int(cost.get("ene", 0))) if int(cost.get("ene", 0)) > 0 else "", "h": 20.0})
	elif str(o.get("sublabel", "")) != "":
		_tip.append({"k": "line", "t": str(o.get("sublabel", "")), "c": UITheme.WARN, "h": 16.0})
	var tt: String = str(o.get("tooltip", ""))
	if tt != "":
		for ln in _wrap(tt, 12, inner):
			_tip.append({"k": "line", "t": ln, "c": UITheme.TEXT_DIM, "h": 16.0})
	var reason: String = str(o.get("reason", ""))
	if not enabled and reason != "":
		_tip.append({"k": "gap", "h": 4.0})
		for ln2 in _wrap(reason, 12, inner):
			_tip.append({"k": "line", "t": ln2, "c": UITheme.DANGER, "h": 16.0})
	var total := 16.0
	for d in _tip:
		total += float(d["h"])
	_tip_h = total


func _draw_tooltip(f: Font) -> void:
	var r := _tip_rect()
	if r.size.x <= 0.0:
		return
	draw_style_box(UITheme.box(Color(0.016, 0.026, 0.044, 0.94), Color(1, 1, 1, 0.10), 1, 2), r)
	draw_rect(Rect2(r.position.x, r.position.y, 2.0, r.size.y), UITheme.ACCENT)
	var y := r.position.y + 8.0
	var x := r.position.x + 12.0
	for d in _tip:
		var hh: float = d["h"]
		var kind: String = d["k"]
		match kind:
			"title":
				draw_string(f, Vector2(x, y + 14.0), str(d["t"]), HORIZONTAL_ALIGNMENT_LEFT, TIP_W - 22.0, 15, UITheme.TEXT)
			"cost":
				_draw_cost(f, Vector2(x, y + 13.0), str(d["sup"]), str(d["ene"]), 13, 1.0)
			"line":
				draw_string(f, Vector2(x, y + 12.0), str(d["t"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, d["c"])
		y += hh


# ------------------------------------------------------------------ ícones vetoriais

const _ICON_KEYS := ["infantry", "vehicle", "aircraft", "building", "upgrade", "power", "turret", "recycle", "rally", "hub",
	"supply", "barracks", "garage", "hangar", "armory"]


func _icon_key(hint: String) -> String:
	var h := hint.to_lower()
	if h in _ICON_KEYS:
		return h
	var parts := h.split("_")
	if parts.size() > 1 and parts[parts.size() - 1] in _ICON_KEYS:
		return parts[parts.size() - 1]
	return "building"


func _pts(c: Vector2, r: float, arr: Array) -> PackedVector2Array:
	_tmp_pts.resize(arr.size() / 2)
	for i in range(arr.size() / 2):
		_tmp_pts[i] = c + Vector2(float(arr[i * 2]), float(arr[i * 2 + 1])) * r
	return _tmp_pts


func _draw_icon(hint: String, c: Vector2, r: float, col: Color) -> void:
	var tex := HudIconSet.get_tex(_icon_key(hint))
	if tex != null:
		draw_texture_rect(tex, Rect2(c - Vector2(r, r) * 1.05, Vector2(r, r) * 2.1), false, col)
		return
	var w := maxf(1.5, r * 0.16)
	match _icon_key(hint):
		"infantry", "barracks":
			draw_circle(c + Vector2(0, -0.55) * r, 0.3 * r, col)
			draw_colored_polygon(_pts(c, r, [-0.62, 0.0, 0.62, 0.0, 0.45, 0.95, -0.45, 0.95]), col)
			draw_line(c + Vector2(0.35, 0.25) * r, c + Vector2(0.98, -0.45) * r, col, w)
		"vehicle", "garage":
			draw_colored_polygon(_pts(c, r, [-0.95, 0.12, 0.95, 0.12, 0.78, 0.72, -0.78, 0.72]), col)
			draw_rect(Rect2(c + Vector2(-0.42, -0.38) * r, Vector2(0.8, 0.5) * r), col)
			draw_line(c + Vector2(0.35, -0.15) * r, c + Vector2(1.05, -0.15) * r, col, w)
		"aircraft", "hangar":
			draw_colored_polygon(_pts(c, r, [0.0, -1.0, 0.16, -0.35, 0.98, 0.3, 0.98, 0.52, 0.16, 0.24, 0.1, 0.8, 0.4, 0.95, -0.4, 0.95, -0.1, 0.8, -0.16, 0.24, -0.98, 0.52, -0.98, 0.3, -0.16, -0.35]), col)
		"upgrade":
			draw_colored_polygon(_pts(c, r, [0.0, -1.0, 0.85, 0.0, 0.38, 0.0, 0.38, 0.95, -0.38, 0.95, -0.38, 0.0, -0.85, 0.0]), col)
		"power":
			draw_colored_polygon(_pts(c, r, [0.25, -1.0, -0.6, 0.12, -0.08, 0.12, -0.28, 1.0, 0.62, -0.22, 0.06, -0.22]), col)
		"turret":
			draw_colored_polygon(_pts(c, r, [-0.75, 0.95, 0.75, 0.95, 0.5, 0.35, -0.5, 0.35]), col)
			draw_circle(c + Vector2(0, 0.1) * r, 0.45 * r, col)
			draw_line(c + Vector2(0.2, -0.05) * r, c + Vector2(0.98, -0.65) * r, col, w * 1.6)
		"recycle":
			draw_arc(c, 0.68 * r, -0.2, 2.35, 14, col, w * 1.3, true)
			draw_arc(c, 0.68 * r, 2.94, 5.49, 14, col, w * 1.3, true)
			var a1 := 2.35
			var p1 := c + Vector2(cos(a1), sin(a1)) * 0.68 * r
			draw_colored_polygon(PackedVector2Array([p1 + Vector2(0.45, 0.2) * r, p1 + Vector2(-0.3, 0.5) * r, p1 + Vector2(-0.1, -0.35) * r]), col)
			var a2 := 5.49
			var p2 := c + Vector2(cos(a2), sin(a2)) * 0.68 * r
			draw_colored_polygon(PackedVector2Array([p2 + Vector2(-0.45, -0.2) * r, p2 + Vector2(0.3, -0.5) * r, p2 + Vector2(0.1, 0.35) * r]), col)
		"rally":
			draw_line(c + Vector2(-0.5, -0.95) * r, c + Vector2(-0.5, 0.95) * r, col, w * 1.2)
			draw_colored_polygon(_pts(c, r, [-0.5, -0.95, 0.85, -0.5, -0.5, 0.0]), col)
		"hub":
			var hexo := PackedVector2Array()
			var hexi := PackedVector2Array()
			for k in range(6):
				var a := TAU * float(k) / 6.0 + PI / 6.0
				hexo.append(c + Vector2(cos(a), sin(a)) * 0.98 * r)
				hexi.append(c + Vector2(cos(a), sin(a)) * 0.5 * r)
			hexo.append(hexo[0])
			draw_polyline(hexo, col, w, true)
			draw_colored_polygon(hexi, col)
		"supply":
			draw_rect(Rect2(c + Vector2(-0.8, -0.45) * r, Vector2(1.6, 1.2) * r), col, false, w)
			draw_line(c + Vector2(-0.8, 0.15) * r, c + Vector2(0.8, 0.15) * r, col, w)
			draw_line(c + Vector2(0, -0.45) * r, c + Vector2(0, 0.75) * r, col, w)
			draw_colored_polygon(_pts(c, r, [-0.5, -0.45, 0.5, -0.45, 0.3, -0.9, -0.3, -0.9]), col)
		"armory":
			draw_arc(c, 0.55 * r, 0.0, TAU, 20, col, w * 1.4, true)
			for k in range(8):
				var ga := TAU * float(k) / 8.0
				var dv := Vector2(cos(ga), sin(ga))
				draw_line(c + dv * 0.6 * r, c + dv * 0.98 * r, col, w * 1.6)
			draw_circle(c, 0.2 * r, col)
		_:
			draw_colored_polygon(_pts(c, r, [-0.9, -0.1, 0.0, -0.95, 0.9, -0.1]), col)
			draw_rect(Rect2(c + Vector2(-0.68, -0.1) * r, Vector2(1.36, 0.95) * r), col)
			draw_rect(Rect2(c + Vector2(-0.18, 0.3) * r, Vector2(0.36, 0.55) * r), Color(0.02, 0.04, 0.08, 0.85))
