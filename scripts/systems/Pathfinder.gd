class_name Pathfinder
extends RefCounted
## Navegação terrestre em grade (AStarGrid2D, células de C.NAV_CELL m, diagonais só sem obstáculos adjacentes).
## OWNER: agente world-nav.
## Coordenadas: mundo XZ <-> célula. O mapa vai de bounds.position até bounds.end.
##
## Bloqueios: cada forma (círculo/retângulo) registrada tem contagem por célula, então formas sobrepostas
## (rocha + prédio) não "desbloqueiam" uma à outra. Chamar duas vezes com os mesmos argumentos é idempotente
## (a forma é identificada por tipo+centro+tamanho). Desbloquear sem raio/tamanho idêntico remove qualquer
## forma registrada com o mesmo centro.

var cell_size: float = C.NAV_CELL
var bounds: Rect2 = Rect2()
var width: int = 0
var height: int = 0
var astar: AStarGrid2D = null

## Contagem de formas bloqueando cada célula (índice = y * width + x).
var _count: PackedInt32Array = PackedInt32Array()
## chave da forma -> PackedInt32Array de índices de célula
var _shapes: Dictionary = {}
## chave do centro ("x:z" arredondado a 0.1) -> Array[String] de chaves de forma
var _by_center: Dictionary = {}
var _blocked_total: int = 0
var _inv_cell: float = 0.5
## Rótulo de região conectada (4-vizinhança) por célula livre; -1 = bloqueada. Recalculado sob demanda
## quando algum bloqueio muda. Evita rodar o A* até um destino inalcançável (que varre a grade inteira).
var _comp: PackedInt32Array = PackedInt32Array()
var _comp_dirty: bool = true


## map_size: tamanho XZ (metros), mapa centrado na origem.
func setup(map_size: Vector2) -> void:
	cell_size = C.NAV_CELL
	_inv_cell = 1.0 / cell_size
	width = maxi(1, int(ceil(map_size.x / cell_size)))
	height = maxi(1, int(ceil(map_size.y / cell_size)))
	# A grade cobre width*cell x height*cell, centrada na origem (pode exceder map_size em < 1 célula).
	bounds = Rect2(-width * cell_size * 0.5, -height * cell_size * 0.5, width * cell_size, height * cell_size)
	_count = PackedInt32Array()
	_count.resize(width * height)
	_shapes.clear()
	_by_center.clear()
	_blocked_total = 0
	_comp_dirty = true
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, width, height)
	astar.cell_size = Vector2(1.0, 1.0)
	astar.offset = Vector2.ZERO
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


# ------------------------------------------------------------ conversões

func world_to_cell(pos: Vector3) -> Vector2i:
	var cx: int = int(floor((pos.x - bounds.position.x) * _inv_cell))
	var cz: int = int(floor((pos.z - bounds.position.y) * _inv_cell))
	return Vector2i(clampi(cx, 0, width - 1), clampi(cz, 0, height - 1))


func cell_to_world(c: Vector2i) -> Vector3:
	return Vector3(bounds.position.x + (c.x + 0.5) * cell_size, 0.0, bounds.position.y + (c.y + 0.5) * cell_size)


func is_in_bounds(pos: Vector3) -> bool:
	return bounds.has_point(Vector2(pos.x, pos.z))


func is_cell_in_grid(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < width and c.y < height


func is_cell_blocked(c: Vector2i) -> bool:
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return true
	return _count[c.y * width + c.x] > 0


## Posição fora da área ou em célula sólida.
func is_blocked(pos: Vector3) -> bool:
	if not is_in_bounds(pos):
		return true
	var cx: int = int(floor((pos.x - bounds.position.x) * _inv_cell))
	var cz: int = int(floor((pos.z - bounds.position.y) * _inv_cell))
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return true
	return _count[cz * width + cx] > 0


## Quantidade de células sólidas (diagnóstico/testes).
func get_blocked_cell_count() -> int:
	return _blocked_total


# ------------------------------------------------------------ bloqueios

func set_blocked_circle(center: Vector3, radius: float, blocked: bool = true) -> void:
	if width <= 0:
		return
	var key: String = "c:%s:%.2f" % [_center_key(center), radius]
	if blocked:
		if _shapes.has(key):
			return
		var cells: PackedInt32Array = _circle_cells(center, radius)
		_register(key, center, cells)
	else:
		_unregister(key, center)


## Retângulo rotacionado (yaw em rad, mesma convenção de rotation.y) com meia-extensão XZ.
func set_blocked_rect(center: Vector3, half_extents: Vector2, yaw: float = 0.0, blocked: bool = true) -> void:
	if width <= 0:
		return
	var key: String = "r:%s:%.2f:%.2f:%.3f" % [_center_key(center), half_extents.x, half_extents.y, yaw]
	if blocked:
		if _shapes.has(key):
			return
		var cells: PackedInt32Array = _rect_cells(center, half_extents, yaw)
		_register(key, center, cells)
	else:
		_unregister(key, center)


func _center_key(center: Vector3) -> String:
	return "%d:%d" % [roundi(center.x * 10.0), roundi(center.z * 10.0)]


func _register(key: String, center: Vector3, cells: PackedInt32Array) -> void:
	_shapes[key] = cells
	var ck: String = _center_key(center)
	if _by_center.has(ck):
		(_by_center[ck] as Array).append(key)
	else:
		_by_center[ck] = [key]
	for idx in cells:
		var n: int = _count[idx]
		_count[idx] = n + 1
		if n == 0:
			_blocked_total += 1
			astar.set_point_solid(_idx_cell(idx), true)
			_comp_dirty = true


@warning_ignore("integer_division")
func _idx_cell(idx: int) -> Vector2i:
	return Vector2i(idx % width, idx / width)


func _unregister(key: String, center: Vector3) -> void:
	var ck: String = _center_key(center)
	var keys: Array = []
	if _shapes.has(key):
		keys.append(key)
	elif _by_center.has(ck):
		keys = (_by_center[ck] as Array).duplicate()
	for k in keys:
		var cells: PackedInt32Array = _shapes.get(k, PackedInt32Array())
		for idx in cells:
			var n: int = _count[idx] - 1
			_count[idx] = maxi(n, 0)
			if n <= 0:
				_blocked_total -= 1
				astar.set_point_solid(_idx_cell(idx), false)
				_comp_dirty = true
		_shapes.erase(k)
		if _by_center.has(ck):
			var arr: Array = _by_center[ck]
			arr.erase(k)
			if arr.is_empty():
				_by_center.erase(ck)


func _circle_cells(center: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var min_c: Vector2i = _raw_cell(center.x - radius, center.z - radius)
	var max_c: Vector2i = _raw_cell(center.x + radius, center.z + radius)
	var r2: float = radius * radius
	var ox: float = bounds.position.x
	var oz: float = bounds.position.y
	for cz in range(maxi(min_c.y, 0), mini(max_c.y, height - 1) + 1):
		var z0: float = oz + cz * cell_size
		var dz: float = _axis_dist(center.z, z0, z0 + cell_size)
		for cx in range(maxi(min_c.x, 0), mini(max_c.x, width - 1) + 1):
			var x0: float = ox + cx * cell_size
			var dx: float = _axis_dist(center.x, x0, x0 + cell_size)
			# Célula sólida se o círculo a sobrepõe de forma relevante (distância ao retângulo da célula).
			if dx * dx + dz * dz < r2:
				out.append(cz * width + cx)
	return out


static func _axis_dist(v: float, lo: float, hi: float) -> float:
	if v < lo:
		return lo - v
	if v > hi:
		return v - hi
	return 0.0


func _rect_cells(center: Vector3, half: Vector2, yaw: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var cs: float = cos(yaw)
	var sn: float = sin(yaw)
	# Caixa envolvente do retângulo rotacionado
	var ex: float = absf(cs) * half.x + absf(sn) * half.y
	var ez: float = absf(sn) * half.x + absf(cs) * half.y
	var min_c: Vector2i = _raw_cell(center.x - ex - cell_size, center.z - ez - cell_size)
	var max_c: Vector2i = _raw_cell(center.x + ex + cell_size, center.z + ez + cell_size)
	# Extensão da célula (quadrada) projetada nos eixos locais do retângulo
	var ext: float = 0.5 * cell_size * (absf(cs) + absf(sn)) * 0.9
	var ox: float = bounds.position.x + cell_size * 0.5
	var oz: float = bounds.position.y + cell_size * 0.5
	for cz in range(maxi(min_c.y, 0), mini(max_c.y, height - 1) + 1):
		var wz: float = oz + cz * cell_size - center.z
		for cx in range(maxi(min_c.x, 0), mini(max_c.x, width - 1) + 1):
			var wx: float = ox + cx * cell_size - center.x
			var lx: float = cs * wx - sn * wz
			var lz: float = sn * wx + cs * wz
			if absf(lx) < half.x + ext and absf(lz) < half.y + ext:
				out.append(cz * width + cx)
	return out


func _raw_cell(x: float, z: float) -> Vector2i:
	return Vector2i(int(floor((x - bounds.position.x) * _inv_cell)), int(floor((z - bounds.position.y) * _inv_cell)))


# ------------------------------------------------------------ consultas

## Caminho suavizado (string-pulling por linha de visão) de `from` até `to`, em pontos do mundo (y=0).
## Se `to` estiver bloqueado, usa a célula livre mais próxima; se inalcançável, vai até a célula alcançável mais
## próxima do destino. Não inclui o ponto de partida; inclui o final. Vazio só se não houver nada a andar.
func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	if width <= 0 or astar == null:
		return out
	var dest: Vector3 = Vector3(to.x, 0.0, to.z)
	dest = clamp_to_bounds(dest, 0.5)
	if is_blocked(dest):
		dest = nearest_free(dest, 20)
		if is_blocked(dest):
			return out
	var src: Vector3 = Vector3(from.x, 0.0, from.z)
	var sc: Vector2i = world_to_cell(src)
	var tc: Vector2i = world_to_cell(dest)
	var start_pos: Vector3 = src
	# Partida dentro de célula sólida (ex.: unidade espremida junto a prédio): usa a célula livre mais próxima.
	if _count[sc.y * width + sc.x] > 0:
		var fs: Vector3 = nearest_free(src, 8)
		if is_blocked(fs):
			return out
		sc = world_to_cell(fs)
		start_pos = fs
	if sc == tc:
		out.append(dest)
		return out
	# Destino em outra região conectada: troca pelo ponto alcançável mais próximo dele (sem A* exaustivo).
	var src_comp: int = _comp_at(sc)
	if src_comp >= 0 and _comp_at(tc) != src_comp:
		var alt: Vector2i = _nearest_in_comp(tc, src_comp, 40)
		if alt.x < 0:
			return out
		tc = alt
		dest = cell_to_world(alt)
		if sc == tc:
			out.append(dest)
			return out
	# Linha reta livre: dispensa o A*.
	if has_line_of_sight(src, dest):
		out.append(dest)
		return out
	var ids: Array[Vector2i] = astar.get_id_path(sc, tc, true)
	if ids.size() < 2:
		# Sem rota: tenta ir à célula alcançável mais próxima (caminho parcial).
		if ids.is_empty():
			return out
		out.append(cell_to_world(ids[ids.size() - 1]))
		return out
	var reached_goal: bool = ids[ids.size() - 1] == tc
	# String pulling: avança o ponto de ancoragem enquanto houver linha de visão.
	var n: int = ids.size()
	var anchor: int = 0
	var a_pos: Vector3 = start_pos
	var i: int = 1
	while i < n:
		var j: int = i
		var best: int = i
		# Procura o ponto mais distante visível a partir da âncora (varredura pra frente com tolerância).
		var misses: int = 0
		while j < n:
			var jp: Vector3 = dest if (j == n - 1 and reached_goal) else cell_to_world(ids[j])
			if _los_cells(a_pos, jp):
				best = j
				misses = 0
			else:
				misses += 1
				if misses >= 6:
					break
			j += 1
		anchor = best
		a_pos = cell_to_world(ids[anchor])
		if anchor == n - 1:
			if reached_goal:
				out.append(dest)
			else:
				out.append(a_pos)
			break
		out.append(a_pos)
		i = anchor + 1
	return out


## Região conectada da célula (-1 se bloqueada/fora da grade). Recalcula os rótulos se algo mudou.
func _comp_at(c: Vector2i) -> int:
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return -1
	if _comp_dirty:
		_rebuild_components()
	return _comp[c.y * width + c.x]


## Rotula as regiões livres por preenchimento (4-vizinhança, igual à conectividade do A* com diagonais só
## sem obstáculos adjacentes).
func _rebuild_components() -> void:
	_comp_dirty = false
	var n: int = width * height
	_comp.resize(n)
	_comp.fill(-1)
	var stack := PackedInt32Array()
	var label: int = 0
	for start in n:
		if _comp[start] != -1 or _count[start] > 0:
			continue
		_comp[start] = label
		stack.append(start)
		while not stack.is_empty():
			var idx: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			var x: int = idx % width
			if x > 0 and _comp[idx - 1] == -1 and _count[idx - 1] == 0:
				_comp[idx - 1] = label
				stack.append(idx - 1)
			if x < width - 1 and _comp[idx + 1] == -1 and _count[idx + 1] == 0:
				_comp[idx + 1] = label
				stack.append(idx + 1)
			if idx >= width and _comp[idx - width] == -1 and _count[idx - width] == 0:
				_comp[idx - width] = label
				stack.append(idx - width)
			if idx + width < n and _comp[idx + width] == -1 and _count[idx + width] == 0:
				_comp[idx + width] = label
				stack.append(idx + width)
		label += 1


## Célula da região `comp` mais próxima de `c` (anéis crescentes até max_r). (-1,-1) se nenhuma.
func _nearest_in_comp(c: Vector2i, comp: int, max_r: int) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_d: int = 1 << 30
	var found_ring: int = -1
	for r in range(1, max_r + 1):
		if found_ring >= 0 and r > found_ring + 1:
			break
		for dz in range(-r, r + 1):
			var step: int = 1 if (dz == -r or dz == r) else 2 * r
			var dx: int = -r
			while dx <= r:
				var cc := Vector2i(c.x + dx, c.y + dz)
				if cc.x >= 0 and cc.y >= 0 and cc.x < width and cc.y < height and _comp[cc.y * width + cc.x] == comp:
					var d: int = dx * dx + dz * dz
					if d < best_d:
						best_d = d
						best = cc
						if found_ring < 0:
							found_ring = r
				dx += step
	return best


## Posição livre mais próxima (busca em espiral até max_radius_cells). Retorna `pos` se já livre.
func nearest_free(pos: Vector3, max_radius_cells: int = 12) -> Vector3:
	if width <= 0:
		return pos
	var p: Vector3 = Vector3(pos.x, 0.0, pos.z)
	if not is_blocked(p):
		return p
	var c: Vector2i = world_to_cell(p)
	var best_d: float = INF
	var best: Vector2i = Vector2i(-1, -1)
	# Anéis de Chebyshev crescentes; depois do 1º achado olha mais 1 anel para refinar a distância euclidiana.
	var found_ring: int = -1
	for r in range(1, max_radius_cells + 1):
		if found_ring >= 0 and r > found_ring + 1:
			break
		for dz in range(-r, r + 1):
			var edge_z: bool = dz == -r or dz == r
			var step: int = 1 if edge_z else 2 * r
			var dx: int = -r
			while dx <= r:
				var cc: Vector2i = Vector2i(c.x + dx, c.y + dz)
				if cc.x >= 0 and cc.y >= 0 and cc.x < width and cc.y < height and _count[cc.y * width + cc.x] == 0:
					var w: Vector3 = cell_to_world(cc)
					var d: float = (w.x - p.x) * (w.x - p.x) + (w.z - p.z) * (w.z - p.z)
					if d < best_d:
						best_d = d
						best = cc
						if found_ring < 0:
							found_ring = r
				dx += step
	if best.x < 0:
		return p
	return cell_to_world(best)


## Linha de visão em grade (DDA com todas as células tocadas): true se nenhuma célula sólida no caminho.
func has_line_of_sight(a: Vector3, b: Vector3) -> bool:
	if width <= 0:
		return true
	return _los_cells(a, b)


func _los_cells(a: Vector3, b: Vector3) -> bool:
	# Coordenadas contínuas em unidades de célula
	var ax: float = (a.x - bounds.position.x) * _inv_cell
	var az: float = (a.z - bounds.position.y) * _inv_cell
	var bx: float = (b.x - bounds.position.x) * _inv_cell
	var bz: float = (b.z - bounds.position.y) * _inv_cell
	var cx: int = int(floor(ax))
	var cz: int = int(floor(az))
	var ex: int = int(floor(bx))
	var ez: int = int(floor(bz))
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return false
	if _count[cz * width + cx] > 0:
		return false
	if cx == ex and cz == ez:
		return true
	var dx: float = bx - ax
	var dz: float = bz - az
	var step_x: int = 1 if dx > 0.0 else -1
	var step_z: int = 1 if dz > 0.0 else -1
	var t_max_x: float = INF
	var t_max_z: float = INF
	var t_dx: float = INF
	var t_dz: float = INF
	if dx != 0.0:
		t_dx = absf(1.0 / dx)
		t_max_x = ((cx + (1 if dx > 0.0 else 0)) - ax) / dx
	if dz != 0.0:
		t_dz = absf(1.0 / dz)
		t_max_z = ((cz + (1 if dz > 0.0 else 0)) - az) / dz
	var guard: int = absi(ex - cx) + absi(ez - cz) + 2
	while guard > 0:
		guard -= 1
		if absf(t_max_x - t_max_z) < 0.000001:
			# Passa exatamente por um canto: confere as duas células vizinhas (evita cortar quinas)
			var nx: int = cx + step_x
			var nz: int = cz + step_z
			if _cell_solid(nx, cz) or _cell_solid(cx, nz):
				return false
			cx = nx
			cz = nz
			t_max_x += t_dx
			t_max_z += t_dz
		elif t_max_x < t_max_z:
			cx += step_x
			t_max_x += t_dx
		else:
			cz += step_z
			t_max_z += t_dz
		if _cell_solid(cx, cz):
			return false
		if cx == ex and cz == ez:
			return true
	return true


func _cell_solid(cx: int, cz: int) -> bool:
	if cx < 0 or cz < 0 or cx >= width or cz >= height:
		return true
	return _count[cz * width + cx] > 0


func clamp_to_bounds(pos: Vector3, margin: float = 1.0) -> Vector3:
	var m: float = minf(margin, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector3(clampf(pos.x, bounds.position.x + m, bounds.end.x - m), pos.y, clampf(pos.z, bounds.position.y + m, bounds.end.y - m))
