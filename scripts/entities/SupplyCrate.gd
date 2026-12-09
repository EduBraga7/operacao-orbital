class_name SupplyCrate
extends Entity
## Caixa de suprimentos no mapa. Qualquer unidade a até Balance.CRATE_PICKUP_RADIUS coleta (o dono da unidade
## recebe Balance.CRATE_VALUE). OWNER: agente world-nav.
## kind = C.Kind.NEUTRAL, targetable = false, selectable = false. Visual: Models.create_crate_visual() com flutuação.
## Ao coletar: player.add_resources, stats.crates += 1, effects.floating_text("+120 S"), Sfx "crate", die().
## Extras visuais: coluna de luz dourada e anel pulsante no chão (para ser lida de longe numa câmera alta).
## Antes de die() marca meta "no_death_fx" = true (a caixa some sem explosão).

const SCAN_INTERVAL := 0.15
const RING_SHADER := "res://assets/materials/terrain_ring.gdshader"
const GLOW_COLOR := Color(1.0, 0.82, 0.3)

var reward: Dictionary = {"sup": 120, "ene": 30}

var _scan_t: float = 0.0
var _time: float = 0.0
var _phase: float = 0.0
var _beam: MeshInstance3D = null
var _area_ring: MeshInstance3D = null


func setup_crate(p_game: Game, pos: Vector3, p_reward: Dictionary) -> void:
	reward = p_reward.duplicate()
	var d: Dictionary = {"name": "Caixa de Suprimentos", "id": "supply_crate"}
	init_entity(p_game, C.NEUTRAL, "supply_crate", d, C.Kind.NEUTRAL, C.UClass.INFANTRY)
	display_name = "Caixa de Suprimentos"
	targetable = false
	selectable = false
	radius = 1.2
	height = 1.5
	vision = 0.0
	hp = 1.0
	max_hp = 1.0
	position = Vector3(pos.x, 0.0, pos.z)
	set_meta("no_death_fx", true)
	_phase = float(get_instance_id() % 628) * 0.01
	_scan_t = float(get_instance_id() % 15) * 0.01
	model = Models.create_crate_visual()
	if model != null:
		add_child(model)
	_build_glow()


func _build_glow() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.9
	cyl.height = 11.0
	cyl.radial_segments = 12
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(GLOW_COLOR.r, GLOW_COLOR.g, GLOW_COLOR.b, 0.16)
	bm.disable_receive_shadows = true
	cyl.material = bm
	_beam = MeshInstance3D.new()
	_beam.name = "Beam"
	_beam.mesh = cyl
	_beam.position = Vector3(0.0, 5.5, 0.0)
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	var pm := PlaneMesh.new()
	pm.size = Vector2(7.0, 7.0)
	_area_ring = MeshInstance3D.new()
	_area_ring.name = "PickupRing"
	_area_ring.mesh = pm
	_area_ring.position = Vector3(0.0, 0.07, 0.0)
	_area_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rm := ShaderMaterial.new()
	rm.shader = load(RING_SHADER)
	rm.set_shader_parameter("base_color", GLOW_COLOR)
	rm.set_shader_parameter("radius_frac", 0.86)
	rm.set_shader_parameter("ring_width", 0.05)
	rm.set_shader_parameter("fill_alpha", 0.10)
	rm.set_shader_parameter("ring_alpha", 0.7)
	rm.set_shader_parameter("pulse_speed", 3.0)
	_area_ring.material_override = rm
	add_child(_area_ring)


## Flutuação/giro do visual (apenas estético; não depende de renderização).
func _process(delta: float) -> void:
	if not alive or not visible or model == null:
		return
	_time += delta
	model.position.y = 0.55 + sin(_time * 2.2 + _phase) * 0.18
	model.rotation.y += delta * 1.1


func tick(delta: float) -> void:
	super.tick(delta)
	if not alive or game == null:
		return
	_scan_t -= delta
	if _scan_t > 0.0:
		return
	_scan_t = SCAN_INTERVAL
	var best: Unit = null
	var best_d: float = INF
	var found: Array[Entity] = game.query_radius(global_position, Balance.CRATE_PICKUP_RADIUS)
	for e in found:
		if not (e is Unit):
			continue
		var u: Unit = e
		if not u.alive or u.owner_id < 0:
			continue
		var pl: PlayerState = game.get_player(u.owner_id)
		if pl == null or pl.team == C.HORDE_TEAM or not pl.alive:
			continue
		var dd: float = C.dist2d_sq(u.global_position, global_position)
		if dd < best_d:
			best_d = dd
			best = u
	if best != null:
		_collect(best)


func _collect(u: Unit) -> void:
	var pl: PlayerState = game.get_player(u.owner_id)
	if pl == null:
		return
	var sup: int = int(reward.get("sup", 0))
	var ene: int = int(reward.get("ene", 0))
	pl.add_resources(float(sup), float(ene))
	pl.stats["crates"] = int(pl.stats.get("crates", 0)) + 1
	var txt: String = "+%d S" % sup if ene <= 0 else "+%d S +%d E" % [sup, ene]
	if game.effects != null:
		game.effects.floating_text(global_position + Vector3(0.0, 2.5, 0.0), txt, Color(1.0, 0.9, 0.4))
	Sfx.play("crate", global_position)
	if not pl.is_ai:
		game.notify(pl.id, "Caixa de suprimentos coletada: %s" % txt, "good", global_position)
	die(u)
