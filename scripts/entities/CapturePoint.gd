class_name CapturePoint
extends Entity
## Ponto capturável: "supply" (Extrator de Suprimentos), "energy" (Nó de Energia) ou "control" (Ponto de Controle,
## modo Dominação). OWNER: agente world-nav.
## kind = C.Kind.NEUTRAL, targetable = false (não é atacável), owner_id = jogador dono (-1 = neutro).
## Captura: unidades com can_capture (infantaria) a até capture_radius. Se só uma equipe está presente,
## progride (mais unidades = mais rápido, até 3x; Balance.CAPTURE_TIME base). Ponto de outra equipe é
## primeiro neutralizado e depois capturado. Equipes disputando = pausa ("Contestado").
## Ao trocar de dono: EventBus.capture_changed, notify, recompute_income dos envolvidos, stats.points_captured.
## Visual: Models.create_capture_visual(point_type) + anel colorido pela cor do dono + barra de progresso
## (o HUD/WorldOverlay pode ler capture_progress/capturing_team).
##
## Regras de presença (a cada SCAN_INTERVAL s):
##  - "capturadores" = Units vivas com can_capture, de jogadores reais, dentro do raio;
##  - "bloqueadores" = qualquer outra unidade viva de outra equipe (inclui hordas) — disputam mas não capturam;
##  - 2+ equipes presentes => contestado (progresso pausado);
##  - 1 equipe presente (com capturador): progride; se for a dona, recupera/zera o progresso do atacante.
## Neutralizar leva NEUTRALIZE_FACTOR * Balance.CAPTURE_TIME; capturar leva Balance.CAPTURE_TIME (1 capturador).

const SCAN_INTERVAL := 0.2
const NEUTRALIZE_FACTOR := 0.6
const MAX_SPEED_MULT := 3.0
const NEUTRAL_COLOR := Color(0.78, 0.80, 0.84)
const RING_SHADER := "res://assets/materials/terrain_ring.gdshader"
const POINT_VISION := 20.0

var point_type: String = "supply"
var point_name: String = ""
var capture_radius: float = 9.0
## Equipe que está capturando agora (-1 = ninguém) e progresso 0..1.
var capturing_team: int = -1
var capture_progress: float = 0.0
var contested: bool = false
## Capturadores (esquadrões) da equipe dominante na última varredura (HUD/overlay podem ler).
var present_count: int = 0

var _present_team: int = -1
var _present_player: int = -1
var _scan_t: float = 0.0
var _area_ring: MeshInstance3D = null
var _area_mat: ShaderMaterial = null
var _shown_progress: float = -1.0
var _shown_contested: bool = false
var _shown_team_color: Color = Color(0, 0, 0, 0)


func setup_point(p_game: Game, p_type: String, p_name: String, pos: Vector3) -> void:
	point_type = p_type if p_type in ["supply", "energy", "control"] else "supply"
	point_name = p_name
	if point_name == "":
		match point_type:
			"energy":
				point_name = "Nó de Energia"
			"control":
				point_name = "Ponto de Controle"
			_:
				point_name = "Extrator de Suprimentos"
	var d: Dictionary = {"name": point_name, "id": "capture_%s" % point_type, "type": point_type}
	init_entity(p_game, C.NEUTRAL, "capture_%s" % point_type, d, C.Kind.NEUTRAL, C.UClass.BUILDING)
	display_name = point_name
	targetable = false
	selectable = false
	capture_radius = Balance.CAPTURE_RADIUS
	radius = 2.6
	height = 3.0
	vision = 0.0
	hp = 1.0
	max_hp = 1.0
	position = Vector3(pos.x, 0.0, pos.z)
	_scan_t = float(get_instance_id() % 100) * 0.002
	model = Models.create_capture_visual(point_type)
	if model != null:
		add_child(model)
		Models.apply_team_color(model, NEUTRAL_COLOR)
	_build_ring()
	_update_ring(true)


func _build_ring() -> void:
	_area_ring = MeshInstance3D.new()
	_area_ring.name = "CaptureRing"
	var pm := PlaneMesh.new()
	var half: float = capture_radius / 0.94
	pm.size = Vector2(half * 2.0, half * 2.0)
	_area_ring.mesh = pm
	_area_ring.position = Vector3(0.0, 0.07, 0.0)
	_area_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_area_mat = ShaderMaterial.new()
	_area_mat.shader = load(RING_SHADER)
	_area_mat.set_shader_parameter("radius_frac", 0.94)
	_area_mat.set_shader_parameter("ring_width", 0.022)
	_area_mat.set_shader_parameter("fill_alpha", 0.045)
	_area_mat.set_shader_parameter("ring_alpha", 0.6)
	_area_mat.set_shader_parameter("dash", 1.0)
	_area_ring.material_override = _area_mat
	add_child(_area_ring)


## Renda por segundo para o dono (Balance.NODE_INCOME[point_type]); zero se neutro.
func get_income() -> Dictionary:
	if owner_id < 0:
		return {"sup": 0.0, "ene": 0.0}
	var inc: Dictionary = Balance.NODE_INCOME.get(point_type, {})
	return {"sup": float(inc.get("sup", 0.0)), "ene": float(inc.get("ene", 0.0))}


func tick(delta: float) -> void:
	super.tick(delta)
	if not alive or game == null:
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = SCAN_INTERVAL
		_scan_presence()
	_update_capture(delta)
	_update_ring(false)


# ------------------------------------------------------------- presença

func _scan_presence() -> void:
	var counts: Dictionary = {}  # team -> capturadores
	var best_player: Dictionary = {}  # team -> {pid: n}
	var teams_present: Dictionary = {}  # team -> true (qualquer unidade relevante)
	var found: Array[Entity] = game.query_radius(global_position, capture_radius)
	for e in found:
		if not (e is Unit):
			continue
		var u: Unit = e
		# Aeronaves não disputam o ponto (sobrevoam); demais unidades sim.
		if not u.alive or u.owner_id < 0 or u.is_air:
			continue
		var tm: int = u.team
		teams_present[tm] = true
		if u.can_capture and tm != C.HORDE_TEAM and game.get_player(u.owner_id) != null:
			counts[tm] = int(counts.get(tm, 0)) + 1
			var per: Dictionary = best_player.get(tm, {})
			per[u.owner_id] = int(per.get(u.owner_id, 0)) + 1
			best_player[tm] = per
	contested = teams_present.size() >= 2
	_present_team = -1
	_present_player = -1
	present_count = 0
	if contested:
		return
	if teams_present.size() == 1:
		var only: int = int(teams_present.keys()[0])
		if counts.has(only):
			_present_team = only
			present_count = int(counts[only])
			var per2: Dictionary = best_player[only]
			var top_n: int = -1
			for pid in per2.keys():
				var n: int = int(per2[pid])
				if n > top_n or (n == top_n and int(pid) < _present_player):
					top_n = n
					_present_player = int(pid)


# ------------------------------------------------------------- captura

func _owner_team() -> int:
	if owner_id < 0:
		return -1
	var p: PlayerState = get_player()
	return p.team if p != null else -1


func _update_capture(delta: float) -> void:
	if contested:
		return
	var otm: int = _owner_team()
	var mult: float = clampf(1.0 + 0.5 * float(maxi(present_count - 1, 0)), 1.0, MAX_SPEED_MULT)
	var cap_time: float = maxf(Balance.CAPTURE_TIME, 0.5)
	if _present_team < 0:
		# Ninguém capturando: o progresso do atacante regride devagar.
		if capture_progress > 0.0:
			capture_progress = maxf(0.0, capture_progress - delta / (cap_time * 2.0))
			if capture_progress <= 0.0:
				capturing_team = -1
		return
	# Equipe dona (ou aliada do dono) presente: desfaz o progresso de quem tentava tomar o ponto.
	if owner_id >= 0 and _present_team == otm:
		if capture_progress > 0.0:
			capture_progress = maxf(0.0, capture_progress - delta * mult / (cap_time * 0.5))
			if capture_progress <= 0.0:
				capturing_team = -1
		return
	# Outra equipe: se havia progresso de uma terceira, primeiro zera.
	if capturing_team >= 0 and capturing_team != _present_team and capture_progress > 0.0:
		capture_progress = maxf(0.0, capture_progress - delta * mult / (cap_time * 0.5))
		if capture_progress <= 0.0:
			capturing_team = -1
		return
	capturing_team = _present_team
	var total: float = cap_time * (NEUTRALIZE_FACTOR if owner_id >= 0 else 1.0)
	capture_progress = minf(1.0, capture_progress + delta * mult / total)
	if capture_progress >= 1.0:
		if owner_id >= 0:
			# Neutralizado: passa a neutro e segue para a captura.
			_set_owner(-1)
			capture_progress = 0.0
		else:
			var new_owner: int = _present_player
			capture_progress = 0.0
			capturing_team = -1
			_set_owner(new_owner)


func _set_owner(new_owner: int) -> void:
	var old: int = owner_id
	if old == new_owner:
		return
	owner_id = new_owner
	var np: PlayerState = game.get_player(new_owner) if new_owner >= 0 else null
	var op: PlayerState = game.get_player(old) if old >= 0 else null
	if np != null:
		team = np.team
		faction_id = np.faction_id
		vision = POINT_VISION
	else:
		team = -1
		faction_id = ""
		vision = 0.0
	var col: Color = np.color if np != null else NEUTRAL_COLOR
	if model != null:
		Models.apply_team_color(model, col)
	_update_ring(true)
	if np != null:
		np.stats["points_captured"] = int(np.stats.get("points_captured", 0)) + 1
	# Renda dos dois lados
	if op != null:
		op.recompute_income()
	if np != null:
		np.recompute_income()
	EventBus.capture_changed.emit(self, old, new_owner)
	# Notificações (equipe inteira) e som
	if np != null:
		_notify_team(np.team, "Ponto capturado: %s" % point_name, "good")
		if op != null and op.team != np.team:
			_notify_team(op.team, "Perdemos o ponto %s" % point_name, "warn")
		EventBus.minimap_ping.emit(global_position, col)
	elif op != null:
		_notify_team(op.team, "Perdemos o ponto %s" % point_name, "warn")
		EventBus.minimap_ping.emit(global_position, Color(1.0, 0.45, 0.3))
	Sfx.play("capture", global_position)


func _notify_team(team_id: int, text: String, kind: String) -> void:
	for p in game.players:
		if p.team == team_id and not p.is_ai:
			game.notify(p.id, text, kind, global_position)


# ------------------------------------------------------------- visual

func _update_ring(force: bool) -> void:
	if _area_mat == null:
		return
	var np: PlayerState = get_player()
	var base: Color = np.color if np != null else NEUTRAL_COLOR
	var prog_col: Color = base
	var shown: float = capture_progress
	if capture_progress > 0.0 and capturing_team >= 0:
		var cp: PlayerState = _first_player_of_team(capturing_team)
		if cp != null:
			prog_col = cp.color
	if not force and absf(shown - _shown_progress) < 0.004 and contested == _shown_contested and base == _shown_team_color:
		return
	_shown_progress = shown
	_shown_contested = contested
	_shown_team_color = base
	_area_mat.set_shader_parameter("base_color", base)
	_area_mat.set_shader_parameter("prog_color", prog_col)
	_area_mat.set_shader_parameter("progress", shown)
	_area_mat.set_shader_parameter("contested", 1.0 if contested else 0.0)
	_area_mat.set_shader_parameter("ring_alpha", 0.75 if np != null else 0.5)


func _first_player_of_team(t: int) -> PlayerState:
	if game == null:
		return null
	# Prefere o jogador que está capturando agora
	if _present_player >= 0:
		var pp: PlayerState = game.get_player(_present_player)
		if pp != null and pp.team == t:
			return pp
	for p in game.players:
		if p.team == t:
			return p
	return null
