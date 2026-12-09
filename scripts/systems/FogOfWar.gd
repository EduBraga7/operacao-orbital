class_name FogOfWar
extends Node3D
## Névoa de guerra por EQUIPE em grade de C.FOG_CELL m. OWNER: agente fog-minimap.
## tick(): a cada ~0.2 s recalcula a visibilidade de cada equipe a partir da `vision` de suas entidades
## (unidades, prédios, torretas, pontos capturados) + revelações temporárias (reveal()).
## Marca explorado. Atualiza a textura da equipe local e os uniforms do material do chão
## (game.map.get_ground_material(): fog_texture, fog_enabled, map_min, map_size).
## Define e.visible_to_local / e.seen_by_local e a visibilidade dos nós (e.visible) de entidades NÃO aliadas:
##  - unidades inimigas: visíveis só em células visíveis;
##  - estruturas inimigas: aparecem quando vistas e continuam "lembradas" (visíveis) depois;
##  - neutros (pontos, caixas, locais): visíveis se explorados.
## Se desativada (MatchConfig.fog_enabled == false ou espectador): tudo visível.
##
## API extra: stamp_vision(), force_update(), get_grid_cell(), is_cell_visible/explored(), get_visible_cell_count(),
## get_map_min()/get_map_size(), signal local_fog_changed.

signal local_fog_changed

const UPDATE_INTERVAL := 0.2
const MAX_STAMP_KEY := 160
const VIS_UNEXPLORED := 0
const VIS_EXPLORED := 128
const VIS_VISIBLE := 255

var game: Game = null
var enabled: bool = true
var cell: float = C.FOG_CELL
var width: int = 0
var height: int = 0
var local_team: int = -1

var _map_min: Vector2 = Vector2(-100, -100)
var _map_size: Vector2 = Vector2(200, 200)
## team -> PackedByteArray (0/1) — visível agora.
var _vis: Dictionary = {}
## team -> PackedByteArray (0/1) — já explorado.
var _exp: Dictionary = {}
## chave (raio em meias-células) -> larguras de linha (PackedInt32Array indexado por dy + r).
var _spans: Dictionary = {}
var _stamped: Dictionary = {}
## Revelações temporárias: { "team", "cx", "cy", "key", "left" }
var _reveals: Array[Dictionary] = []
var _timer: float = 999.0
var _dirty: bool = true
var _connected: bool = false

# --- estado da equipe local
var _applied_local: int = -2
var _applied_enabled: bool = true
var _img: Image = null
var _tex: ImageTexture = null
var _img_data: PackedByteArray = PackedByteArray()
var _prev_local_vis: PackedByteArray = PackedByteArray()
var _prev_local_exp: PackedByteArray = PackedByteArray()
var _props_dirty: bool = true
## Para cada prop: índice de célula(s) de teste e se está mostrado.
var _prop_pts: Array[PackedVector2Array] = []
var _prop_shown: Array[bool] = []


func setup(p_game: Game, map_size: Vector2, p_enabled: bool) -> void:
	game = p_game
	enabled = p_enabled
	cell = C.FOG_CELL
	_map_size = map_size
	_map_min = -map_size * 0.5
	width = maxi(1, int(ceil(map_size.x / cell)))
	height = maxi(1, int(ceil(map_size.y / cell)))
	_vis.clear()
	_exp.clear()
	_reveals.clear()
	_stamped.clear()
	_prev_local_vis = PackedByteArray()
	_prev_local_exp = PackedByteArray()
	_img = null
	_tex = null
	_applied_local = -2
	_timer = 999.0
	_dirty = true
	_props_dirty = true
	_prop_pts.clear()
	_prop_shown.clear()
	if game != null:
		for p in game.players:
			_ensure_team(p.team)
		_build_prop_cache()
		if not _connected and EventBus != null:
			EventBus.entity_spawned.connect(_on_entity_spawned)
			_connected = true


func _exit_tree() -> void:
	if _connected and EventBus != null and EventBus.entity_spawned.is_connected(_on_entity_spawned):
		EventBus.entity_spawned.disconnect(_on_entity_spawned)
		_connected = false


# ------------------------------------------------------------------ API pública

func tick(delta: float) -> void:
	if width <= 0:
		return
	# revelações temporárias expiram com o tempo de jogo
	var expired := false
	var i := _reveals.size() - 1
	while i >= 0:
		var r: Dictionary = _reveals[i]
		r["left"] = float(r["left"]) - delta
		if float(r["left"]) <= 0.0:
			_reveals.remove_at(i)
			expired = true
		i -= 1
	_timer += delta
	if _timer >= UPDATE_INTERVAL or _dirty or expired:
		_timer = 0.0
		_dirty = false
		_recompute()


## Recalcula agora (testes / mudanças bruscas).
func force_update() -> void:
	if width <= 0:
		return
	_timer = 0.0
	_dirty = false
	_recompute()


func is_visible_to_team(team: int, pos: Vector3) -> bool:
	if not enabled or team < 0 or width <= 0:
		return true
	var arr: PackedByteArray = _vis_of(team)
	return arr[_idx_of(pos)] != 0


func is_explored_by_team(team: int, pos: Vector3) -> bool:
	if not enabled or team < 0 or width <= 0:
		return true
	var arr: PackedByteArray = _exp_of(team)
	return arr[_idx_of(pos)] != 0


## Aliados sempre true; demais pela célula da posição (estruturas grandes: também pelas bordas).
## Neutros (sem dono): true se explorado pela equipe.
func is_entity_visible_to_team(team: int, e: Entity) -> bool:
	if not enabled or team < 0 or width <= 0:
		return true
	if e == null or not is_instance_valid(e):
		return false
	if e.owner_id >= 0 and e.team == team:
		return true
	if e.owner_id < 0 or e.kind == C.Kind.NEUTRAL:
		return _seen_pts(_exp_of(team), e)
	return _seen_pts(_vis_of(team), e)


## Revelação temporária (poder "reveal", sinalizadores).
func reveal(team: int, pos: Vector3, radius: float, duration: float) -> void:
	if width <= 0 or duration <= 0.0 or radius <= 0.0:
		return
	_ensure_team(team)
	var c := _cell_of(pos)
	var key := _key_of(radius)
	_reveals.append({"team": team, "cx": c.x, "cy": c.y, "key": key, "left": duration})
	_stamp_into(team, c.x, c.y, key)
	_dirty = true


## Marca visão pontual (sem expirar por conta própria; vale até o próximo recálculo) — útil p/ testes.
func stamp_vision(team: int, pos: Vector3, radius: float) -> void:
	if width <= 0:
		return
	_ensure_team(team)
	var c := _cell_of(pos)
	_stamp_into(team, c.x, c.y, _key_of(radius))


## Imagem da névoa da equipe local (L8: 0 inexplorado, 128 explorado, 255 visível) — minimapa.
## null se não há equipe local / névoa desativada.
func get_local_fog_image() -> Image:
	return _img


func get_local_fog_texture() -> Texture2D:
	return _tex


func get_grid_cell(pos: Vector3) -> Vector2i:
	return _cell_of(pos)


func is_cell_visible(team: int, cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= width or cy >= height:
		return false
	return _vis_of(team)[cy * width + cx] != 0


func is_cell_explored(team: int, cx: int, cy: int) -> bool:
	if cx < 0 or cy < 0 or cx >= width or cy >= height:
		return false
	return _exp_of(team)[cy * width + cx] != 0


func get_visible_cell_count(team: int) -> int:
	var n := 0
	for v in _vis_of(team):
		n += 1 if v != 0 else 0
	return n


func get_map_min() -> Vector2:
	return _map_min


func get_map_size() -> Vector2:
	return _map_size


# ------------------------------------------------------------------ grade

func _ensure_team(team: int) -> void:
	if team < 0 or width <= 0:
		return
	if not _vis.has(team):
		var a := PackedByteArray()
		a.resize(width * height)
		a.fill(0)
		_vis[team] = a
		var b := PackedByteArray()
		b.resize(width * height)
		b.fill(0)
		_exp[team] = b


func _vis_of(team: int) -> PackedByteArray:
	if not _vis.has(team):
		_ensure_team(team)
	return _vis[team]


func _exp_of(team: int) -> PackedByteArray:
	if not _exp.has(team):
		_ensure_team(team)
	return _exp[team]


func _cell_of(pos: Vector3) -> Vector2i:
	var cx := clampi(int(floor((pos.x - _map_min.x) / cell)), 0, width - 1)
	var cy := clampi(int(floor((pos.z - _map_min.y) / cell)), 0, height - 1)
	return Vector2i(cx, cy)


func _idx_of(pos: Vector3) -> int:
	var c := _cell_of(pos)
	return c.y * width + c.x


## Teste na posição central e, para entidades grandes, em 4 pontos da borda.
func _seen_pts(arr: PackedByteArray, e: Entity) -> bool:
	var p: Vector3 = e.global_position
	if arr[_idx_of(p)] != 0:
		return true
	if e.radius > cell * 0.75:
		var r: float = e.radius * 0.85
		if arr[_idx_of(p + Vector3(r, 0, 0))] != 0 or arr[_idx_of(p + Vector3(-r, 0, 0))] != 0 \
				or arr[_idx_of(p + Vector3(0, 0, r))] != 0 or arr[_idx_of(p + Vector3(0, 0, -r))] != 0:
			return true
	return false


## Chave do carimbo: raio em meias-células (resolução 0,5 célula).
func _key_of(radius: float) -> int:
	return clampi(int(round(radius / cell * 2.0)), 1, MAX_STAMP_KEY)


## Larguras (meia-largura em células) por linha dy ∈ [-R, R], R = ceil(rr). -1 = linha vazia.
func _get_spans(key: int) -> PackedInt32Array:
	if _spans.has(key):
		return _spans[key]
	var rr: float = float(key) * 0.5
	var rc: int = int(ceil(rr))
	var out := PackedInt32Array()
	out.resize(rc * 2 + 1)
	for dy in range(-rc, rc + 1):
		var d2: float = rr * rr - float(dy * dy)
		out[dy + rc] = int(floor(sqrt(d2))) if d2 >= 0.0 else -1
	_spans[key] = out
	return out


func _stamp_into(team: int, cx: int, cy: int, key: int) -> void:
	var vis: PackedByteArray = _vis_of(team)
	var exp_arr: PackedByteArray = _exp_of(team)
	var spans: PackedInt32Array = _get_spans(key)
	var rc: int = (spans.size() - 1) / 2
	var w := width
	for dy in range(-rc, rc + 1):
		var hw: int = spans[dy + rc]
		if hw < 0:
			continue
		var y := cy + dy
		if y < 0 or y >= height:
			continue
		var x0 := maxi(cx - hw, 0)
		var x1 := mini(cx + hw, w - 1)
		var base := y * w
		for x in range(x0, x1 + 1):
			vis[base + x] = 1
			exp_arr[base + x] = 1
	_vis[team] = vis
	_exp[team] = exp_arr


# ------------------------------------------------------------------ recálculo

func _recompute() -> void:
	# 1) zera visibilidade (explorado persiste)
	for t in _vis.keys():
		var a: PackedByteArray = _vis[t]
		a.fill(0)
		_vis[t] = a
	_stamped.clear()

	# 2) fontes de visão
	if game != null:
		for e in game.entities:
			if not is_instance_valid(e) or not e.alive:
				continue
			var team: int = e.team
			var vr: float = e.vision
			if e is CapturePoint:
				if e.owner_id < 0:
					continue
				var pl: PlayerState = game.get_player(e.owner_id)
				if pl == null:
					continue
				team = pl.team
				if vr <= 0.0:
					vr = CapturePoint.POINT_VISION
			elif e.owner_id < 0:
				continue
			if vr <= 0.0 or team < 0:
				continue
			if e is BaseHub and (e as BaseHub).constructing:
				vr = minf(vr, 10.0)
			_stamp_entity(team, e.global_position, vr)

	# 3) revelações temporárias
	for r in _reveals:
		_stamp_into(int(r["team"]), int(r["cx"]), int(r["cy"]), int(r["key"]))

	# 4) equipe local: textura, shader, entidades, props
	_update_local()


func _stamp_entity(team: int, pos: Vector3, vr: float) -> void:
	_ensure_team(team)
	var c := _cell_of(pos)
	var key := _key_of(vr)
	var sk: int = (((team + 1) * height + c.y) * width + c.x) * (MAX_STAMP_KEY + 1) + key
	if _stamped.has(sk):
		return
	_stamped[sk] = true
	_stamp_into(team, c.x, c.y, key)


# ------------------------------------------------------------------ equipe local

func _local_active() -> bool:
	return enabled and local_team >= 0 and width > 0


func _update_local() -> void:
	var active := _local_active()
	if local_team != _applied_local or enabled != _applied_enabled:
		_applied_local = local_team
		_applied_enabled = enabled
		_prev_local_vis = PackedByteArray()
		_prev_local_exp = PackedByteArray()
		_props_dirty = true
		if active:
			_ensure_local_image()
		else:
			_img = null
			_tex = null
		_apply_shader(active)
		local_fog_changed.emit()
	if not active:
		_reveal_everything()
		return
	_ensure_team(local_team)
	var vis: PackedByteArray = _vis[local_team]
	var exp_arr: PackedByteArray = _exp[local_team]
	if vis != _prev_local_vis or exp_arr != _prev_local_exp:
		if exp_arr != _prev_local_exp:
			_props_dirty = true
		_prev_local_vis = vis.duplicate()
		_prev_local_exp = exp_arr.duplicate()
		_write_image(vis, exp_arr)
	_update_entities(vis, exp_arr)
	if _props_dirty:
		_props_dirty = false
		_update_props(exp_arr)


func _ensure_local_image() -> void:
	_img_data.resize(width * height)
	_img_data.fill(0)
	_img = Image.create_from_data(width, height, false, Image.FORMAT_L8, _img_data)
	_tex = ImageTexture.create_from_image(_img)


func _write_image(vis: PackedByteArray, exp_arr: PackedByteArray) -> void:
	if _img == null:
		_ensure_local_image()
	var n := width * height
	for i in n:
		_img_data[i] = VIS_VISIBLE if vis[i] != 0 else (VIS_EXPLORED if exp_arr[i] != 0 else VIS_UNEXPLORED)
	_img.set_data(width, height, false, Image.FORMAT_L8, _img_data)
	if _tex != null:
		_tex.update(_img)
	local_fog_changed.emit()


func _apply_shader(active: bool) -> void:
	if game == null or game.map == null:
		return
	var mat: ShaderMaterial = game.map.get_ground_material()
	if mat == null:
		return
	mat.set_shader_parameter("map_min", _map_min)
	mat.set_shader_parameter("map_size", _map_size)
	if active and _tex != null:
		mat.set_shader_parameter("fog_texture", _tex)
	mat.set_shader_parameter("fog_enabled", active)


## Névoa desligada / sem jogador local: tudo visível (só toca em entidades ainda não marcadas).
func _reveal_everything() -> void:
	if game == null:
		return
	for e in game.entities:
		if not is_instance_valid(e) or e.seen_by_local:
			continue
		e.seen_by_local = true
		e.visible_to_local = true
		e.visible = true
	if _props_dirty:
		_props_dirty = false
		for i in _prop_shown.size():
			if not _prop_shown[i] and i < game.map.props.size():
				var n: Node3D = game.map.props[i]
				if is_instance_valid(n):
					n.visible = true
				_prop_shown[i] = true


func _update_entities(vis: PackedByteArray, exp_arr: PackedByteArray) -> void:
	if game == null:
		return
	for e in game.entities:
		if is_instance_valid(e):
			_apply_entity(e, vis, exp_arr)


func _apply_entity(e: Entity, vis: PackedByteArray, exp_arr: PackedByteArray) -> void:
	var show := true
	if e.owner_id >= 0 and e.kind != C.Kind.NEUTRAL:
		if e.team == local_team:
			show = true
		elif e.kind == C.Kind.UNIT:
			show = _seen_pts(vis, e)
		else:
			# estruturas: ao serem vistas ficam "lembradas"
			show = e.seen_by_local or _seen_pts(vis, e)
	else:
		show = _seen_pts(exp_arr, e)
	if show:
		e.seen_by_local = true
	e.visible_to_local = show
	if e.visible != show:
		e.visible = show


func _on_entity_spawned(e: Entity) -> void:
	if e == null or not is_instance_valid(e) or width <= 0:
		return
	if not _local_active() or not _vis.has(local_team):
		return
	_apply_entity(e, _vis[local_team], _exp[local_team])


# ------------------------------------------------------------------ props

func _build_prop_cache() -> void:
	_prop_pts.clear()
	_prop_shown.clear()
	if game == null or game.map == null:
		return
	var obs: Array[Dictionary] = game.map.obstacles
	var i := 0
	for n in game.map.props:
		var pts := PackedVector2Array()
		var c := Vector2(0, 0)
		var ext := 3.0
		if is_instance_valid(n):
			c = Vector2(n.global_position.x, n.global_position.z)
		if i < obs.size():
			var o: Dictionary = obs[i]
			if o.has("size"):
				var sz: Vector2 = o["size"]
				ext = maxf(sz.x, sz.y) * 0.5
			else:
				ext = float(o.get("radius", 3.0))
		pts.append(c)
		pts.append(c + Vector2(ext, 0.0) * 0.8)
		pts.append(c + Vector2(-ext, 0.0) * 0.8)
		pts.append(c + Vector2(0.0, ext) * 0.8)
		pts.append(c + Vector2(0.0, -ext) * 0.8)
		_prop_pts.append(pts)
		_prop_shown.append(true)
		i += 1


func _update_props(exp_arr: PackedByteArray) -> void:
	if game == null or game.map == null:
		return
	var props: Array[Node3D] = game.map.props
	var n := mini(props.size(), _prop_pts.size())
	for i in n:
		var node: Node3D = props[i]
		if not is_instance_valid(node):
			continue
		var show := false
		for p in _prop_pts[i]:
			if exp_arr[_idx_of(Vector3(p.x, 0.0, p.y))] != 0:
				show = true
				break
		if show != _prop_shown[i]:
			_prop_shown[i] = show
			node.visible = show
