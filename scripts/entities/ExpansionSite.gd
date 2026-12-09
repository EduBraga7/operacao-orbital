class_name ExpansionSite
extends Entity
## Local de expansão onde qualquer jogador pode erguer uma nova base (Commands.build_expansion).
## OWNER: agente world-nav.
## kind = C.Kind.NEUTRAL, targetable = false, selectable = true (clicar abre menu "Construir Base").
## Visual: Models.create_expansion_pad_visual(); escondido enquanto `hub` existe.
## Enquanto livre mostra um anel tracejado pulsante (área da base); ocupado: sem visual e selectable = false.

const RING_SHADER := "res://assets/materials/terrain_ring.gdshader"
const RING_RADIUS := 9.5

var site_index: int = 0
var hub: BaseHub = null
var facing: float = 0.0

var _area_ring: MeshInstance3D = null
var _shown_free: bool = true


func setup_site(p_game: Game, p_index: int, pos: Vector3, p_facing: float) -> void:
	site_index = p_index
	facing = p_facing
	var d: Dictionary = {"name": "Local de Expansão", "id": "expansion_site"}
	init_entity(p_game, C.NEUTRAL, "expansion_site", d, C.Kind.NEUTRAL, C.UClass.BUILDING)
	display_name = "Local de Expansão"
	targetable = false
	selectable = true
	radius = 4.5
	height = 1.0
	vision = 0.0
	hp = 1.0
	max_hp = 1.0
	position = Vector3(pos.x, 0.0, pos.z)
	rotation.y = p_facing
	model = Models.create_expansion_pad_visual()
	if model != null:
		add_child(model)
	var pm := PlaneMesh.new()
	pm.size = Vector2(RING_RADIUS * 2.0 / 0.94, RING_RADIUS * 2.0 / 0.94)
	_area_ring = MeshInstance3D.new()
	_area_ring.name = "SiteRing"
	_area_ring.mesh = pm
	_area_ring.position = Vector3(0.0, 0.06, 0.0)
	_area_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rm := ShaderMaterial.new()
	rm.shader = load(RING_SHADER)
	rm.set_shader_parameter("base_color", Color(0.55, 0.88, 1.0))
	rm.set_shader_parameter("radius_frac", 0.94)
	rm.set_shader_parameter("ring_width", 0.02)
	rm.set_shader_parameter("fill_alpha", 0.04)
	rm.set_shader_parameter("ring_alpha", 0.5)
	rm.set_shader_parameter("dash", 1.0)
	rm.set_shader_parameter("pulse_speed", 2.0)
	_area_ring.material_override = rm
	add_child(_area_ring)
	_refresh_visual()


func is_free() -> bool:
	return hub == null or not is_instance_valid(hub)


func get_pick_radius() -> float:
	return 7.0


## Chamado pelo BaseHub (expansão) ao ser criado/destruído.
func set_hub(h: BaseHub) -> void:
	hub = h
	_refresh_visual()


func tick(delta: float) -> void:
	super.tick(delta)
	# Base destruída/liberada sem aviso: volta a ficar livre.
	if hub != null and (not is_instance_valid(hub) or not hub.alive):
		hub = null
	var free_now: bool = is_free()
	if free_now != _shown_free:
		_refresh_visual()


func _refresh_visual() -> void:
	var free_now: bool = is_free()
	_shown_free = free_now
	selectable = free_now
	if model != null:
		model.visible = free_now
	if _area_ring != null:
		_area_ring.visible = free_now
