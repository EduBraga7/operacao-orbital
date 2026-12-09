class_name TurretSlot
extends Node3D
## Soquete de torreta defensiva de uma base. NÃO é Entity. OWNER: agente buildings.
## Visual: plataforma menor (Models.create_slot_pad_visual reduzida) com brilho suave quando livre;
## achatada sob a torreta. Fica "desbloqueado" quando a base está pronta (expansões em construção não aceitam torretas).

var hub: BaseHub = null
var index: int = 0
var turret: Turret = null
var unlocked: bool = true

var _pad: Node3D = null
var _glow: Node3D = null
var _glow_mat: StandardMaterial3D = null
var _decor: bool = false
var _occupied: bool = false
var _highlight: bool = false
var _t: float = 0.0


func setup_slot(p_hub: BaseHub, p_index: int) -> void:
	hub = p_hub
	index = p_index
	name = "TurretSlot%d" % index
	position = hub.get_turret_slot_local_pos(index)
	rotation.y = hub.facing
	_decor = DisplayServer.get_name() != "headless"
	_pad = Models.create_slot_pad_visual(hub.faction_id)
	if _pad != null:
		_pad.scale = Vector3(0.5, 1.0, 0.5)
		add_child(_pad)
	if _decor:
		_build_glow()
	unlocked = not hub.constructing
	set_process(_decor)
	refresh_visual()


func _ready() -> void:
	set_process(DisplayServer.get_name() != "headless")


func set_unlocked(v: bool) -> void:
	unlocked = v
	refresh_visual()


func is_empty() -> bool:
	return turret == null or not is_instance_valid(turret)


func get_pick_radius() -> float:
	return 2.5


func get_owner_id() -> int:
	return hub.owner_id if hub != null else C.NEUTRAL


func set_highlight(v: bool) -> void:
	_highlight = v


func refresh_visual() -> void:
	_occupied = not is_empty()
	if _pad != null:
		_pad.scale = Vector3(0.5, 0.25 if _occupied else 1.0, 0.5)
	if _glow != null:
		_glow.visible = unlocked and not _occupied


func _process(delta: float) -> void:
	if (not is_empty()) != _occupied:
		refresh_visual()
	_t += delta
	if _glow != null and _glow.visible and _glow_mat != null:
		var a := 0.30 + 0.12 * sin(_t * 2.6 + float(index) * 1.7)
		if _highlight:
			a = 0.75
		_glow_mat.albedo_color.a = a


func _build_glow() -> void:
	_glow = Node3D.new()
	_glow.name = "Glow"
	_glow.position = Vector3(0.0, 0.07, 0.0)
	var p: PlayerState = hub.get_player() if hub != null else null
	var c: Color = p.color if p != null else Color(0.5, 0.8, 1.0)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.albedo_color = Color(c.r, c.g, c.b, 0.3)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.65
	tm.outer_radius = 1.95
	tm.rings = 32
	tm.ring_segments = 4
	tm.material = _glow_mat
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.12, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.add_child(ring)
	add_child(_glow)
