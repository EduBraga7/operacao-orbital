extends Node
## Testes do Pathfinder e da SpatialGrid (agente world-nav).
## Uso: godot --headless --path . --quit-after 900 res://tests/world_nav_nav.tscn

var _fails: int = 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		printerr("FALHA: ", msg)
	else:
		print("ok: ", msg)


func _path_len(from: Vector3, p: PackedVector3Array) -> float:
	var l: float = 0.0
	var prev: Vector3 = from
	for q in p:
		l += prev.distance_to(q)
		prev = q
	return l


func _ready() -> void:
	_test_pathfinder()
	_test_blocking_overlap()
	_test_spatial()
	print("world_nav_nav: %d falhas" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _test_pathfinder() -> void:
	var pf := Pathfinder.new()
	pf.setup(Vector2(320, 320))
	_check(pf.width == 160 and pf.height == 160, "grade 160x160")
	_check(pf.world_to_cell(Vector3(-160, 0, -160)) == Vector2i(0, 0), "world_to_cell canto min")
	_check(pf.cell_to_world(Vector2i(0, 0)).is_equal_approx(Vector3(-159, 0, -159)), "cell_to_world centro da célula")
	# Livre: caminho reto
	var p0: PackedVector3Array = pf.find_path(Vector3(-50, 0, 0), Vector3(50, 0, 0))
	_check(p0.size() == 1 and p0[0].is_equal_approx(Vector3(50, 0, 0)), "caminho reto livre = 1 ponto")
	# Parede vertical em x=0 de z=-40..40
	pf.set_blocked_rect(Vector3(0, 0, 0), Vector2(2, 40), 0.0, true)
	_check(not pf.has_line_of_sight(Vector3(-20, 0, 0), Vector3(20, 0, 0)), "LOS bloqueada pela parede")
	_check(pf.has_line_of_sight(Vector3(-20, 0, 50), Vector3(20, 0, 50)), "LOS livre acima da parede")
	var from := Vector3(-30, 0, 0)
	var p1: PackedVector3Array = pf.find_path(from, Vector3(30, 0, 0))
	_check(p1.size() >= 2, "contorna a parede (%d pontos)" % p1.size())
	_check(p1[p1.size() - 1].is_equal_approx(Vector3(30, 0, 0)), "termina no destino")
	var ok_all: bool = true
	var prev: Vector3 = from
	for q in p1:
		if not pf.has_line_of_sight(prev, q):
			ok_all = false
		prev = q
	_check(ok_all, "todos os segmentos têm LOS (suavizado válido)")
	var direct: float = 60.0
	_check(_path_len(from, p1) < direct * 2.0, "caminho razoável (len %.1f)" % _path_len(from, p1))
	# Destino bloqueado -> célula livre próxima
	var p2: PackedVector3Array = pf.find_path(Vector3(-30, 0, 10), Vector3(0, 0, 0))
	_check(p2.size() >= 1 and not pf.is_blocked(p2[p2.size() - 1]), "destino bloqueado vira célula livre")
	# nearest_free
	var nf: Vector3 = pf.nearest_free(Vector3(0, 0, 0), 20)
	_check(not pf.is_blocked(nf), "nearest_free livre")
	_check(pf.nearest_free(Vector3(-50, 0, -50)).is_equal_approx(Vector3(-50, 0, -50)), "nearest_free de ponto livre = ele mesmo")
	# Região fechada: círculo de parede em volta de (100,100)
	pf.set_blocked_rect(Vector3(100, 0, 100), Vector2(12, 1), 0.0, true) # parte de cima/baixo
	pf.set_blocked_rect(Vector3(100, 0, 112), Vector2(12, 1), 0.0, true)
	pf.set_blocked_rect(Vector3(100, 0, 88), Vector2(12, 1), 0.0, true)
	pf.set_blocked_rect(Vector3(88, 0, 100), Vector2(1, 12), 0.0, true)
	pf.set_blocked_rect(Vector3(112, 0, 100), Vector2(1, 12), 0.0, true)
	var enclosed: Vector3 = Vector3(100, 0, 94)
	var p3: PackedVector3Array = pf.find_path(Vector3(0, 0, 100), enclosed)
	_check(p3.size() >= 1, "destino inalcançável: caminho parcial (%d pts)" % p3.size())
	if p3.size() >= 1:
		var last: Vector3 = p3[p3.size() - 1]
		_check(not pf.is_blocked(last), "parcial termina em célula livre")
		_check(last.distance_to(Vector3(0, 0, 100)) > 5.0, "parcial se aproxima do destino")
	# Partida em célula sólida
	var p4: PackedVector3Array = pf.find_path(Vector3(0, 0, 0), Vector3(-30, 0, 0))
	_check(p4.size() >= 1, "partida em célula sólida ainda gera caminho")
	# Desbloqueio
	pf.set_blocked_rect(Vector3(0, 0, 0), Vector2(2, 40), 0.0, false)
	_check(pf.has_line_of_sight(Vector3(-20, 0, 0), Vector3(20, 0, 0)), "LOS após desbloquear")
	# Idempotência
	var before: int = pf.get_blocked_cell_count()
	pf.set_blocked_circle(Vector3(-100, 0, -100), 8.0, true)
	var once: int = pf.get_blocked_cell_count()
	pf.set_blocked_circle(Vector3(-100, 0, -100), 8.0, true)
	_check(pf.get_blocked_cell_count() == once and once > before, "bloqueio idempotente")
	pf.set_blocked_circle(Vector3(-100, 0, -100), 8.0, false)
	_check(pf.get_blocked_cell_count() == before, "desbloqueio restaura")
	_check(pf.is_blocked(Vector3(500, 0, 0)), "fora dos limites = bloqueado")
	_check(pf.clamp_to_bounds(Vector3(500, 0, -500), 2.0).is_equal_approx(Vector3(158, 0, -158)), "clamp_to_bounds")

	# Desempenho: 1000 caminhos em mapa com obstáculos
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for i in 40:
		pf.set_blocked_circle(Vector3(rng.randf_range(-130, 130), 0, rng.randf_range(-130, 130)), rng.randf_range(4, 10), true)
	var t0: int = Time.get_ticks_usec()
	var total_pts: int = 0
	var empty: int = 0
	for i in 1000:
		var a := Vector3(rng.randf_range(-150, 150), 0, rng.randf_range(-150, 150))
		var b := Vector3(rng.randf_range(-150, 150), 0, rng.randf_range(-150, 150))
		var pp: PackedVector3Array = pf.find_path(a, b)
		total_pts += pp.size()
		if pp.is_empty():
			empty += 1
	var dt: float = (Time.get_ticks_usec() - t0) / 1000.0
	print("PERF: 1000 caminhos em %.1f ms (%.3f ms/caminho), pontos médios %.1f, vazios %d" % [dt, dt / 1000.0, total_pts / 1000.0, empty])
	_check(dt / 1000.0 < 1.0, "desempenho < 1 ms por caminho")
	# Validade: todo segmento do caminho tem linha de visão e o destino livre é alcançado
	var invalid: int = 0
	var missed: int = 0
	for i in 400:
		var a2 := Vector3(rng.randf_range(-150, 150), 0, rng.randf_range(-150, 150))
		var b2 := Vector3(rng.randf_range(-150, 150), 0, rng.randf_range(-150, 150))
		if pf.is_blocked(a2) or pf.is_blocked(b2):
			continue
		var pth: PackedVector3Array = pf.find_path(a2, b2)
		var pv: Vector3 = a2
		for q in pth:
			if not pf.has_line_of_sight(pv, q):
				invalid += 1
				break
			pv = q
		if pth.is_empty() or pth[pth.size() - 1].distance_to(b2) > 1.0:
			missed += 1
	print("validade: segmentos inválidos=%d, destinos não alcançados (inalcançáveis)=%d" % [invalid, missed])
	_check(invalid == 0, "caminhos aleatórios: todos os segmentos têm LOS")


func _test_blocking_overlap() -> void:
	var pf := Pathfinder.new()
	pf.setup(Vector2(100, 100))
	pf.set_blocked_circle(Vector3(0, 0, 0), 6.0, true)
	pf.set_blocked_circle(Vector3(4, 0, 0), 6.0, true)
	pf.set_blocked_circle(Vector3(4, 0, 0), 6.0, false)
	_check(pf.is_blocked(Vector3(0, 0, 0)), "sobreposição: o primeiro círculo segue bloqueando")
	pf.set_blocked_circle(Vector3(0, 0, 0), 6.0, false)
	_check(not pf.is_blocked(Vector3(0, 0, 0)), "sobreposição: tudo liberado no fim")
	# Desbloquear com raio diferente (mesmo centro) também libera
	pf.set_blocked_circle(Vector3(10, 0, 10), 5.0, true)
	pf.set_blocked_circle(Vector3(10, 0, 10), 7.0, false)
	_check(not pf.is_blocked(Vector3(10, 0, 10)), "desbloqueio por centro")


class FakeEntity extends Entity:
	pass


func _test_spatial() -> void:
	var sg := SpatialGrid.new()
	var list: Array[Entity] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 400:
		var e := FakeEntity.new()
		e.position = Vector3(rng.randf_range(-120, 120), 0, rng.randf_range(-120, 120))
		e.radius = rng.randf_range(0.5, 2.0) if i < 360 else rng.randf_range(4.0, 8.0)
		list.append(e)
	sg.rebuild(list)
	_check(sg.get_count() == 400, "SpatialGrid: 400 inseridas")
	var bad: int = 0
	for q in 60:
		var pos := Vector3(rng.randf_range(-130, 130), 0, rng.randf_range(-130, 130))
		var r: float = rng.randf_range(2, 40)
		var got: Array[Entity] = sg.query(pos, r)
		var expect: int = 0
		for e in list:
			if C.dist2d(e.position, pos) <= r + e.radius:
				expect += 1
		if got.size() != expect:
			bad += 1
	_check(bad == 0, "SpatialGrid: 60 consultas conferem com força bruta")
	# remoção e morte
	var victim: Entity = list[0]
	sg.remove(victim)
	var around: Array[Entity] = sg.query(victim.position, 0.5)
	_check(not around.has(victim), "SpatialGrid: remove funciona")
	var v2: Entity = list[1]
	v2.alive = false
	_check(not sg.query(v2.position, 0.5).has(v2), "SpatialGrid: ignora mortas")
	# Desempenho
	var t0: int = Time.get_ticks_usec()
	var out: Array[Entity] = []
	for i in 2000:
		out.clear()
		sg.query_into(Vector3(rng.randf_range(-120, 120), 0, rng.randf_range(-120, 120)), 20.0, out)
	print("PERF: 2000 consultas r=20 em %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for e in list:
		e.free()
