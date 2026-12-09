class_name SpatialGrid
extends RefCounted
## Hash espacial 2D (XZ) para consultas por raio. Reconstruído no início de cada frame de física pelo Game;
## entidades registradas no meio do frame são inseridas imediatamente.
## OWNER: agente world-nav.
##
## Usa `e.position` (as raízes de entidades do Game ficam na origem, sem transformação): bem mais barato que global_position.
##
## Duas camadas: entidades "pequenas" (unidades, raio < BIG_RADIUS) e "grandes" (prédios/bases, estáticas).
## Cada camada guarda a entidade na célula do seu CENTRO; a consulta alarga a janela de células pelo maior
## raio da camada, então a precisão é exata para o frame em que a grade foi montada (unidades que andam no meio
## do frame ficam defasadas em < 1 frame, coberto por SLACK).
## Baixa alocação: arrays de célula são reaproveitados entre frames.

const BIG_RADIUS := 3.2
const SLACK := 1.5

var cell: float = 12.0

## chave de célula -> Array (de Entity; guarda como Array não tipado p/ tolerar instâncias já liberadas)
var _small: Dictionary = {}
var _big: Dictionary = {}
var _small_used: Array = []
var _big_used: Array = []
var _max_small: float = 1.0
var _max_big: float = 1.0
var _inv: float = 1.0 / 12.0
var _count: int = 0


func _init() -> void:
	_inv = 1.0 / cell


static func _key(cx: int, cz: int) -> int:
	return ((cx + 2048) << 12) | (cz + 2048)


func clear() -> void:
	for k in _small_used:
		(_small[k] as Array).clear()
	for k in _big_used:
		(_big[k] as Array).clear()
	_small_used.clear()
	_big_used.clear()
	_max_small = 1.0
	_max_big = 1.0
	_count = 0


func rebuild(list: Array[Entity]) -> void:
	_inv = 1.0 / cell
	clear()
	for e in list:
		if is_instance_valid(e) and e.alive:
			insert(e)


func insert(e: Entity) -> void:
	if e == null or not is_instance_valid(e):
		return
	_inv = 1.0 / cell
	var p: Vector3 = e.position
	var cx: int = int(floor(p.x * _inv))
	var cz: int = int(floor(p.z * _inv))
	var k: int = _key(cx, cz)
	_count += 1
	if e.radius >= BIG_RADIUS:
		_max_big = maxf(_max_big, e.radius)
		var arr: Array = _big.get(k, [])
		if arr.is_empty():
			if not _big.has(k):
				_big[k] = arr
			_big_used.append(k)
		arr.append(e)
	else:
		_max_small = maxf(_max_small, e.radius)
		var arr2: Array = _small.get(k, [])
		if arr2.is_empty():
			if not _small.has(k):
				_small[k] = arr2
			_small_used.append(k)
		arr2.append(e)


func remove(e: Entity) -> void:
	if e == null or not is_instance_valid(e):
		return
	var p: Vector3 = e.position
	var cx: int = int(floor(p.x * _inv))
	var cz: int = int(floor(p.z * _inv))
	var table: Dictionary = _big if e.radius >= BIG_RADIUS else _small
	# Procura na célula atual e vizinhas (a entidade pode ter andado desde a inserção).
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var arr = table.get(_key(cx + dx, cz + dz), null)
			if arr != null:
				var i: int = (arr as Array).find(e)
				if i >= 0:
					(arr as Array).remove_at(i)
					_count -= 1
					return


## Entidades com distância 2D até pos <= radius + e.radius (filtra mortas/inválidas).
func query(pos: Vector3, radius: float) -> Array[Entity]:
	var out: Array[Entity] = []
	query_into(pos, radius, out)
	return out


## Versão sem alocação: acrescenta os resultados em `out` (o chamador reaproveita/limpa o array).
func query_into(pos: Vector3, radius: float, out: Array[Entity]) -> void:
	_scan(_small, pos, radius, _max_small + SLACK, out)
	if not _big_used.is_empty():
		_scan(_big, pos, radius, _max_big + SLACK, out)


## Quantidade de entidades inseridas (diagnóstico).
func get_count() -> int:
	return _count


func _scan(table: Dictionary, pos: Vector3, radius: float, margin: float, out: Array[Entity]) -> void:
	if table.is_empty():
		return
	var reach: float = radius + margin
	var x0: int = int(floor((pos.x - reach) * _inv))
	var x1: int = int(floor((pos.x + reach) * _inv))
	var z0: int = int(floor((pos.z - reach) * _inv))
	var z1: int = int(floor((pos.z + reach) * _inv))
	for cz in range(z0, z1 + 1):
		for cx in range(x0, x1 + 1):
			var arr = table.get(_key(cx, cz), null)
			if arr == null:
				continue
			for o in (arr as Array):
				if not is_instance_valid(o):
					continue
				var e: Entity = o
				if not e.alive:
					continue
				var p: Vector3 = e.position
				var dx: float = p.x - pos.x
				var dz: float = p.z - pos.z
				var rr: float = radius + e.radius
				if dx * dx + dz * dz <= rr * rr:
					out.append(e)
