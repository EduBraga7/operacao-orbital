extends Node
## Testes da grade da névoa (sem Game): carimbos, consultas, exploração persistente, expiração de reveal, minimapa.
## Rodar: godot --headless --path . --quit-after 600 res://tests/fog_minimap_grid.tscn

var _fails: int = 0
var _checks: int = 0


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _ready() -> void:
	var fog := FogOfWar.new()
	add_child(fog)
	fog.setup(null, Vector2(200, 160), true)
	_ok(fog.width == 50 and fog.height == 40, "dimensões da grade (%d x %d)" % [fog.width, fog.height])
	var p := Vector3(-60, 0, 20)
	_ok(not fog.is_visible_to_team(0, p), "começa não visível")
	_ok(not fog.is_explored_by_team(0, p), "começa não explorado")
	fog.stamp_vision(0, p, 20.0)
	_ok(fog.is_visible_to_team(0, p), "centro visível após carimbo")
	_ok(fog.is_visible_to_team(0, p + Vector3(16, 0, 0)), "dentro do raio visível")
	_ok(not fog.is_visible_to_team(0, p + Vector3(28, 0, 0)), "fora do raio não visível")
	_ok(not fog.is_visible_to_team(1, p), "outra equipe não vê")
	_ok(fog.get_visible_cell_count(0) > 60, "contagem de células (%d)" % fog.get_visible_cell_count(0))
	# bordas do mapa não estouram
	fog.stamp_vision(0, Vector3(-99, 0, -79), 30.0)
	fog.stamp_vision(0, Vector3(500, 0, 500), 10.0)
	_ok(fog.is_visible_to_team(0, Vector3(-95, 0, -75)), "carimbo no canto")
	# tick sem fontes: visível zera, explorado persiste
	fog.tick(0.3)
	_ok(not fog.is_visible_to_team(0, p), "visibilidade zera sem fontes")
	_ok(fog.is_explored_by_team(0, p), "explorado persiste")
	_ok(fog.is_explored_by_team(0, p + Vector3(12, 0, 0)), "explorado persiste (raio)")
	# reveal com expiração
	var q := Vector3(50, 0, 40)
	fog.reveal(1, q, 16.0, 2.0)
	_ok(fog.is_visible_to_team(1, q), "reveal visível imediatamente")
	fog.tick(0.25)
	_ok(fog.is_visible_to_team(1, q), "reveal continua após tick")
	fog.tick(1.0)
	_ok(fog.is_visible_to_team(1, q), "reveal continua a 1.25 s")
	fog.tick(1.0)
	_ok(not fog.is_visible_to_team(1, q), "reveal expira")
	_ok(fog.is_explored_by_team(1, q), "reveal deixa explorado")
	# desativada: tudo visível
	fog.enabled = false
	_ok(fog.is_visible_to_team(2, Vector3(0, 0, 0)), "desativada: tudo visível")
	_ok(fog.is_explored_by_team(2, Vector3(0, 0, 0)), "desativada: tudo explorado")
	fog.enabled = true
	_ok(fog.is_visible_to_team(-1, Vector3.ZERO), "equipe -1: tudo visível")
	_ok(fog.get_local_fog_image() == null, "sem equipe local: sem imagem")
	# desempenho do recálculo (sem entidades) e do carimbo
	var t0 := Time.get_ticks_usec()
	for i in 200:
		fog.stamp_vision(0, Vector3(randf_range(-90, 90), 0, randf_range(-70, 70)), 24.0)
	var us := Time.get_ticks_usec() - t0
	print("fog_minimap_grid: 200 carimbos r=24 em %d us" % us)
	_ok(us < 200000, "carimbo rápido")

	# minimapa: conversões (sem Game)
	var mm := Minimap.new()
	mm.custom_minimum_size = Vector2(230, 230)
	mm.size = Vector2(230, 230)
	add_child(mm)
	await get_tree().process_frame
	var w := Vector3(30, 0, -20)
	var back := mm.minimap_to_world(mm.world_to_minimap(w))
	_ok(back.distance_to(w) < 0.01, "ida e volta mundo<->minimapa")
	fog.queue_free()
	mm.queue_free()
	print("fog_minimap_grid: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)
