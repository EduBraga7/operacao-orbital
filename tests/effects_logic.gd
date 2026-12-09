extends Node
## Teste de lógica do módulo effects (agente effects): dano exatamente uma vez no impacto para cada tipo de arma,
## splash, alvo morto em voo, atacante liberado, callbacks de launch/drop_pod, limite de projéteis e
## chamadas de todos os efeitos públicos sem erro (headless ou com janela).
## Executar: godot --headless --path . --quit-after 600 res://tests/effects_logic.tscn

const DT := 1.0 / 60.0

var game: FakeGame = null
var fx: Effects = null
var failures: int = 0
var checks: int = 0


## Game mínimo: sem cena, sem fog, sem física própria; só o que o Effects/CombatRules consultam.
class FakeGame extends Game:
	var ents: Array = []
	var died_log: Array = []

	func _ready() -> void:
		pass

	func _exit_tree() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass

	func get_local_player() -> PlayerState:
		return null

	func are_enemies(pid_a: int, pid_b: int) -> bool:
		return pid_a >= 0 and pid_b >= 0 and pid_a != pid_b

	func query_radius(pos: Vector3, radius: float) -> Array[Entity]:
		var out: Array[Entity] = []
		for e in ents:
			if is_instance_valid(e) and e.alive and C.dist2d(e.global_position, pos) <= radius + e.radius:
				out.append(e)
		return out

	func on_entity_damaged(_e: Entity, _attacker: Entity, _amount: float) -> void:
		pass

	func on_entity_died(e: Entity, _killer: Entity) -> void:
		died_log.append(e)
		ents.erase(e)


func _ready() -> void:
	game = FakeGame.new()
	add_child(game)
	fx = Effects.new()
	game.add_child(fx)
	fx.setup(game)
	fx.set_physics_process(false)
	fx.set_process(false)
	_run()
	print("EFFECTS_LOGIC: %d verificações, %d falhas" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func _ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		printerr("FALHOU: ", msg)


func _mk(pid: int, pos: Vector3, hp: float = 100000.0, ucls: int = C.UClass.VEHICLE, rad: float = 1.0, kind: int = C.Kind.UNIT) -> Entity:
	var e := Entity.new()
	e.game = game
	e.owner_id = pid
	e.team = pid
	e.uclass = ucls
	e.kind = kind
	e.max_hp = hp
	e.hp = hp
	e.radius = rad
	e.height = 2.0
	e.is_air = ucls == C.UClass.AIRCRAFT
	game.add_child(e)
	e.global_position = pos
	game.ents.append(e)
	return e


func _step(seconds: float) -> void:
	var n := int(seconds / DT)
	for i in n:
		fx._physics_process(DT)
		fx._process(DT)


func _hp_lost(e: Entity) -> float:
	return e.max_hp - e.hp


func _run() -> void:
	# --- 1. cada tipo de arma: dano aplicado exatamente uma vez (atacante classe "estrutura": sem RPS)
	var kinds := ["bullet", "laser", "beam", "flame", "melee", "plasma", "rocket", "missile", "shell", "artillery"]
	for k in kinds:
		var atk := _mk(0, Vector3(0, 0, 0), 1000.0, C.UClass.BUILDING, 1.0, C.Kind.TURRET)
		var tgt := _mk(1, Vector3(30, 0, 0))
		var w := {"damage": 100.0, "projectile": k, "range": 40.0, "cooldown": 1.0, "proj_speed": 30.0}
		fx.fire(atk, tgt, w, 100.0)
		var instant: bool = not (k in ["plasma", "rocket", "missile", "shell", "artillery"])
		if instant:
			_ok(absf(_hp_lost(tgt) - 100.0) < 0.01, "%s: dano imediato = 100 (%.2f)" % [k, _hp_lost(tgt)])
		else:
			_ok(_hp_lost(tgt) == 0.0, "%s: sem dano antes do impacto" % k)
			_ok(fx.debug_stats()["projectiles"] == 1, "%s: projétil em voo" % k)
		_step(6.0)
		_ok(absf(_hp_lost(tgt) - 100.0) < 0.01, "%s: dano total exatamente 100 (%.2f)" % [k, _hp_lost(tgt)])
		_ok(fx.debug_stats()["projectiles"] == 0, "%s: projétil removido" % k)
		_clear_all()

	# --- 2. splash: vizinho recebe 0.75*falloff uma vez; distante nada; atacante aliado nada
	var atk2 := _mk(0, Vector3(0, 0, 0), 1000.0, C.UClass.BUILDING, 1.0, C.Kind.TURRET)
	var main := _mk(1, Vector3(40, 0, 0))
	var near := _mk(1, Vector3(43, 0, 0))
	var far := _mk(1, Vector3(60, 0, 0))
	var ally := _mk(0, Vector3(41, 0, 2))
	fx.fire(atk2, main, {"damage": 100.0, "projectile": "artillery", "splash": 6.0, "proj_speed": 30.0}, 100.0)
	_step(8.0)
	_ok(absf(_hp_lost(main) - 100.0) < 0.01, "artilharia: alvo direto 100 (%.2f)" % _hp_lost(main))
	var nl := _hp_lost(near)
	_ok(nl > 50.0 and nl < 76.0, "artilharia: splash no vizinho entre 50 e 75 (%.2f)" % nl)
	_ok(_hp_lost(far) == 0.0, "artilharia: sem dano fora do raio")
	_ok(_hp_lost(ally) == 0.0, "artilharia: sem dano em aliado")
	_clear_all()

	# --- 3. alvo morre em voo: impacto na última posição, splash ainda aplicado, alvo não é atingido
	var atk3 := _mk(0, Vector3(0, 0, 0), 1000.0, C.UClass.BUILDING, 1.0, C.Kind.TURRET)
	var t3 := _mk(1, Vector3(30, 0, 0), 500.0)
	var n3 := _mk(1, Vector3(31, 0, 1))
	fx.fire(atk3, t3, {"damage": 100.0, "projectile": "rocket", "splash": 5.0, "proj_speed": 20.0}, 100.0)
	_step(0.3)
	t3.die()
	_ok(not t3.alive, "alvo morto")
	_step(5.0)
	_ok(_hp_lost(n3) > 40.0, "alvo morto em voo: splash ainda aplicado (%.2f)" % _hp_lost(n3))
	_ok(fx.debug_stats()["projectiles"] == 0, "alvo morto em voo: projétil encerrado")
	_clear_all()

	# --- 4. atacante liberado antes do impacto
	var atk4 := _mk(0, Vector3(0, 0, 0), 1000.0, C.UClass.BUILDING, 1.0, C.Kind.TURRET)
	var t4 := _mk(1, Vector3(25, 0, 0))
	fx.fire(atk4, t4, {"damage": 80.0, "projectile": "plasma", "proj_speed": 20.0}, 80.0)
	game.ents.erase(atk4)
	atk4.free()
	_step(4.0)
	_ok(absf(_hp_lost(t4) - 80.0) < 0.01, "atacante liberado: dano aplicado uma vez (%.2f)" % _hp_lost(t4))
	_clear_all()

	# --- 5. launch(): callback exatamente uma vez, só na chegada
	for k in ["rocket", "plasma", "shell", "artillery", "grenade", "bomb", "pod"]:
		var counter := [0]
		var got := [Vector3.INF]
		var cb := func(p: Vector3) -> void:
			counter[0] += 1
			got[0] = p
		var from := Vector3(0, 8, 0) if k == "bomb" else Vector3(0, 1, 0)
		var dest := Vector3(20, 0, 5)
		fx.launch(from, dest, k, 20.0, cb)
		_ok(counter[0] == 0, "launch %s: não chama antes" % k)
		_step(8.0)
		_ok(counter[0] == 1, "launch %s: callback exatamente 1x (%d)" % [k, counter[0]])
		if k != "pod":
			_ok(C.dist2d(got[0], dest) < 1.0, "launch %s: posição de impacto próxima ao destino" % k)
		_clear_all()

	# launch com alvo guiado que se move
	var mv := _mk(1, Vector3(30, 0, 0))
	var cnt := [0]
	fx.launch(Vector3(0, 1, 0), mv.global_position, "rocket", 25.0, func(_p: Vector3) -> void: cnt[0] += 1, mv)
	for i in 60:
		mv.global_position += Vector3(0.0, 0.0, 0.1)
		fx._physics_process(DT)
	_step(5.0)
	_ok(cnt[0] == 1, "launch guiado: 1 callback (%d)" % cnt[0])
	_clear_all()

	# --- 6. drop_pod: on_land exatamente uma vez, no tempo certo
	var pc := [0]
	fx.drop_pod(Vector3(10, 0, 10), 1.0, Color.WHITE, func() -> void: pc[0] += 1)
	_step(0.9)
	_ok(pc[0] == 0, "drop_pod: não pousa antes do delay")
	_step(0.3)
	_ok(pc[0] == 1, "drop_pod: pousou 1x")
	_step(3.0)
	_ok(pc[0] == 1, "drop_pod: não repete")
	fx.drop_pod(Vector3(10, 0, 10), 0.0, Color.WHITE)
	_step(0.2)
	_clear_all()

	# --- 7. limite de projéteis: nenhum dano é perdido
	var big_t := _mk(1, Vector3(30, 0, 0), 1.0e9)
	var big_a := _mk(0, Vector3(0, 0, 0), 1000.0, C.UClass.BUILDING, 1.0, C.Kind.TURRET)
	for i in 500:
		fx.fire(big_a, big_t, {"damage": 10.0, "projectile": "plasma", "proj_speed": 25.0}, 10.0)
	_ok(fx.debug_stats()["projectiles"] <= Effects.MAX_PROJ, "limite de projéteis respeitado")
	_step(6.0)
	_ok(absf(_hp_lost(big_t) - 5000.0) < 0.5, "500 projéteis: dano total 5000 (%.1f)" % _hp_lost(big_t))
	_clear_all()

	# --- 8. zona: retorna nó válido e some sozinho
	var z := fx.zone(Vector3(5, 0, 5), 6.0, Color(0.3, 1.0, 0.5), 1.0)
	_ok(z != null and is_instance_valid(z), "zone retorna nó")
	z.global_position = Vector3(8, 0, 8)
	_step(0.5)
	_ok(is_instance_valid(z), "zone viva em 0.5s")
	_step(1.5)
	_ok(not is_instance_valid(z) or z.is_queued_for_deletion(), "zone removida após duração")
	var z2 := fx.zone(Vector3.ZERO, 3.0, Color.RED, 100.0)
	z2.queue_free()
	_step(0.2)
	_ok(true, "zone liberada pelo chamador sem erro")

	# --- 9. todos os efeitos públicos sem erro
	var c := Color(0.4, 0.8, 1.0)
	fx.explosion(Vector3(3, 0, 3), 1.5, c)
	fx.shockwave(Vector3(3, 0, 3), 8.0, c, 0.5)
	fx.beam(Vector3(0, 1, 0), Vector3(10, 1, 0), c, 0.2, 0.3)
	fx.tracer(Vector3(0, 1, 0), Vector3(10, 1, 0), c)
	fx.muzzle_flash(Vector3(0, 1, 0), c)
	fx.hit_spark(Vector3(0, 1, 0), c, true)
	fx.hit_spark(Vector3(0, 1, 0), c, false)
	fx.orbital_strike(Vector3(5, 0, 5), 8.0, 1.0, c)
	fx.floating_text(Vector3(1, 2, 1), "+120 S", c)
	fx.order_marker(Vector3(2, 0, 2), true)
	fx.order_marker(Vector3(2, 0, 2), false)
	fx.cone(Vector3(0, 1, 0), Vector3(1, 0, 0), 9.0, 40.0, c, 0.3)
	fx.teleport_flash(Vector3(1, 0, 1), c)
	_step(3.0)
	_ok(true, "efeitos públicos executados")
	for ucls in [C.UClass.INFANTRY, C.UClass.VEHICLE, C.UClass.AIRCRAFT, C.UClass.BUILDING]:
		var d := _mk(0, Vector3(0, 0, 0), 10.0, ucls, 2.0, C.Kind.HUB if ucls == C.UClass.BUILDING else C.Kind.UNIT)
		fx.death_effect(d)
	_step(2.0)
	_clear_all()
	_step(1.0 if _is_headless() else 35.0) # manchas de queimado duram ~28 s
	var st: Dictionary = fx.debug_stats()
	_ok(st["fx"] == 0 and st["projectiles"] == 0, "tudo limpo ao final (%s)" % str(st))


func _clear_all() -> void:
	for e in game.ents.duplicate():
		if is_instance_valid(e):
			game.ents.erase(e)
			e.free()
	game.ents.clear()
	_step(5.0)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"
