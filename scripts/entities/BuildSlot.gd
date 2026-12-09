class_name BuildSlot
extends Node3D
## Plataforma (slot) de construção de uma base. NÃO é Entity (não é atacável).
## OWNER: agente buildings.
## Visual: plataforma (Models.create_slot_pad_visual) com brilho suave quando livre/desbloqueada,
## escurecida + cadeado holográfico (com o nível exigido) quando bloqueada; achatada sob um prédio.
## O PlayerController seleciona slots por proximidade de tela (get_pick_radius).

var hub: BaseHub = null
var index: int = 0
var unlocked: bool = false
var building: Building = null

var _pad: Node3D = null
var _pad_meshes: Array[MeshInstance3D] = []
var _glow: Node3D = null
var _glow_mat: StandardMaterial3D = null
var _disc_mat: StandardMaterial3D = null
var _lock: Node3D = null
var _decor: bool = false
var _occupied: bool = false
var _highlight: bool = false
var _t: float = 0.0

static var _dim_mat: StandardMaterial3D = null


func setup_slot(p_hub: BaseHub, p_index: int) -> void:
	hub = p_hub
	index = p_index
	name = "BuildSlot%d" % index
	position = hub.get_slot_local_pos(index)
	rotation.y = hub.facing
	_decor = DisplayServer.get_name() != "headless"
	_pad = Models.create_slot_pad_visual(hub.faction_id)
	if _pad != null:
		add_child(_pad)
		_collect_meshes(_pad)
	if _decor:
		_build_glow()
		_build_lock()
	unlocked = index < hub.get_unlocked_slot_count()
	set_process(_decor)
	refresh_visual()


func _ready() -> void:
	set_process(DisplayServer.get_name() != "headless")


func set_unlocked(v: bool) -> void:
	unlocked = v
	refresh_visual()


func is_empty() -> bool:
	return building == null or not is_instance_valid(building)


func get_pick_radius() -> float:
	return 4.0


func get_owner_id() -> int:
	return hub.owner_id if hub != null else C.NEUTRAL


## Nível da base exigido para liberar este slot.
func get_required_level() -> int:
	if hub == null:
		return 1
	return hub.get_slot_required_level(index)


## Realce (mouse sobre o slot / modo de construção).
func set_highlight(v: bool) -> void:
	_highlight = v


## Reaplica o visual (bloqueado / livre / ocupado). Barato; chamado em mudanças de estado.
func refresh_visual() -> void:
	_occupied = not is_empty()
	var hub_ready := hub != null and not hub.constructing
	if _pad != null:
		_pad.scale = Vector3(1.0, 0.25 if _occupied else 1.0, 1.0)
		var overlay: Material = null
		if not unlocked:
			overlay = _get_dim_mat()
		for m in _pad_meshes:
			if is_instance_valid(m):
				m.material_overlay = overlay
	if _glow != null:
		_glow.visible = unlocked and not _occupied
	if _lock != null:
		_lock.visible = (not unlocked) and hub_ready and not _occupied


func _process(delta: float) -> void:
	if (not is_empty()) != _occupied:
		refresh_visual()
	_t += delta
	if _glow != null and _glow.visible and _glow_mat != null and _disc_mat != null:
		var a := 0.45 + 0.15 * sin(_t * 2.2 + float(index))
		if _highlight:
			a = 0.9
		_glow_mat.albedo_color.a = a
		_disc_mat.albedo_color.a = 0.2 if _highlight else 0.07
		var sc := 1.08 if _highlight else 1.0
		_glow.scale = Vector3(sc, 1.0, sc)
	if _lock != null and _lock.visible:
		_lock.position.y = 1.5 + 0.12 * sin(_t * 1.6 + float(index) * 0.7)
		_lock.rotation.y += delta * 0.6


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		_pad_meshes.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect_meshes(c)


static func _get_dim_mat() -> StandardMaterial3D:
	if _dim_mat == null:
		_dim_mat = StandardMaterial3D.new()
		_dim_mat.albedo_color = Color(0.02, 0.03, 0.04, 0.62)
		_dim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _dim_mat


func _team_color() -> Color:
	var p: PlayerState = hub.get_player() if hub != null else null
	return p.color if p != null else Color(0.5, 0.8, 1.0)


func _build_glow() -> void:
	_glow = Node3D.new()
	_glow.name = "Glow"
	_glow.position = Vector3(0.0, 0.07, 0.0)
	var c := _team_color()
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glow_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_glow_mat.albedo_color = Color(c.r, c.g, c.b, 0.45)
	_disc_mat = StandardMaterial3D.new()
	_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_disc_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_disc_mat.albedo_color = Color(c.r, c.g, c.b, 0.07)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 3.35
	tm.outer_radius = 3.75
	tm.rings = 40
	tm.ring_segments = 4
	tm.material = _glow_mat
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.12, 1.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.add_child(ring)
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 3.4
	cm.bottom_radius = 3.4
	cm.height = 0.02
	cm.radial_segments = 32
	cm.rings = 1
	cm.material = _disc_mat
	disc.mesh = cm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.add_child(disc)
	add_child(_glow)


func _build_lock() -> void:
	_lock = Node3D.new()
	_lock.name = "Lock"
	_lock.position = Vector3(0.0, 1.5, 0.0)
	_lock.scale = Vector3.ONE * 1.8
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.45, 0.8, 1.0, 0.55)
	# cadeado deitado (legível de cima): corpo + argola
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.12, 0.8)
	bm.material = mat
	body.mesh = bm
	body.position = Vector3(0.0, 0.0, -0.25)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lock.add_child(body)
	var shackle := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.22
	tm.outer_radius = 0.36
	tm.rings = 16
	tm.ring_segments = 4
	tm.material = mat
	shackle.mesh = tm
	shackle.position = Vector3(0.0, 0.0, 0.5)
	shackle.scale = Vector3(1.0, 0.4, 1.0)
	shackle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lock.add_child(shackle)
	var lbl := Label3D.new()
	lbl.text = "Nível %d" % get_required_level()
	lbl.text = lbl.text.to_upper()
	lbl.font = MenuStyle.display(500, 110)
	lbl.font_size = 30
	lbl.pixel_size = 0.016
	lbl.modulate = Color(0.85, 0.92, 1.0, 0.85)
	lbl.outline_size = 5
	lbl.outline_modulate = Color(0.0, 0.02, 0.05, 0.6)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.position = Vector3(0.0, 0.9, 0.0)
	_lock.add_child(lbl)
	add_child(_lock)
