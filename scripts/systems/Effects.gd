class_name Effects
extends Node3D
## Efeitos visuais (e sons via Sfx) de combate e poderes; também aplica o dano das armas no impacto.
## OWNER: agente effects.
## Desempenho: pool de nós, materiais compartilhados, sem alocações por frame desnecessárias. Tudo deve
## funcionar headless (sem erros quando não há renderização). Respeitar e.visible_to_local: efeitos em área
## não visível para o jogador local podem ser omitidos (exceto o dano!).
##
## Mapeamento weapon.projectile -> visual/som:
##  "bullet" (hitscan, traçante amarelo, "shot_rifle") | "laser" (hitscan, feixe fino na cor do time, "shot_laser")
##  "beam" (hitscan, feixe grosso pulsante, "shot_laser") | "flame" (hitscan cone de partículas, "shot_flame")
##  "melee" (hitscan, faísca no alvo, "hit_melee") | "plasma" (projétil esfera brilhante, "shot_plasma")
##  "rocket" / "missile" (projétil com rastro de fumaça, guiado, "shot_rocket")
##  "shell" (projétil rápido, "shot_cannon") | "artillery" (arco balístico alto, "shot_artillery")
## Ao impactar: CombatRules.apply_hit(game, attacker, target, impact_pos, damage, weapon, atk_owner, atk_class)
## + hit_spark / explosion (proporcional a weapon.splash).
##
## Arquitetura interna:
##  - Lógica (projéteis, cápsulas): _physics_process (passo fixo; roda também headless e NUNCA depende de visual).
##  - Visual: _process. Partículas = 2 MultiMesh (aditivo e fumaça) simulados na CPU (fx_particles.gd);
##    feixes/anéis/orbes/corpos = nós MeshInstance3D em pool com shaders assets/materials/fx_*.gdshader
##    (cores por instância via instance uniforms; nenhum material criado por efeito).
##  - Headless (DisplayServer "headless") ou posição fora da visão do jogador local: nenhum visual/som é criado.

const FxLayer := preload("res://scripts/systems/fx_particles.gd")
const SH_PARTICLE: Shader = preload("res://assets/materials/fx_particle.gdshader")
const SH_SMOKE: Shader = preload("res://assets/materials/fx_smoke.gdshader")
const SH_GLOW: Shader = preload("res://assets/materials/fx_glow.gdshader")
const SH_BEAM: Shader = preload("res://assets/materials/fx_beam.gdshader")
const SH_RING: Shader = preload("res://assets/materials/fx_ring.gdshader")
const SH_ZONE: Shader = preload("res://assets/materials/fx_zone.gdshader")
const SH_BODY: Shader = preload("res://assets/materials/fx_body.gdshader")

const MAX_FX := 420
const MAX_NODES := 340
const MAX_PROJ := 320
const MAX_WRECKS := 14
const MAX_SCORCH := 20
const MAX_LABELS := 22
const MAX_LIGHTS := 6
const PARTICLES_ADD := 1100
const PARTICLES_SMOKE := 650
const GROUND_Y := 0.1

const P_TINT := &"tint"
const P_PARAMS := &"params"
const P_EMIS := &"emis"

# Tipos de efeito visual (Fx.type)
const T_BEAM := 0
const T_TRACER := 1
const T_RING := 2
const T_ORB := 3
const T_CONE := 4
const T_TEXT := 5
const T_ZONE := 6
const T_ORBITAL := 7
const T_LINGER := 8
const T_EMITTER := 9
const T_DEBRIS := 10
const T_MODEL := 11
const T_BLASTS := 12
const T_LIGHT := 13
const T_SCORCH := 14
const T_COLUMN := 15

# Tipos de malha em pool (mk)
const MK_BEAM := 0
const MK_RING := 1
const MK_ZONE := 2
const MK_ORB := 3
const MK_CAPSULE := 4
const MK_SPHERE := 5
const MK_BOX := 6
const MK_CONE := 7
const MK_COUNT := 8

# Movimento de projéteis
const M_DIRECT := 0
const M_ARC := 1
const M_FALL := 2

# Modos de modelo (Fx.i0 em T_MODEL)
const MODEL_WRECK := 0
const MODEL_COLLAPSE := 1
const MODEL_AIR := 2


## Registro de um efeito visual ativo.
class Fx:
	var type: int = 0
	var node: Node3D = null
	var mk: int = -1
	var t: float = 0.0
	var dur: float = 1.0
	var a: Vector3 = Vector3.ZERO
	var b: Vector3 = Vector3.ZERO
	var c: Color = Color.WHITE
	var f0: float = 0.0
	var f1: float = 0.0
	var f2: float = 0.0
	var f3: float = 0.0
	var i0: int = 0
	var i1: int = 0
	var tf: Transform3D = Transform3D.IDENTITY
	var cb: Callable = Callable()
	var meshes: Array = []
	var extra: Node3D = null
	var follow: bool = false


## Projétil em voo (de arma ou de habilidade/poder).
class Proj:
	var weapon_mode: bool = true
	var kind: String = ""
	var motion: int = 0
	var pos: Vector3 = Vector3.ZERO
	var dir: Vector3 = Vector3.FORWARD
	var start: Vector3 = Vector3.ZERO
	var goal: Vector3 = Vector3.ZERO
	var speed: float = 20.0
	var cur_speed: float = 20.0
	var accel: float = 0.0
	var turn: float = 0.0
	var t: float = 0.0
	var dur: float = 1.0
	var life_max: float = 5.0
	var arc: float = 0.0
	var hit_r: float = 0.0
	var target: Entity = null
	var track: bool = true
	var attacker: Entity = null
	var atk_owner: int = -1
	var atk_class: int = -1
	var weapon: Dictionary = {}
	var damage: float = 0.0
	var cb: Callable = Callable()
	var color: Color = Color.WHITE
	var impact_size: float = -1.0
	var fx: Fx = null
	var marker: Fx = null
	var trail: float = 0.0
	var tumble: float = 0.0


var game: Game = null

var _headless: bool = false
var _inited: bool = false
var _add: FxLayer = null
var _smoke: FxLayer = null
var _fx: Array[Fx] = []
var _pods: Array[Fx] = []
var _projs: Array[Proj] = []
var _free: Array = []
var _meshes: Array = []
var _mats: Array = []
var _live_nodes: int = 0
var _labels_free: Array = []
var _labels_live: int = 0
var _lights_free: Array = []
var _lights_live: int = 0
var _wrecks: Array[Fx] = []
var _scorches: Array[Fx] = []
var _burnt_mat: StandardMaterial3D = null
var _snd_last: Dictionary = {}
var _recent_flash: float = 0.0


# --------------------------------------------------------------------------- ciclo de vida

func setup(p_game: Game) -> void:
	game = p_game
	_init_visuals()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	if game == null:
		var par := get_parent()
		if par is Game:
			game = par
	_init_visuals()


func _exit_tree() -> void:
	_projs.clear()
	_pods.clear()


## Cancela tudo (efeitos visuais, projéteis e cápsulas) SEM aplicar dano nem chamar callbacks.
func reset() -> void:
	for p in _projs:
		_release_proj_visual(p)
	_projs.clear()
	for pf in _pods:
		if pf.node != null and pf.mk >= 0:
			_release(pf.mk, pf.node)
		pf.node = null
	_pods.clear()
	for f in _fx.duplicate():
		_end_fx(f)
	_fx.clear()
	_wrecks.clear()
	_scorches.clear()
	if _add != null:
		_add.clear_all()
	if _smoke != null:
		_smoke.clear_all()


## Contadores para depuração/testes.
func debug_stats() -> Dictionary:
	return {
		"fx": _fx.size(), "projectiles": _projs.size(), "pods": _pods.size(), "nodes": _live_nodes,
		"particles_add": _add.n if _add != null else 0, "particles_smoke": _smoke.n if _smoke != null else 0,
		"headless": _headless,
	}


func _init_visuals() -> void:
	if _inited:
		return
	_inited = true
	_headless = DisplayServer.get_name() == "headless"
	if _headless:
		return
	_add = FxLayer.new()
	_add.name = "ParticlesAdd"
	add_child(_add)
	_add.setup(SH_PARTICLE, PARTICLES_ADD)
	_smoke = FxLayer.new()
	_smoke.name = "ParticlesSmoke"
	add_child(_smoke)
	_smoke.setup(SH_SMOKE, PARTICLES_SMOKE)
	# malhas e materiais compartilhados
	_meshes.resize(MK_COUNT)
	_mats.resize(MK_COUNT)
	_free.clear()
	for i in MK_COUNT:
		_free.append([])
	_meshes[MK_BEAM] = _build_beam_mesh()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	_meshes[MK_RING] = plane
	_meshes[MK_ZONE] = plane
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_meshes[MK_ORB] = quad
	var cap := CapsuleMesh.new()
	cap.radius = 0.5
	cap.height = 2.0
	cap.radial_segments = 8
	cap.rings = 3
	_meshes[MK_CAPSULE] = cap
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 8
	sph.rings = 4
	_meshes[MK_SPHERE] = sph
	var bx := BoxMesh.new()
	bx.size = Vector3.ONE
	_meshes[MK_BOX] = bx
	var cone := CylinderMesh.new()
	cone.top_radius = 0.14
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 1
	_meshes[MK_CONE] = cone
	_mats[MK_BEAM] = _make_mat(SH_BEAM)
	_mats[MK_RING] = _make_mat(SH_RING)
	_mats[MK_ZONE] = _make_mat(SH_ZONE)
	_mats[MK_ORB] = _make_mat(SH_GLOW)
	var body := _make_mat(SH_BODY)
	_mats[MK_CAPSULE] = body
	_mats[MK_SPHERE] = body
	_mats[MK_BOX] = body
	_mats[MK_CONE] = body
	_burnt_mat = StandardMaterial3D.new()
	_burnt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_burnt_mat.albedo_color = Color(0.02, 0.02, 0.025, 0.62)
	_burnt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA


func _make_mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## Fita cruzada (2 quads) ao longo de -Z, comprimento 1, largura 1. UV: x = lateral, y = ao longo.
func _build_beam_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for plane in 2:
		var o := Vector3(0.5, 0.0, 0.0) if plane == 0 else Vector3(0.0, 0.5, 0.0)
		var p0 := -o
		var p1 := o
		var p2 := o + Vector3(0.0, 0.0, -1.0)
		var p3 := -o + Vector3(0.0, 0.0, -1.0)
		st.set_uv(Vector2(0, 0))
		st.add_vertex(p0)
		st.set_uv(Vector2(1, 0))
		st.add_vertex(p1)
		st.set_uv(Vector2(1, 1))
		st.add_vertex(p2)
		st.set_uv(Vector2(0, 0))
		st.add_vertex(p0)
		st.set_uv(Vector2(1, 1))
		st.add_vertex(p2)
		st.set_uv(Vector2(0, 1))
		st.add_vertex(p3)
	return st.commit()


# --------------------------------------------------------------------------- utilidades

func _vis(pos: Vector3) -> bool:
	if _headless:
		return false
	if game == null:
		return true
	var lp: PlayerState = game.get_local_player()
	if lp == null:
		return true
	return game.is_visible_to(lp.id, pos)


func _lod() -> float:
	if _add == null:
		return 1.0
	var f: float = maxf(_add.fill_ratio(), _smoke.fill_ratio())
	f = maxf(f, float(_fx.size()) / float(MAX_FX))
	return clampf(1.4 - f * 1.3, 0.3, 1.0)


func _cnt(x: float) -> int:
	return maxi(1, roundi(x * _lod()))


func _sfx(snd: String, pos: Vector3, vol: float = 0.0) -> void:
	if _headless:
		return
	var now := Time.get_ticks_msec()
	var gap := 45
	if snd.begins_with("explosion") or snd.begins_with("death"):
		gap = 70
	var last: int = _snd_last.get(snd, -1000)
	if now - last < gap:
		return
	_snd_last[snd] = now
	Sfx.play(snd, pos, vol)


func _shake(pos: Vector3, intensity: float, duration: float) -> void:
	if _headless or game == null:
		return
	var rig: RTSCamera = game.camera_rig
	if rig == null or not is_instance_valid(rig) or not Settings.screen_shake:
		return
	var d := C.dist2d(rig.get_focus(), pos)
	if d > 75.0:
		return
	rig.shake(intensity * (1.0 - 0.7 * d / 75.0), duration)


func _team_color(e: Entity) -> Color:
	if e == null or not is_instance_valid(e):
		return Color(1.0, 0.8, 0.4)
	var p: PlayerState = e.get_player()
	if p != null:
		return p.color
	return C.player_color(maxi(e.owner_id, 0))


## Cor do efeito conforme a arma e a facção do atacante, misturada à cor do jogador.
func _weapon_color(attacker: Entity, kind: String) -> Color:
	var fid := ""
	var pc := Color(1.0, 0.8, 0.4)
	if attacker != null and is_instance_valid(attacker):
		fid = attacker.faction_id
		pc = _team_color(attacker)
	var base := Color(1.0, 0.82, 0.4)
	var mix_amt := 0.0
	match kind:
		"bullet":
			base = Color(1.0, 0.86, 0.4)
		"rocket", "missile":
			base = Color(1.0, 0.62, 0.25)
		"shell":
			base = Color(1.0, 0.85, 0.55)
		"artillery":
			base = Color(1.0, 0.7, 0.35)
		"flame":
			base = Color(1.0, 0.5, 0.15)
		"melee":
			base = Color(1.0, 0.92, 0.75)
			mix_amt = 0.15
		"plasma":
			mix_amt = 0.3
			match fid:
				"cx":
					base = Color(0.95, 0.25, 0.95)
				"vs":
					base = Color(0.6, 1.0, 0.45)
				_:
					base = Color(0.4, 0.85, 1.0)
		"laser":
			mix_amt = 0.3
			match fid:
				"cx":
					base = Color(1.0, 0.3, 0.9)
				"vs":
					base = Color(1.0, 0.85, 0.3)
				_:
					base = Color(1.0, 0.38, 0.3)
		"beam":
			mix_amt = 0.3
			match fid:
				"cx":
					base = Color(0.9, 0.3, 1.0)
				"vs":
					base = Color(0.4, 1.0, 0.55)
				_:
					base = Color(1.0, 0.6, 0.3)
	return base.lerp(pc, mix_amt)


func _rv() -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))


func _rdir_up(min_y: float = 0.15) -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), randf_range(min_y, 1.0), randf_range(-1.0, 1.0)).normalized()


func _flat_dir(from: Vector3, to: Vector3) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if d.length_squared() < 0.0001:
		return Vector3(0.0, 0.0, 1.0)
	return d.normalized()


# --------------------------------------------------------------------------- pools de nós

func _acquire(mk: int) -> MeshInstance3D:
	if _headless or _meshes.is_empty():
		return null
	var arr: Array = _free[mk]
	var n: MeshInstance3D = null
	while not arr.is_empty():
		var cand = arr.pop_back()
		if is_instance_valid(cand):
			n = cand
			break
	if n == null:
		if _live_nodes >= MAX_NODES:
			return null
		n = MeshInstance3D.new()
		n.mesh = _meshes[mk]
		n.material_override = _mats[mk]
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	n.visible = true
	_live_nodes += 1
	return n


func _release(mk: int, n: Node3D) -> void:
	if n == null or not is_instance_valid(n):
		return
	_live_nodes = maxi(_live_nodes - 1, 0)
	var arr: Array = _free[mk]
	if arr.size() < 40:
		n.visible = false
		arr.append(n)
	else:
		n.queue_free()


func _new_fx(type: int, dur: float) -> Fx:
	var f := Fx.new()
	f.type = type
	f.dur = dur
	_fx.append(f)
	return f


func _tint(n: Node3D, c: Color) -> void:
	n.set_instance_shader_parameter(P_TINT, c)


func _params(n: Node3D, v: Vector4) -> void:
	n.set_instance_shader_parameter(P_PARAMS, v)


func _place_beam(n: Node3D, from: Vector3, to: Vector3, width: float) -> void:
	var d := to - from
	var ln := d.length()
	if ln < 0.02:
		n.visible = false
		return
	n.visible = true
	var dir := d / ln
	var up := Vector3.UP if absf(dir.y) < 0.97 else Vector3.RIGHT
	var b := Basis.looking_at(dir, up) * Basis.from_scale(Vector3(width, width, ln))
	n.global_transform = Transform3D(b, from)


func _body_basis(dir: Vector3, scl: Vector3) -> Basis:
	var up := Vector3.UP if absf(dir.y) < 0.97 else Vector3.RIGHT
	var look := Basis.looking_at(dir, up)
	# malhas de corpo (cápsula/cone) são ao longo de Y: gira para -Z
	return look * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(scl)


func _padd(pos: Vector3, vel: Vector3, life: float, s0: float, s1: float, c0: Color, c1: Color, grav: float = 0.0, drag: float = 0.0, stretch: float = 1.0) -> void:
	_add.emit(pos, vel, life, s0, s1, c0, c1, grav, drag, stretch)


func _psmoke(pos: Vector3, vel: Vector3, life: float, s0: float, s1: float, c0: Color, c1: Color, grav: float = 0.0, drag: float = 0.0) -> void:
	_smoke.emit(pos, vel, life, s0, s1, c0, c1, grav, drag, 1.0)


func _flash_light(pos: Vector3, color: Color, rng: float, energy: float, dur: float) -> void:
	if _lights_live >= MAX_LIGHTS or _fx.size() >= MAX_FX:
		return
	var l: OmniLight3D = null
	while not _lights_free.is_empty():
		var cand = _lights_free.pop_back()
		if is_instance_valid(cand):
			l = cand
			break
	if l == null:
		l = OmniLight3D.new()
		l.shadow_enabled = false
		l.light_specular = 0.2
		add_child(l)
	_lights_live += 1
	l.visible = true
	l.light_color = color
	l.omni_range = rng
	l.light_energy = energy
	l.global_position = pos
	var f := _new_fx(T_LIGHT, dur)
	f.node = l
	f.f0 = energy


# --------------------------------------------------------------------------- API: armas

## Dispara a arma do atacante contra o alvo. origin: ponto de saída (Vector3.INF => attacker.get_aim_point()).
func fire(attacker: Entity, target: Entity, weapon: Dictionary, damage: float, origin: Vector3 = Vector3.INF) -> void:
	if game == null:
		game = Game.current
		if game == null:
			return
	if target == null or not is_instance_valid(target) or not target.alive:
		return
	var atk: Entity = null
	var atk_owner := -1
	var atk_class := -1
	if attacker != null and is_instance_valid(attacker):
		atk = attacker
		atk_owner = attacker.owner_id
		atk_class = attacker.uclass
	var kind := str(weapon.get("projectile", "bullet"))
	var from := origin
	if origin == Vector3.INF:
		from = _muzzle(atk, target)
	match kind:
		"plasma", "rocket", "missile", "shell", "artillery":
			_fire_projectile(kind, atk, target, weapon, damage, from, atk_owner, atk_class)
		_:
			_fire_hitscan(kind, atk, target, weapon, damage, from, atk_owner, atk_class)


## Ponto de saída do tiro: membro do esquadrão (se houver) ou ponto de mira empurrado para o alvo.
func _muzzle(atk: Entity, target: Entity) -> Vector3:
	if atk == null:
		return target.get_aim_point() + Vector3(0.0, 4.0, 0.0)
	var base := atk.get_aim_point()
	var fwd := minf(atk.radius * 0.6, 2.0)
	var m: Node3D = atk.model
	if m != null and is_instance_valid(m) and m.has_meta("members"):
		var arr: Array = m.get_meta("members")
		if not arr.is_empty():
			var mem = arr[randi() % arr.size()]
			if mem is Node3D and is_instance_valid(mem) and mem.visible:
				base = mem.global_position + Vector3(0.0, 1.15, 0.0)
				fwd = 0.5
	return base + _flat_dir(base, target.global_position) * fwd


## Ponto de impacto visual no alvo (na borda voltada ao atacante).
func _impact_point(from: Vector3, target: Entity) -> Vector3:
	var c := target.get_aim_point()
	if target.radius > 1.2:
		c += _flat_dir(c, from) * target.radius * 0.7
		if target.uclass == C.UClass.INFANTRY:
			c += Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * target.radius * 0.3
	return c


func _fire_hitscan(kind: String, atk: Entity, target: Entity, weapon: Dictionary, damage: float, from: Vector3, atk_owner: int, atk_class: int) -> void:
	var impact := _impact_point(from, target)
	var splash := float(weapon.get("splash", 0.0))
	var had_shield: bool = target.shield > 0.5 and not bool(weapon.get("ignore_shield", false))
	var tcls: int = target.uclass
	# dano primeiro: a lógica nunca depende do visual
	CombatRules.apply_hit(game, atk, target, impact, damage, weapon, atk_owner, atk_class)
	if _headless:
		return
	var vis_from := _vis(from)
	var vis_to := vis_from or _vis(impact)
	if not vis_to:
		return
	var col := _weapon_color(atk, kind)
	var dir := (impact - from).normalized()
	var dist := from.distance_to(impact)
	var cd := float(weapon.get("cooldown", 1.0))
	match kind:
		"laser":
			beam(from, impact, col, 0.11, 0.2)
			if vis_from:
				muzzle_flash(from, col)
				_sfx("shot_laser", from)
		"beam":
			beam(from, impact, col, clampf(cd, 0.12, 0.45) + 0.02, 0.45)
			if vis_from:
				muzzle_flash(from, col)
				_sfx("shot_laser", from, -3.0)
		"flame":
			var rng := float(weapon.get("range", dist))
			cone(from, dir, minf(maxf(dist, 2.0), rng + 1.0), 24.0, col, clampf(cd * 1.1, 0.12, 0.4))
			if vis_from:
				_sfx("shot_flame", from)
		"melee":
			var sl := impact + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 0.6), randf_range(-0.6, 0.6))
			tracer(sl + Vector3(-0.7, 0.5, 0.0), sl + Vector3(0.7, -0.4, 0.0), col, 0.12)
			_sfx("hit_melee", impact)
		_:
			var jitter := impact + Vector3(randf_range(-0.25, 0.25), randf_range(-0.2, 0.2), randf_range(-0.25, 0.25))
			tracer(from, jitter, col, 0.07)
			if vis_from:
				muzzle_flash(from, col)
				_sfx("shot_rifle", from)
	_impact_visual(impact, col, splash, had_shield, tcls, kind)


## Visual (e som) de um impacto de arma. Para armas com splash usa explosão; senão faísca.
func _impact_visual(pos: Vector3, col: Color, splash: float, had_shield: bool, tcls: int, kind: String) -> void:
	if _headless:
		return
	var ex_col := col.lerp(Color(1.0, 0.6, 0.25), 0.35) if kind in ["plasma", "laser", "beam"] else col
	if splash > 0.0:
		_boom(pos, clampf(0.55 + splash * 0.2, 0.6, 3.2), ex_col, true)
		if had_shield:
			_shield_bubble(pos, col)
			_sfx("hit_shield", pos, -4.0)
	elif kind in ["rocket", "missile", "shell", "artillery"]:
		_boom(pos, 0.7 if kind != "artillery" else 1.2, ex_col, true)
		if had_shield:
			_shield_bubble(pos, col)
	elif kind == "plasma":
		_plasma_burst(pos, col)
		if had_shield:
			_shield_bubble(pos, col)
			_sfx("hit_shield", pos)
		else:
			_sfx("explosion_small", pos, -8.0)
	else:
		hit_spark(pos, col, had_shield)
		if had_shield:
			_sfx("hit_shield", pos)
		elif tcls != C.UClass.INFANTRY and kind != "melee":
			_sfx("hit_metal", pos, -4.0)


func _fire_projectile(kind: String, atk: Entity, target: Entity, weapon: Dictionary, damage: float, from: Vector3, atk_owner: int, atk_class: int) -> void:
	var p := Proj.new()
	p.weapon_mode = true
	p.kind = kind
	p.attacker = atk
	p.target = target
	p.atk_owner = atk_owner
	p.atk_class = atk_class
	p.weapon = weapon
	p.damage = damage
	p.color = _weapon_color(atk, kind)
	p.goal = target.get_aim_point()
	p.pos = from
	p.start = from
	p.hit_r = clampf(target.radius * 0.7, 0.0, 3.5) if not target.is_air else minf(target.radius * 0.5, 1.5)
	var spd := float(weapon.get("proj_speed", 0.0))
	var dist := from.distance_to(p.goal)
	match kind:
		"plasma":
			p.speed = spd if spd > 0.0 else 28.0
		"rocket":
			p.speed = spd if spd > 0.0 else 22.0
			p.turn = 3.4
			p.accel = p.speed * 2.5
		"missile":
			p.speed = spd if spd > 0.0 else 24.0
			p.turn = 6.0
			p.accel = p.speed * 2.5
		"shell":
			p.speed = spd if spd > 0.0 else 60.0
		"artillery":
			p.speed = spd if spd > 0.0 else 32.0
			p.motion = M_ARC
			p.arc = clampf(dist * 0.5, 7.0, 30.0)
			p.dur = maxf(dist / p.speed, 0.6)
	p.cur_speed = p.speed if p.accel <= 0.0 else p.speed * 0.35
	p.dir = (p.goal - from).normalized() if dist > 0.01 else Vector3.FORWARD
	if kind == "rocket" or kind == "missile":
		p.dir = (p.dir + Vector3(randf_range(-0.35, 0.35), randf_range(0.35, 0.8), randf_range(-0.35, 0.35))).normalized()
	p.life_max = dist / maxf(p.speed, 1.0) * 2.6 + 1.2
	if _projs.size() >= MAX_PROJ:
		# excesso: resolve imediatamente (o dano nunca se perde)
		_finish_proj(p, p.goal)
		return
	_start_proj(p, from)


func _launch_sound(kind: String, pos: Vector3) -> void:
	match kind:
		"plasma":
			_sfx("shot_plasma", pos)
		"rocket", "missile":
			_sfx("shot_rocket", pos)
		"shell":
			_sfx("shot_cannon", pos)
		"artillery":
			_sfx("shot_artillery", pos)


## Cria o visual do projétil, o flash de saída e registra na lista.
func _start_proj(p: Proj, from: Vector3) -> void:
	_projs.append(p)
	if _headless:
		return
	var vis := _vis(from) or _vis(p.goal)
	if not vis:
		return
	if _vis(from):
		if p.kind in ["plasma", "rocket", "missile", "shell", "artillery"]:
			muzzle_flash(from, p.color)
			_launch_sound(p.kind, from)
	var f := Fx.new()
	f.type = -1
	match p.kind:
		"plasma":
			f.mk = MK_ORB
		"rocket", "missile", "artillery":
			f.mk = MK_CAPSULE
		"shell":
			f.mk = MK_BEAM
		"grenade":
			f.mk = MK_SPHERE
		"bomb":
			f.mk = MK_CAPSULE
	if f.mk >= 0:
		f.node = _acquire(f.mk)
		if f.node != null:
			match p.kind:
				"plasma":
					_tint(f.node, Color(p.color.r, p.color.g, p.color.b, 1.0))
					_params(f.node, Vector4(1.6, 0.0, 0.0, 0.0))
				"shell":
					_tint(f.node, Color(1.0, 0.8, 0.45, 1.0))
					_params(f.node, Vector4(0.0, 1.0, 1.0, 0.0))
				"grenade":
					f.node.set_instance_shader_parameter(P_TINT, Color(0.28, 0.32, 0.22, 1.0))
					f.node.set_instance_shader_parameter(P_EMIS, Color(p.color.r, p.color.g, p.color.b, 0.5))
				"bomb":
					f.node.set_instance_shader_parameter(P_TINT, Color(0.18, 0.18, 0.2, 1.0))
					f.node.set_instance_shader_parameter(P_EMIS, Color(1.0, 0.3, 0.1, 0.6))
				_:
					f.node.set_instance_shader_parameter(P_TINT, Color(0.72, 0.72, 0.76, 1.0))
					f.node.set_instance_shader_parameter(P_EMIS, Color(1.0, 0.5, 0.15, 0.7))
			p.fx = f
			_place_proj_visual(p)
	# marcador de alvo no chão para artilharia (aviso "incoming")
	if p.kind == "artillery" and _vis(p.goal) and _fx.size() < MAX_FX:
		var ring := _ring_fx(Vector3(p.goal.x, GROUND_Y, p.goal.z), 2.4, 2.0, p.dur + 0.1, Color(1.0, 0.3, 0.2, 0.75), 0.78, 0.05, 2.0, 1.2)
		if ring != null:
			ring.i0 = 2
			p.marker = ring


func _place_proj_visual(p: Proj) -> void:
	var f := p.fx
	if f == null or f.node == null or not is_instance_valid(f.node):
		return
	var n := f.node
	match p.kind:
		"plasma":
			var s := 0.85 + 0.15 * sin(p.t * 40.0)
			n.global_transform = Transform3D(Basis.from_scale(Vector3(s, s, s)), p.pos)
		"rocket", "missile":
			n.global_transform = Transform3D(_body_basis(p.dir, Vector3(0.24, 0.5, 0.24)), p.pos)
		"artillery":
			n.global_transform = Transform3D(_body_basis(p.dir, Vector3(0.36, 0.55, 0.36)), p.pos)
		"shell":
			_place_beam(n, p.pos - p.dir * 2.4, p.pos + p.dir * 0.4, 0.3)
		"grenade":
			p.tumble += 0.4
			n.global_transform = Transform3D(Basis(Vector3(0.3, 1.0, 0.2).normalized(), p.tumble) * Basis.from_scale(Vector3(0.34, 0.34, 0.34)), p.pos)
		"bomb":
			n.global_transform = Transform3D(_body_basis(p.dir, Vector3(0.4, 0.55, 0.4)), p.pos)


func _release_proj_visual(p: Proj) -> void:
	if p.fx != null:
		if p.fx.node != null:
			_release(p.fx.mk, p.fx.node)
			p.fx.node = null
		p.fx = null
	if p.marker != null:
		p.marker.t = p.marker.dur
		p.marker = null


## Projétil genérico (habilidades/poderes). kind: "rocket" | "plasma" | "shell" | "artillery" | "grenade" | "bomb" | "pod".
## on_impact(pos: Vector3) é chamado na chegada (no passo de física, exatamente uma vez). target (opcional) para guiar.
## arc > 0 = parábola (altura máx). A explosão de impacto (tamanho automático por tipo) é desenhada aqui:
## o chamador não precisa desenhar a explosão (use launch_ex com impact_size = 0 para suprimi-la).
func launch(origin: Vector3, target_pos: Vector3, kind: String, speed: float, on_impact: Callable, target: Entity = null, arc: float = 0.0, color: Color = Color(1, 0.7, 0.3)) -> void:
	launch_ex(origin, target_pos, kind, speed, on_impact, target, arc, color, -1.0)


## Igual a launch(), com controle do tamanho da explosão de impacto (-1 = automático por tipo, 0 = sem explosão).
func launch_ex(origin: Vector3, target_pos: Vector3, kind: String, speed: float, on_impact: Callable, target: Entity, arc: float, color: Color, impact_size: float) -> void:
	if kind == "pod":
		var dl := maxf(origin.distance_to(target_pos) / maxf(speed, 1.0), 0.8) if speed > 0.0 else 1.2
		var land_cb := func() -> void:
			if on_impact.is_valid():
				on_impact.call(target_pos)
		drop_pod(target_pos, dl, color, land_cb)
		return
	var p := Proj.new()
	p.weapon_mode = false
	p.kind = kind
	p.color = color
	p.cb = on_impact
	p.impact_size = impact_size
	p.pos = origin
	p.start = origin
	p.goal = target_pos
	p.arc = arc
	var tvalid := target != null and is_instance_valid(target) and target.alive
	if tvalid:
		p.target = target
		p.goal = target.get_aim_point() if kind in ["rocket", "plasma", "shell"] else target_pos
		p.track = kind in ["rocket", "plasma", "shell"]
		p.hit_r = clampf(target.radius * 0.7, 0.0, 3.5)
	else:
		p.track = false
	var dist := origin.distance_to(p.goal)
	var spd := speed
	match kind:
		"rocket":
			p.speed = spd if spd > 0.0 else 24.0
			p.turn = 4.5 if tvalid else 0.0
			p.accel = p.speed * 2.5
		"plasma":
			p.speed = spd if spd > 0.0 else 28.0
		"shell":
			p.speed = spd if spd > 0.0 else 60.0
		"artillery":
			p.speed = spd if spd > 0.0 else 32.0
			p.motion = M_ARC
			p.arc = arc if arc > 0.0 else clampf(dist * 0.5, 7.0, 30.0)
		"grenade":
			p.speed = spd if spd > 0.0 else 14.0
			p.motion = M_ARC
			p.arc = arc if arc > 0.0 else clampf(dist * 0.35, 2.5, 9.0)
		"bomb":
			p.motion = M_FALL
			var h := origin.y - p.goal.y
			if h < 3.0:
				p.start = Vector3(origin.x, p.goal.y + 22.0, origin.z)
				p.pos = p.start
				h = 22.0
			p.dur = maxf(sqrt(2.0 * h / 28.0), 0.3)
			p.speed = h / p.dur
		_:
			p.speed = spd if spd > 0.0 else 30.0
	if p.motion == M_DIRECT and arc > 0.0:
		p.motion = M_ARC
	if p.motion == M_ARC:
		p.dur = maxf(dist / maxf(p.speed, 1.0), 0.4)
	p.cur_speed = p.speed if p.accel <= 0.0 else p.speed * 0.35
	p.dir = (p.goal - origin).normalized() if dist > 0.01 else Vector3.DOWN
	if kind == "rocket" and p.turn > 0.0:
		p.dir = (p.dir + Vector3(randf_range(-0.3, 0.3), randf_range(0.3, 0.7), randf_range(-0.3, 0.3))).normalized()
	p.life_max = dist / maxf(p.speed, 1.0) * 2.6 + 1.2
	if _projs.size() >= MAX_PROJ:
		if on_impact.is_valid():
			on_impact.call(p.goal)
		return
	_start_proj(p, origin)


# --------------------------------------------------------------------------- física: projéteis e cápsulas

func _physics_process(delta: float) -> void:
	if not _projs.is_empty():
		var i := _projs.size() - 1
		while i >= 0:
			if i < _projs.size():
				var p: Proj = _projs[i]
				if _step_proj(p, delta):
					# swap-pop (a ordem não importa)
					var last := _projs.size() - 1
					if i != last:
						_projs[i] = _projs[last]
					_projs.pop_back()
			i -= 1
	if not _pods.is_empty():
		var j := _pods.size() - 1
		while j >= 0:
			if j < _pods.size():
				if _step_pod(_pods[j], delta):
					var last2 := _pods.size() - 1
					if j != last2:
						_pods[j] = _pods[last2]
					_pods.pop_back()
			j -= 1


## Retorna true quando o projétil terminou (impacto resolvido).
func _step_proj(p: Proj, delta: float) -> bool:
	var tvalid := false
	if p.target != null and is_instance_valid(p.target) and p.target.alive:
		tvalid = true
		if p.track:
			p.goal = p.target.get_aim_point()
	p.t += delta
	var hit := false
	var ipos := p.goal
	match p.motion:
		M_DIRECT:
			var to := p.goal - p.pos
			var d := to.length()
			p.cur_speed = minf(p.speed, p.cur_speed + p.accel * delta)
			var step := p.cur_speed * delta
			var hr := p.hit_r if tvalid else 0.0
			if d <= step + hr + 0.15 or p.t > p.life_max:
				hit = true
				ipos = p.pos + to.normalized() * maxf(d - hr, 0.0) if d > 0.001 else p.pos
			else:
				var want := to / d
				if p.turn <= 0.0:
					p.dir = want
				else:
					var ang := p.dir.angle_to(want)
					if ang > 0.0001:
						var tr := p.turn * (3.0 if d < 10.0 else 1.0)
						p.dir = p.dir.slerp(want, minf(1.0, tr * delta / ang)).normalized()
				p.pos += p.dir * step
		M_ARC:
			var u := clampf(p.t / p.dur, 0.0, 1.0)
			var np := p.start.lerp(p.goal, u) + Vector3(0.0, 4.0 * p.arc * u * (1.0 - u), 0.0)
			var mv := np - p.pos
			if mv.length_squared() > 0.0001:
				p.dir = mv.normalized()
			p.pos = np
			if u >= 1.0:
				hit = true
				ipos = p.goal
		M_FALL:
			var u2 := clampf(p.t / p.dur, 0.0, 1.0)
			var np2 := Vector3(lerpf(p.start.x, p.goal.x, u2), lerpf(p.start.y, p.goal.y, u2 * u2), lerpf(p.start.z, p.goal.z, u2))
			var mv2 := np2 - p.pos
			if mv2.length_squared() > 0.0001:
				p.dir = mv2.normalized()
			p.pos = np2
			if u2 >= 1.0:
				hit = true
				ipos = p.goal
	if hit:
		_finish_proj(p, ipos)
		return true
	if not _headless:
		_proj_visual_step(p, delta)
	return false


## Atualização visual de cada passo: posição do corpo, rastros, marcador.
func _proj_visual_step(p: Proj, delta: float) -> void:
	if p.fx != null:
		_place_proj_visual(p)
	if p.marker != null:
		p.marker.a = Vector3(p.goal.x, GROUND_Y, p.goal.z)
	if _add == null or (p.fx == null and p.marker == null):
		return
	var step := p.cur_speed * delta if p.motion == M_DIRECT else 0.4
	p.trail += step
	match p.kind:
		"plasma":
			if p.trail >= 0.45:
				p.trail = 0.0
				_padd(p.pos, _rv() * 0.4, 0.28, 0.75, 0.1, Color(p.color.r, p.color.g, p.color.b, 0.7), Color(p.color.r, p.color.g, p.color.b, 0.0))
		"rocket", "missile":
			_padd(p.pos - p.dir * 0.5, -p.dir * 2.0, 0.14, 0.55, 0.12, Color(1.0, 0.75, 0.35, 0.95), Color(1.0, 0.25, 0.05, 0.0))
			if p.trail >= 0.55:
				p.trail = 0.0
				_psmoke(p.pos - p.dir * 0.7, _rv() * 0.3, 0.9, 0.5, 1.7, Color(0.7, 0.7, 0.72, 0.4), Color(0.4, 0.4, 0.42, 0.0), 0.0, 0.5)
		"artillery":
			if p.trail >= 0.8:
				p.trail = 0.0
				_psmoke(p.pos - p.dir * 0.6, _rv() * 0.3, 1.1, 0.4, 1.4, Color(0.75, 0.75, 0.78, 0.3), Color(0.5, 0.5, 0.52, 0.0), 0.0, 0.4)
		"shell":
			if p.trail >= 3.0:
				p.trail = 0.0
				_padd(p.pos, Vector3.ZERO, 0.18, 0.5, 0.1, Color(1.0, 0.7, 0.35, 0.5), Color(1.0, 0.4, 0.1, 0.0))
		"grenade":
			pass
		"bomb":
			if p.trail >= 1.2:
				p.trail = 0.0
				_psmoke(p.pos + Vector3(0.0, 0.6, 0.0), _rv() * 0.2, 0.7, 0.3, 0.9, Color(0.6, 0.6, 0.6, 0.25), Color(0.4, 0.4, 0.4, 0.0))


## Resolve o impacto: dano (se arma) ou callback (se habilidade) + visual.
func _finish_proj(p: Proj, pos: Vector3) -> void:
	_release_proj_visual(p)
	if p.weapon_mode:
		var tgt: Entity = null
		if p.target != null and is_instance_valid(p.target) and p.target.alive:
			tgt = p.target
		var atk: Entity = null
		if p.attacker != null and is_instance_valid(p.attacker):
			atk = p.attacker
		var had_shield := false
		var tcls := C.UClass.BUILDING
		if tgt != null:
			had_shield = tgt.shield > 0.5 and not bool(p.weapon.get("ignore_shield", false))
			tcls = tgt.uclass
		CombatRules.apply_hit(game, atk, tgt, pos, p.damage, p.weapon, p.atk_owner, p.atk_class)
		if not _headless and _vis(pos):
			_impact_visual(pos, p.color, float(p.weapon.get("splash", 0.0)), had_shield, tcls, p.kind)
	else:
		if not _headless and _vis(pos):
			var sz := p.impact_size
			if sz < 0.0:
				match p.kind:
					"grenade":
						sz = 1.0
					"rocket":
						sz = 0.9
					"plasma":
						sz = 0.0
					"shell":
						sz = 1.1
					"artillery":
						sz = 1.8
					"bomb":
						sz = 2.0
					_:
						sz = 1.0
			if p.kind == "plasma" and p.impact_size < 0.0:
				_plasma_burst(pos, p.color)
			elif sz > 0.0:
				_boom(pos, sz, p.color.lerp(Color(1.0, 0.6, 0.25), 0.5) if p.kind == "plasma" else Color(1.0, 0.6, 0.25), true)
		if p.cb.is_valid():
			p.cb.call(pos)


# --------------------------------------------------------------------------- API: efeitos básicos

func explosion(pos: Vector3, size: float = 1.0, color: Color = Color(1.0, 0.6, 0.25)) -> void:
	if not _vis(pos):
		return
	_boom(pos, size, color, true)


## Explosão completa (clarão, bola de fogo, fumaça, faíscas, onda no chão, luz, som, tremor).
func _boom(pos: Vector3, size: float, color: Color, sound: bool) -> void:
	if _add == null:
		return
	var s := clampf(size, 0.25, 6.0)
	var k := _lod()
	var hot := color.lerp(Color(1.0, 0.95, 0.75), 0.45)
	_padd(pos + Vector3(0.0, 0.25 * s, 0.0), Vector3.ZERO, 0.16, 2.2 * s, 4.8 * s, Color(1.0, 0.95, 0.8, 0.95), Color(hot.r, hot.g * 0.7, hot.b * 0.5, 0.0))
	var n := mini(maxi(2, roundi(6.0 * s * k)), 26)
	for i in n:
		var d := _rdir_up(0.1)
		var sp := randf_range(1.2, 4.2) * sqrt(s)
		var sz := randf_range(1.1, 1.9) * s
		_padd(pos + d * 0.25 * s, d * sp, randf_range(0.32, 0.62), sz, sz * 1.9, Color(hot.r, hot.g, hot.b, 0.85), Color(color.r * 0.35, color.g * 0.12, color.b * 0.05, 0.0), -0.8, 1.5)
	var n2 := mini(maxi(1, roundi(3.5 * s * k)), 14)
	for i in n2:
		var sz2 := randf_range(1.0, 1.6) * s
		_psmoke(pos + Vector3(randf_range(-0.5, 0.5) * s, 0.3 * s, randf_range(-0.5, 0.5) * s), Vector3(randf_range(-1.0, 1.0) * 0.8 * s, randf_range(0.8, 2.0), randf_range(-1.0, 1.0) * 0.8 * s), randf_range(0.9, 1.7) * (0.7 + 0.3 * s), sz2, sz2 * 2.8, Color(0.22, 0.2, 0.19, 0.55), Color(0.08, 0.08, 0.08, 0.0), -0.15, 0.9)
	var n3 := mini(maxi(2, roundi(7.0 * s * k)), 18)
	for i in n3:
		var d3 := _rdir_up(0.05)
		_padd(pos + Vector3(0.0, 0.2, 0.0), d3 * randf_range(5.0, 13.0) * sqrt(s), randf_range(0.3, 0.7), 0.2, 0.08, Color(1.0, 0.85, 0.45, 1.0), Color(1.0, 0.3, 0.1, 0.0), 16.0, 0.3, 6.0)
	if s >= 0.9:
		_ring_fx(Vector3(pos.x, GROUND_Y, pos.z), 0.6 * s, 3.4 * s, 0.38, Color(hot.r, hot.g, hot.b, 0.8), 0.7, 0.0, 0.0, 0.0)
	if s >= 1.1 and k > 0.5 and _recent_flash <= 0.0:
		_flash_light(pos + Vector3(0.0, 1.5, 0.0), Color(1.0, 0.7, 0.4), 7.0 * s, 2.6 * s, 0.28)
		_recent_flash = 0.06
	if sound:
		_sfx("explosion_big" if s >= 1.7 else "explosion_small", pos)
	if s >= 2.0:
		_shake(pos, minf(0.1 * s, 0.45), 0.25)


func shockwave(pos: Vector3, radius: float, color: Color, duration: float = 0.5) -> void:
	if not _vis(pos):
		return
	var g := Vector3(pos.x, GROUND_Y, pos.z)
	_ring_fx(g, radius * 0.12, radius, duration, Color(color.r, color.g, color.b, 0.9), 0.82, 0.0, 0.0, 0.0)
	_ring_fx(g, radius * 0.05, radius * 0.7, duration * 0.8, Color(color.r, color.g, color.b, 0.5), 0.9, 0.06, 0.0, 0.0)
	if radius >= 4.0 and _add != null:
		var n := _cnt(radius * 1.5)
		for i in mini(n, 28):
			var ang := randf() * TAU
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			_psmoke(g + dir * radius * 0.15, dir * radius / maxf(duration, 0.2) * 0.6 + Vector3(0.0, 0.6, 0.0), duration * 1.4, radius * 0.07, radius * 0.16, Color(0.7, 0.62, 0.52, 0.3), Color(0.6, 0.55, 0.48, 0.0), 0.0, 1.5)


func beam(from: Vector3, to: Vector3, color: Color, duration: float = 0.15, width: float = 0.25) -> void:
	if _headless or (not _vis(from) and not _vis(to)):
		return
	# feixes contínuos (chamados todo frame) atualizam o feixe existente em vez de empilhar nós
	for f in _fx:
		if f.type == T_BEAM and f.a.distance_squared_to(from) < 0.4 and f.b.distance_squared_to(to) < 1.0 and f.t < f.dur * 0.7:
			f.a = from
			f.b = to
			f.t = minf(f.t, f.dur * 0.25)
			f.dur = maxf(duration, 0.05)
			if f.t - f.f2 > 0.09 or f.t < f.f2:
				f.f2 = f.t
				_beam_end_spark(to, color)
			return
	if _fx.size() >= MAX_FX:
		return
	var n := _acquire(MK_BEAM)
	if n == null:
		return
	var f := _new_fx(T_BEAM, maxf(duration, 0.05))
	f.node = n
	f.mk = MK_BEAM
	f.a = from
	f.b = to
	f.c = color
	f.f0 = width
	_tint(n, Color(color.r, color.g, color.b, 1.0))
	_params(n, Vector4(0.0 if width < 0.3 else 0.35, 0.0, 1.0, 0.0))
	_place_beam(n, from, to, width)
	_beam_end_spark(to, color)


func _beam_end_spark(pos: Vector3, color: Color) -> void:
	if _add == null:
		return
	_padd(pos, Vector3.ZERO, 0.14, 1.1, 0.4, Color(color.r, color.g, color.b, 0.9), Color(color.r, color.g, color.b, 0.0))
	for i in mini(_cnt(2.0), 3):
		var d := _rdir_up(0.1)
		_padd(pos, d * randf_range(3.0, 8.0), randf_range(0.15, 0.35), 0.14, 0.06, Color(color.r, color.g, color.b, 1.0), Color(color.r, color.g, color.b, 0.0), 12.0, 0.2, 5.0)


func tracer(from: Vector3, to: Vector3, color: Color, width: float = 0.08) -> void:
	if _headless or (not _vis(from) and not _vis(to)) or _fx.size() >= MAX_FX:
		return
	var dist := from.distance_to(to)
	if dist < 0.1:
		return
	var n := _acquire(MK_BEAM)
	if n == null:
		return
	var f := _new_fx(T_TRACER, clampf(dist / 150.0, 0.04, 0.18))
	f.node = n
	f.mk = MK_BEAM
	f.a = from
	f.b = to
	f.c = color
	f.f0 = width
	f.f1 = minf(dist * 0.6, 7.0)
	_tint(n, Color(color.r, color.g, color.b, 1.0))
	_params(n, Vector4(0.0, 1.0, 1.0, 0.0))
	n.visible = false


func muzzle_flash(pos: Vector3, color: Color) -> void:
	if _add == null or not _vis(pos):
		return
	var hot := color.lerp(Color(1.0, 1.0, 0.85), 0.5)
	_padd(pos, Vector3.ZERO, 0.075, 1.0, 0.45, Color(hot.r, hot.g, hot.b, 0.95), Color(color.r, color.g, color.b, 0.0))
	if _lod() > 0.5:
		var d := _rdir_up(0.0)
		_padd(pos, d * randf_range(4.0, 9.0), 0.12, 0.12, 0.05, Color(hot.r, hot.g, hot.b, 1.0), Color(color.r, color.g, color.b, 0.0), 0.0, 0.0, 4.0)


func hit_spark(pos: Vector3, color: Color, on_shield: bool = false) -> void:
	if _add == null or not _vis(pos):
		return
	if on_shield:
		_shield_bubble(pos, color)
		return
	var hot := color.lerp(Color(1.0, 1.0, 0.9), 0.5)
	_padd(pos, Vector3.ZERO, 0.1, 0.9, 0.3, Color(hot.r, hot.g, hot.b, 0.9), Color(color.r, color.g, color.b, 0.0))
	for i in mini(_cnt(4.0), 6):
		var d := _rdir_up(0.1)
		_padd(pos, d * randf_range(3.0, 8.0), randf_range(0.18, 0.4), 0.16, 0.06, Color(hot.r, hot.g, hot.b, 1.0), Color(color.r, color.g, color.b, 0.0), 14.0, 0.3, 5.0)


## Bolha de escudo azulada que se expande no ponto de impacto.
func _shield_bubble(pos: Vector3, color: Color) -> void:
	var cyan := Color(0.45, 0.8, 1.0).lerp(color, 0.25)
	var n := _acquire(MK_ORB)
	if n != null and _fx.size() < MAX_FX:
		var f := _new_fx(T_ORB, 0.22)
		f.node = n
		f.mk = MK_ORB
		f.a = pos
		f.c = Color(cyan.r, cyan.g, cyan.b, 0.95)
		f.f0 = 0.8
		f.f1 = 2.4
		f.i0 = 1
		_params(n, Vector4(1.0, 1.0, 0.0, 0.0))
		_tint(n, f.c)
		n.global_transform = Transform3D(Basis.from_scale(Vector3(f.f0, f.f0, f.f0)), pos)
	elif n != null:
		_release(MK_ORB, n)
	if _add != null:
		for i in mini(_cnt(4.0), 5):
			var d := _rdir_up(0.1)
			_padd(pos, d * randf_range(2.0, 6.0), randf_range(0.2, 0.4), 0.14, 0.05, Color(cyan.r, cyan.g, cyan.b, 1.0), Color(cyan.r, cyan.g, cyan.b, 0.0), 8.0, 0.4, 5.0)


func _plasma_burst(pos: Vector3, color: Color) -> void:
	if _add == null:
		return
	var n := _acquire(MK_ORB)
	if n != null and _fx.size() < MAX_FX:
		var f := _new_fx(T_ORB, 0.25)
		f.node = n
		f.mk = MK_ORB
		f.a = pos
		f.c = Color(color.r, color.g, color.b, 1.0)
		f.f0 = 1.2
		f.f1 = 3.4
		f.i0 = 0
		_params(n, Vector4(1.2, 0.0, 0.0, 0.0))
		_tint(n, f.c)
		n.global_transform = Transform3D(Basis.from_scale(Vector3(f.f0, f.f0, f.f0)), pos)
	elif n != null:
		_release(MK_ORB, n)
	for i in mini(_cnt(6.0), 8):
		var d := _rdir_up(0.0)
		_padd(pos, d * randf_range(2.0, 7.0), randf_range(0.2, 0.5), 0.5, 0.1, Color(color.r, color.g, color.b, 0.9), Color(color.r, color.g, color.b, 0.0), 2.0, 1.0, 1.0)
	_ring_fx(Vector3(pos.x, GROUND_Y, pos.z), 0.4, 2.2, 0.3, Color(color.r, color.g, color.b, 0.7), 0.7, 0.0, 0.0, 0.0)


# --------------------------------------------------------------------------- API: anéis, zonas, telegrafia

## Anel plano animado (r0 -> r1). ease: i0 (0 linear, 1 saída suave). Retorna o Fx (ou null).
func _ring_fx(pos: Vector3, r0: float, r1: float, dur: float, color: Color, inner: float, fill: float, style: float, spin: float) -> Fx:
	if _headless or _fx.size() >= MAX_FX:
		return null
	var n := _acquire(MK_RING)
	if n == null:
		return null
	var f := _new_fx(T_RING, maxf(dur, 0.05))
	f.node = n
	f.mk = MK_RING
	f.a = pos
	f.c = color
	f.f0 = r0
	f.f1 = r1
	f.i0 = 1
	_params(n, Vector4(inner, fill, style, spin))
	_tint(n, color)
	n.global_transform = Transform3D(Basis.from_scale(Vector3(r0, 1.0, r0)), pos)
	return f


## Área persistente no chão (anel + preenchimento translúcido) que some após `duration`. Retorna o nó
## (o chamador pode movê-lo ou liberá-lo; duration <= 0 => dura até o chamador liberar).
func zone(pos: Vector3, radius: float, color: Color, duration: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Zone"
	add_child(root)
	root.global_position = pos
	var f := _new_fx(T_ZONE, duration if duration > 0.0 else 1.0e9)
	f.node = root
	f.f0 = radius
	f.c = color
	f.f1 = duration
	if not _headless and _inited and not _meshes.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Fill"
		mi.mesh = _meshes[MK_ZONE]
		mi.material_override = _mats[MK_ZONE]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0.0, 0.07, 0.0)
		mi.scale = Vector3(radius, 1.0, radius)
		root.add_child(mi)
		mi.set_instance_shader_parameter(P_TINT, Color(color.r, color.g, color.b, 0.0))
		mi.set_instance_shader_parameter(P_PARAMS, Vector4(0.17, 0.05, 0.0, 0.0))
		f.extra = mi
	return root


## Feixe do céu + explosão após `delay` (visual apenas; o dano é do chamador).
func orbital_strike(pos: Vector3, radius: float, delay: float, color: Color) -> void:
	if not _vis(pos) or _fx.size() >= MAX_FX:
		return
	var g := Vector3(pos.x, GROUND_Y, pos.z)
	var dl := maxf(delay, 0.3)
	# telegrafia: anel externo tracejado girando + anel que converge
	var r1 := _ring_fx(g, radius, radius, dl + 0.35, Color(color.r, color.g, color.b, 0.0), 0.9, 0.14, 1.0, 0.8)
	if r1 != null:
		r1.i0 = 3
		r1.f2 = 0.8
	var r2 := _ring_fx(g, radius * 1.7, radius * 0.25, dl, Color(color.r, color.g, color.b, 0.9), 0.88, 0.0, 0.0, 0.0)
	if r2 != null:
		r2.i0 = 3
	var f := _new_fx(T_ORBITAL, dl + 0.6)
	f.a = pos
	f.c = color
	f.f0 = radius
	f.f1 = dl
	f.i0 = 0


## Cápsula caindo do céu (visual); chama on_land() ao tocar o chão após `delay` (exatamente uma vez, no passo de física).
func drop_pod(pos: Vector3, delay: float, color: Color, on_land: Callable = Callable()) -> void:
	var f := Fx.new()
	f.type = T_LINGER
	f.dur = maxf(delay, 0.05)
	f.a = pos
	f.c = color
	f.cb = on_land
	f.f0 = 70.0
	_pods.append(f)
	if _headless or not _vis(pos) or _fx.size() >= MAX_FX:
		return
	f.mk = MK_CONE
	f.node = _acquire(MK_CONE)
	if f.node != null:
		f.node.set_instance_shader_parameter(P_TINT, Color(0.22, 0.24, 0.28, 1.0))
		f.node.set_instance_shader_parameter(P_EMIS, Color(color.r, color.g, color.b, 0.9))
		f.node.global_transform = Transform3D(Basis.from_scale(Vector3(1.8, 2.6, 1.8)), pos + Vector3(0.0, 70.0, 0.0))
	f.extra = null
	var ring := _ring_fx(Vector3(pos.x, GROUND_Y, pos.z), 2.8, 2.8, f.dur + 0.1, Color(color.r, color.g, color.b, 0.0), 0.8, 0.12, 1.0, 1.0)
	if ring != null:
		ring.i0 = 3
		ring.f2 = 1.0
	_sfx("power_spawn", pos, -6.0)


func _step_pod(f: Fx, delta: float) -> bool:
	f.t += delta
	var u := clampf(f.t / f.dur, 0.0, 1.0)
	var y := lerpf(f.f0, 0.0, u * u)
	if f.node != null and is_instance_valid(f.node):
		var ppos := Vector3(f.a.x, y + 1.3, f.a.z)
		f.node.global_transform = Transform3D(Basis.from_scale(Vector3(1.8, 2.6, 1.8)), ppos)
		if _add != null and u < 1.0:
			var c := f.c
			_padd(ppos + Vector3(0.0, 1.6, 0.0), Vector3(0.0, 2.0, 0.0), 0.35, 1.6, 0.4, Color(1.0, 0.8, 0.5, 0.8), Color(c.r, c.g * 0.4, 0.1, 0.0))
			_psmoke(ppos + Vector3(0.0, 2.6, 0.0), _rv() * 0.5, 0.9, 1.0, 2.6, Color(0.55, 0.52, 0.5, 0.35), Color(0.3, 0.3, 0.3, 0.0), 0.0, 0.8)
	if f.t < f.dur:
		return false
	# pouso: a callback é chamada exatamente uma vez
	if f.cb.is_valid():
		f.cb.call()
	f.cb = Callable()
	if f.node != null and is_instance_valid(f.node):
		var land := Vector3(f.a.x, 0.0, f.a.z)
		_boom(land, 1.0, Color(1.0, 0.65, 0.3), false)
		shockwave(land, 5.0, f.c, 0.5)
		_shake(land, 0.3, 0.3)
		_sfx("explosion_small", land)
		f.node.global_transform = Transform3D(Basis.from_scale(Vector3(1.8, 2.6, 1.8)), land + Vector3(0.0, 1.3, 0.0))
		var l := _new_fx(T_LINGER, 1.6)
		l.node = f.node
		l.mk = MK_CONE
		l.a = land
		l.f0 = 1.0
	return true


# --------------------------------------------------------------------------- API: textos, marcadores, cone, teleporte

func floating_text(pos: Vector3, text: String, color: Color = Color.WHITE) -> void:
	if _headless or not _vis(pos) or _fx.size() >= MAX_FX or _labels_live >= MAX_LABELS:
		return
	var l: Label3D = null
	while not _labels_free.is_empty():
		var cand = _labels_free.pop_back()
		if is_instance_valid(cand):
			l = cand
			break
	if l == null:
		l = Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = true
		l.fixed_size = true
		l.shaded = false
		l.double_sided = true
		l.font = MenuStyle.display(500, 108)
		l.font_size = 46
		l.pixel_size = 0.0009
		l.outline_size = 9
		l.render_priority = 10
		l.outline_render_priority = 9
		add_child(l)
	_labels_live += 1
	l.visible = true
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0.0, 0.01, 0.03, 0.7)
	l.global_position = pos + Vector3(0.0, 1.0, 0.0)
	var f := _new_fx(T_TEXT, 1.4)
	f.node = l
	f.a = l.global_position
	f.c = color


## Feedback de clique de ordem (anel que encolhe). attack=true vermelho; senão verde.
func order_marker(pos: Vector3, attack: bool = false) -> void:
	if _headless:
		return
	var col := Color(1.0, 0.25, 0.2, 0.95) if attack else Color(0.35, 1.0, 0.5, 0.9)
	var f := _ring_fx(Vector3(pos.x, GROUND_Y + 0.05, pos.z), 2.1, 0.8, 0.45, col, 0.8, 0.0, 2.0 if attack else 0.0, 0.0)
	if f != null:
		f.i0 = 1
	_ring_fx(Vector3(pos.x, GROUND_Y + 0.05, pos.z), 0.25, 0.45, 0.45, Color(col.r, col.g, col.b, 0.8), 0.0, 1.0, 0.0, 0.0)


## Cone visual (lança-chamas/ácido/rajada): partículas/chamas saindo de origin na direção dir (XZ),
## comprimento length e abertura angle_deg, por duration s. Apenas visual.
func cone(origin: Vector3, dir: Vector3, length: float, angle_deg: float, color: Color, duration: float = 0.3) -> void:
	if _add == null or not _vis(origin) or _fx.size() >= MAX_FX:
		return
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length_squared() < 0.0001:
		return
	var f := _new_fx(T_CONE, maxf(duration, 0.05))
	f.a = origin
	f.b = d.normalized()
	f.c = color
	f.f0 = length
	f.f1 = deg_to_rad(angle_deg) * 0.5


## Efeito de teletransporte/blink (origem e destino).
func teleport_flash(pos: Vector3, color: Color) -> void:
	if _headless or not _vis(pos):
		return
	var g := Vector3(pos.x, GROUND_Y, pos.z)
	_ring_fx(g, 0.5, 3.0, 0.4, Color(color.r, color.g, color.b, 0.9), 0.78, 0.2, 0.0, 0.0)
	var n := _acquire(MK_BEAM)
	if n != null and _fx.size() < MAX_FX:
		var f := _new_fx(T_COLUMN, 0.4)
		f.node = n
		f.mk = MK_BEAM
		f.a = pos
		f.c = color
		f.f0 = 2.2
		_tint(n, Color(color.r, color.g, color.b, 1.0))
		_params(n, Vector4(0.0, 0.0, 1.0, 0.0))
		_place_beam(n, pos, pos + Vector3(0.0, 14.0, 0.0), 2.2)
	elif n != null:
		_release(MK_BEAM, n)
	if _add != null:
		_padd(pos + Vector3(0.0, 1.0, 0.0), Vector3.ZERO, 0.25, 2.6, 4.2, Color(1.0, 1.0, 1.0, 0.8), Color(color.r, color.g, color.b, 0.0))
		for i in mini(_cnt(14.0), 16):
			var a := randf() * TAU
			var r := randf_range(0.4, 1.6)
			_padd(pos + Vector3(cos(a) * r, 0.1, sin(a) * r), Vector3(0.0, randf_range(4.0, 9.0), 0.0), randf_range(0.3, 0.6), 0.2, 0.07, Color(color.r, color.g, color.b, 1.0), Color(color.r, color.g, color.b, 0.0), 0.0, 0.0, 5.0)
	_sfx("teleport", pos)


# --------------------------------------------------------------------------- API: morte

## Efeito de morte conforme a classe (infantaria: poeira/faíscas; veículo: explosão + destroço temporário;
## aeronave: queda + explosão; estrutura: grande explosão + detritos + fumaça).
func death_effect(e: Entity) -> void:
	if _headless or e == null or not is_instance_valid(e) or e.has_meta("no_death_fx"):
		return
	var pos := e.global_position
	if not _vis(pos):
		return
	if e.kind == C.Kind.NEUTRAL:
		_death_neutral(pos)
		return
	if e.has_meta("recycled"):
		_death_recycled(e, pos)
		return
	if e.kind == C.Kind.BUILDING or e.kind == C.Kind.HUB or e.kind == C.Kind.TURRET or e.uclass == C.UClass.BUILDING:
		_death_building(e, pos)
		return
	match e.uclass:
		C.UClass.AIRCRAFT:
			_death_air(e, pos)
		C.UClass.VEHICLE:
			_death_vehicle(e, pos)
		_:
			_death_infantry(e, pos)


func _death_neutral(pos: Vector3) -> void:
	if _add == null:
		return
	for i in _cnt(8.0):
		var d := _rdir_up(0.2)
		_padd(pos + Vector3(0.0, 0.8, 0.0), d * randf_range(2.0, 5.0), randf_range(0.3, 0.6), 0.25, 0.05, Color(1.0, 0.9, 0.4, 1.0), Color(1.0, 0.6, 0.1, 0.0), 6.0, 0.5, 4.0)


## Prédio reciclado: poeira e centelhas, sem explosão.
func _death_recycled(e: Entity, pos: Vector3) -> void:
	if _smoke == null:
		return
	var r := clampf(e.radius, 1.0, 6.0)
	for i in _cnt(r * 3.0):
		var a := randf() * TAU
		var rr := randf_range(0.2, 0.9) * r
		_psmoke(pos + Vector3(cos(a) * rr, 0.4, sin(a) * rr), Vector3(cos(a), 0.9, sin(a)) * randf_range(0.5, 1.4), randf_range(0.8, 1.4), r * 0.25, r * 0.7, Color(0.62, 0.56, 0.48, 0.45), Color(0.55, 0.5, 0.45, 0.0), 0.0, 0.8)
	_ring_fx(Vector3(pos.x, GROUND_Y, pos.z), r * 0.3, r * 1.4, 0.45, Color(0.7, 0.9, 1.0, 0.6), 0.8, 0.0, 0.0, 0.0)


func _death_infantry(e: Entity, pos: Vector3) -> void:
	if _add == null:
		return
	var r := clampf(e.radius, 0.6, 2.2)
	var robot := e.faction_id == "vs"
	for i in _cnt(3.0 + r * 2.0):
		var a := randf() * TAU
		var rr := randf_range(0.0, 0.7) * r
		_psmoke(pos + Vector3(cos(a) * rr, 0.3, sin(a) * rr), Vector3(randf_range(-0.5, 0.5), randf_range(0.5, 1.3), randf_range(-0.5, 0.5)), randf_range(0.6, 1.0), 0.5 * r, 1.6 * r, Color(0.56, 0.49, 0.41, 0.5), Color(0.45, 0.4, 0.35, 0.0), 0.0, 0.9)
	var sc := Color(1.0, 0.85, 0.35) if robot else Color(1.0, 0.45, 0.2)
	for i in mini(_cnt(5.0), 7):
		var d := _rdir_up(0.2)
		_padd(pos + Vector3(0.0, 0.8, 0.0), d * randf_range(2.5, 7.0), randf_range(0.2, 0.45), 0.14, 0.05, Color(sc.r, sc.g, sc.b, 1.0), Color(sc.r, sc.g * 0.4, sc.b * 0.2, 0.0), 12.0, 0.3, 5.0)
	_padd(pos + Vector3(0.0, 0.9, 0.0), Vector3.ZERO, 0.12, 1.0 * r, 1.8 * r, Color(1.0, 0.8, 0.5, 0.6), Color(1.0, 0.4, 0.1, 0.0))
	_sfx("death_infantry", pos)


func _death_vehicle(e: Entity, pos: Vector3) -> void:
	var r := clampf(e.radius, 0.8, 4.0)
	var s := clampf(0.8 + r * 0.5, 1.0, 3.0)
	var center := pos + Vector3(0.0, maxf(e.height, 1.0) * 0.5, 0.0)
	_boom(center, s, Color(1.0, 0.58, 0.22), false)
	_blasts(pos, r * 0.6, maxf(e.height, 1.5), 2, 0.16, s * 0.55)
	_debris(center, r, _cnt(4.0 + r * 1.5), Color(0.18, 0.18, 0.2), 1.0)
	_make_wreck(e, MODEL_WRECK)
	_column(pos + Vector3(0.0, 0.8, 0.0), 5.0, 10.0, 6.0, 1.0)
	_sfx("death_vehicle", pos)
	_shake(pos, 0.15 + 0.08 * s, 0.25)


func _death_air(e: Entity, pos: Vector3) -> void:
	var r := clampf(e.radius, 1.0, 5.0)
	_boom(pos, clampf(0.6 + r * 0.2, 0.8, 1.6), Color(1.0, 0.55, 0.2), false)
	_debris(pos, r * 0.8, _cnt(4.0), Color(0.2, 0.2, 0.22), 1.0)
	if not _make_wreck(e, MODEL_AIR):
		_boom(Vector3(pos.x, 0.5, pos.z), 1.3, Color(1.0, 0.55, 0.2), false)
	_sfx("death_vehicle", pos)


func _death_building(e: Entity, pos: Vector3) -> void:
	var big := e.kind == C.Kind.HUB
	var r := clampf(e.radius, 1.2, 9.0)
	var h := clampf(e.height, 2.5, 14.0)
	var s := clampf(r * 0.5, 1.4, 4.5) * (1.3 if big else 1.0)
	var center := pos + Vector3(0.0, h * 0.4, 0.0)
	_boom(center, s, Color(1.0, 0.6, 0.25), false)
	shockwave(pos, r * (2.6 if big else 1.9), Color(1.0, 0.72, 0.4), 0.6)
	_blasts(pos, r * 0.8, h, (8 if big else 3 + int(r * 0.6)), 0.13, s * 0.55)
	_debris(center, r, _cnt(10.0 + r * 2.0), Color(0.22, 0.21, 0.2), 1.3 if big else 1.0)
	_column(pos + Vector3(0.0, h * 0.3, 0.0), 8.0 if big else 6.0, 14.0, 9.0 if big else 6.0, clampf(r * 0.25, 1.0, 2.2))
	_make_wreck(e, MODEL_COLLAPSE)
	_add_scorch(pos, r * 1.5)
	_sfx("death_building", pos)
	_shake(pos, 0.9 if big else 0.5, 1.1 if big else 0.7)


## Sequência de explosões menores ao redor (estruturas/veículos).
func _blasts(pos: Vector3, spread: float, height: float, count: int, interval: float, size: float) -> void:
	if _fx.size() >= MAX_FX or count <= 0:
		return
	var f := _new_fx(T_BLASTS, interval * float(count) + 0.05)
	f.a = pos
	f.f0 = spread
	f.f1 = height
	f.f2 = interval
	f.f3 = size
	f.i0 = count
	f.t = 0.0


## Detritos balísticos (caixas escuras).
func _debris(center: Vector3, spread: float, count: int, color: Color, speed_mult: float) -> void:
	if _headless:
		return
	for i in mini(count, 18):
		if _fx.size() >= MAX_FX:
			return
		var n := _acquire(MK_BOX)
		if n == null:
			return
		var f := _new_fx(T_DEBRIS, randf_range(1.2, 2.2))
		f.node = n
		f.mk = MK_BOX
		var ang := randf() * TAU
		f.a = center + Vector3(cos(ang), 0.0, sin(ang)) * randf() * spread * 0.4
		f.b = Vector3(cos(ang) * randf_range(2.0, 7.0), randf_range(5.0, 12.0), sin(ang) * randf_range(2.0, 7.0)) * speed_mult
		f.f0 = randf_range(0.25, 0.7)
		f.f1 = randf_range(3.0, 9.0)
		f.f2 = randf() * TAU
		f.tf = Transform3D(Basis(_rv().normalized(), randf() * TAU), Vector3.ZERO)
		var shade := randf_range(0.7, 1.3)
		n.set_instance_shader_parameter(P_TINT, Color(color.r * shade, color.g * shade, color.b * shade, 1.0))
		n.set_instance_shader_parameter(P_EMIS, Color(1.0, 0.4, 0.1, 0.35))
		n.global_transform = Transform3D(f.tf.basis.scaled(Vector3.ONE * f.f0), f.a)


## Coluna de fumaça (e fogo no início) por `dur` s.
func _column(pos: Vector3, dur_s: float, smoke_rate: float, fire_dur: float, size: float) -> void:
	if _fx.size() >= MAX_FX:
		return
	var f := _new_fx(T_EMITTER, dur_s)
	f.a = pos
	f.f0 = smoke_rate
	f.f1 = minf(fire_dur, dur_s) * 0.5
	f.f3 = size


func _add_scorch(pos: Vector3, radius: float) -> void:
	if _headless:
		return
	while _scorches.size() >= MAX_SCORCH:
		var old: Fx = _scorches.pop_front()
		old.t = old.dur
	var n := _acquire(MK_ZONE)
	if n == null:
		return
	var f := _new_fx(T_SCORCH, 28.0)
	f.node = n
	f.mk = MK_ZONE
	f.a = Vector3(pos.x, 0.05, pos.z)
	f.f0 = radius
	n.set_instance_shader_parameter(P_PARAMS, Vector4(0.85, 0.0, 1.0, 0.0))
	n.set_instance_shader_parameter(P_TINT, Color(0.02, 0.02, 0.02, 0.0))
	n.global_transform = Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), f.a)
	_scorches.append(f)


## Reaproveita o modelo da entidade como destroço escurecido. Retorna false se não havia modelo.
func _make_wreck(e: Entity, mode: int) -> bool:
	var m: Node3D = e.model
	if m == null or not is_instance_valid(m) or not m.is_inside_tree():
		return false
	if _fx.size() >= MAX_FX:
		return false
	while _wrecks.size() >= MAX_WRECKS:
		var old: Fx = _wrecks.pop_front()
		old.t = maxf(old.t, old.dur - 0.05)
	m.reparent(self, true)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	var f := _new_fx(T_MODEL, 9.0)
	f.node = m
	f.i0 = mode
	f.tf = m.global_transform
	f.a = m.global_position
	f.f0 = maxf(e.height, 1.0)
	f.f1 = randf_range(-1.0, 1.0)
	f.f2 = randf_range(-1.0, 1.0)
	_collect_meshes(m, f.meshes)
	for mi in f.meshes:
		(mi as MeshInstance3D).material_overlay = _burnt_mat
	match mode:
		MODEL_COLLAPSE:
			f.dur = 11.0 if e.kind == C.Kind.HUB else 8.5
		MODEL_AIR:
			var v: Variant = e.get("velocity")
			var hv := Vector3.ZERO
			if v is Vector3:
				hv = Vector3(v.x, 0.0, v.z) * 0.7
			f.b = hv + Vector3(randf_range(-1.5, 1.5), 0.0, randf_range(-1.5, 1.5))
			f.f3 = randf_range(3.0, 7.0) * (1.0 if randf() > 0.5 else -1.0)
			f.dur = 12.0
		_:
			f.dur = 9.0
	_wrecks.append(f)
	return true


func _collect_meshes(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_collect_meshes(c, out)


# --------------------------------------------------------------------------- atualização visual

func _process(delta: float) -> void:
	if _recent_flash > 0.0:
		_recent_flash -= delta
	if _add != null:
		_add.step(delta)
		_smoke.step(delta)
	if _fx.is_empty():
		return
	var i := _fx.size() - 1
	while i >= 0:
		if i < _fx.size():
			var f: Fx = _fx[i]
			if _update_fx(f, delta):
				_end_fx(f)
				var last := _fx.size() - 1
				if i != last:
					_fx[i] = _fx[last]
				_fx.pop_back()
		i -= 1


## Libera os recursos do efeito (nós devolvidos ao pool).
func _end_fx(f: Fx) -> void:
	match f.type:
		T_TEXT:
			if f.node != null and is_instance_valid(f.node):
				f.node.visible = false
				_labels_free.append(f.node)
			_labels_live = maxi(_labels_live - 1, 0)
		T_LIGHT:
			if f.node != null and is_instance_valid(f.node):
				f.node.visible = false
				_lights_free.append(f.node)
			_lights_live = maxi(_lights_live - 1, 0)
		T_ZONE:
			if f.node != null and is_instance_valid(f.node):
				f.node.queue_free()
		T_MODEL:
			if f.node != null and is_instance_valid(f.node):
				f.node.queue_free()
			_wrecks.erase(f)
		T_SCORCH:
			if f.node != null:
				_release(f.mk, f.node)
			_scorches.erase(f)
		T_LINGER:
			if f.node != null and f.mk >= 0:
				_release(f.mk, f.node)
		_:
			if f.node != null and f.mk >= 0:
				_release(f.mk, f.node)
	f.node = null


## Retorna true quando o efeito terminou.
func _update_fx(f: Fx, delta: float) -> bool:
	if f.type == T_ZONE:
		return _u_zone(f, delta)
	f.t += delta
	if f.t >= f.dur and f.type != T_MODEL:
		return true
	match f.type:
		T_BEAM:
			_u_beam(f)
		T_TRACER:
			_u_tracer(f)
		T_RING:
			_u_ring(f)
		T_ORB:
			_u_orb(f)
		T_CONE:
			_u_cone(f, delta)
		T_TEXT:
			_u_text(f, delta)
		T_ORBITAL:
			_u_orbital(f)
		T_EMITTER:
			_u_emitter(f, delta)
		T_DEBRIS:
			_u_debris(f, delta)
		T_MODEL:
			return _u_model(f, delta)
		T_BLASTS:
			_u_blasts(f)
		T_LIGHT:
			_u_light(f)
		T_SCORCH:
			_u_scorch(f)
		T_COLUMN:
			_u_column(f)
	return false


func _u_zone(f: Fx, delta: float) -> bool:
	if f.node == null or not is_instance_valid(f.node) or f.node.is_queued_for_deletion():
		return true
	f.t += delta
	if f.f1 > 0.0 and f.t >= f.f1:
		f.node.queue_free()
		return true
	if f.extra != null and is_instance_valid(f.extra):
		var a := minf(f.t / 0.3, 1.0)
		if f.f1 > 0.0:
			a = minf(a, clampf((f.f1 - f.t) / 0.6, 0.0, 1.0))
		var pulse := 0.92 + 0.08 * sin(f.t * 4.0)
		f.extra.set_instance_shader_parameter(P_TINT, Color(f.c.r, f.c.g, f.c.b, a * f.c.a * pulse))
	return false


func _u_beam(f: Fx) -> void:
	if f.node == null:
		return
	var u := f.t / f.dur
	_tint(f.node, Color(f.c.r, f.c.g, f.c.b, 1.0 - u * u))
	_place_beam(f.node, f.a, f.b, f.f0 * (1.0 - 0.5 * u))


func _u_tracer(f: Fx) -> void:
	if f.node == null:
		return
	var dist := f.a.distance_to(f.b)
	var u := f.t / f.dur
	var along := u * (dist + f.f1)
	var head := minf(along, dist)
	var tail := maxf(along - f.f1, 0.0)
	var dir := (f.b - f.a) / dist
	_place_beam(f.node, f.a + dir * tail, f.a + dir * head, f.f0)


func _u_ring(f: Fx) -> void:
	if f.node == null:
		return
	var u := clampf(f.t / f.dur, 0.0, 1.0)
	var e := u
	if f.i0 == 1:
		e = 1.0 - (1.0 - u) * (1.0 - u)
	var r := lerpf(f.f0, f.f1, e)
	var alpha := f.c.a
	match f.i0:
		2:
			# marcador de artilharia: pulsa
			alpha *= 0.55 + 0.45 * sin(f.t * 14.0)
			f.node.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), f.a)
			_tint(f.node, Color(f.c.r, f.c.g, f.c.b, alpha))
			return
		3:
			# telegrafia: surge e some no final
			alpha = minf(u * 4.0, 1.0) * (1.0 - clampf((u - 0.85) / 0.15, 0.0, 1.0)) * 0.9
		_:
			alpha *= (1.0 - u) * (1.0 - u * 0.5)
	f.node.global_transform = Transform3D(Basis.from_scale(Vector3(r, 1.0, r)), f.a)
	_tint(f.node, Color(f.c.r, f.c.g, f.c.b, alpha))


func _u_orb(f: Fx) -> void:
	if f.node == null:
		return
	var u := clampf(f.t / f.dur, 0.0, 1.0)
	var e := 1.0 - (1.0 - u) * (1.0 - u)
	var s := lerpf(f.f0, f.f1, e)
	f.node.global_transform = Transform3D(Basis.from_scale(Vector3(s, s, s)), f.a)
	_tint(f.node, Color(f.c.r, f.c.g, f.c.b, f.c.a * (1.0 - u) * (1.0 - u)))


func _u_cone(f: Fx, delta: float) -> void:
	if _add == null:
		return
	f.f2 += delta * 110.0 * _lod()
	var base := f.b
	var col := f.c
	var hot := col.lerp(Color(1.0, 0.95, 0.7), 0.45)
	while f.f2 >= 1.0:
		f.f2 -= 1.0
		var life := randf_range(0.26, 0.4)
		var ang := f.f1 * randf_range(-1.0, 1.0) * randf_range(0.4, 1.0)
		var dir := base.rotated(Vector3.UP, ang)
		var speed := f.f0 / life * randf_range(0.55, 1.0)
		var vel := dir * speed + Vector3(0.0, randf_range(0.2, 1.4), 0.0)
		_padd(f.a + dir * randf_range(0.5, 1.2), vel, life, 0.45, randf_range(1.3, 2.2), Color(hot.r, hot.g, hot.b, 0.85), Color(col.r * 0.45, col.g * 0.12, col.b * 0.05, 0.0), -0.5, 0.4)
	f.f3 += delta * 14.0 * _lod()
	while f.f3 >= 1.0:
		f.f3 -= 1.0
		var dir2 := base.rotated(Vector3.UP, f.f1 * randf_range(-0.7, 0.7))
		var dist := f.f0 * randf_range(0.5, 1.0)
		_psmoke(f.a + dir2 * dist + Vector3(0.0, 0.5, 0.0), Vector3(0.0, randf_range(0.8, 1.6), 0.0) + dir2 * 1.0, randf_range(0.7, 1.1), 0.8, 2.2, Color(0.2, 0.18, 0.17, 0.4), Color(0.1, 0.1, 0.1, 0.0), 0.0, 0.6)


func _u_text(f: Fx, delta: float) -> void:
	var l := f.node as Label3D
	if l == null or not is_instance_valid(l):
		return
	var u := f.t / f.dur
	f.a.y += (2.2 * (1.0 - u) + 0.3) * delta
	l.global_position = f.a
	var alpha := 1.0 - clampf((u - 0.55) / 0.45, 0.0, 1.0)
	var pop := 1.0 + 0.5 * clampf(1.0 - f.t / 0.12, 0.0, 1.0)
	l.scale = Vector3(pop, pop, pop)
	l.modulate = Color(f.c.r, f.c.g, f.c.b, f.c.a * alpha)
	l.outline_modulate = Color(0.0, 0.0, 0.0, 0.85 * alpha)


## Linha do tempo do ataque orbital: anéis (já criados) -> feixe -> impacto -> dissipação.
func _u_orbital(f: Fx) -> void:
	var dl := f.f1
	var radius := f.f0
	var col := f.c
	var sky := f.a + Vector3(0.0, 90.0, 0.0)
	if f.i0 == 0 and f.t >= dl - 0.4:
		f.i0 = 1
		var n := _acquire(MK_BEAM)
		if n != null:
			f.node = n
			f.mk = MK_BEAM
			_params(n, Vector4(0.25, 0.0, 1.0, 0.0))
		_sfx("power_strike", f.a)
	if f.i0 == 1:
		if f.node != null:
			var g := clampf((f.t - (dl - 0.4)) / 0.4, 0.0, 1.0)
			var w := lerpf(0.4, radius * 0.45, g * g)
			_tint(f.node, Color(col.r, col.g, col.b, 0.35 + 0.65 * g))
			_place_beam(f.node, sky, f.a, w)
		if f.t >= dl:
			f.i0 = 2
			_boom(f.a, clampf(radius * 0.4, 1.2, 5.0), col.lerp(Color(1.0, 0.6, 0.25), 0.5), true)
			shockwave(f.a, radius * 1.3, col, 0.6)
			_shake(f.a, 0.7, 0.7)
			_flash_light(f.a + Vector3(0.0, 2.0, 0.0), col, radius * 2.0, 5.0, 0.5)
	if f.i0 == 2 and f.node != null:
		var u := clampf((f.t - dl) / 0.5, 0.0, 1.0)
		_tint(f.node, Color(col.r, col.g, col.b, 1.0 - u))
		_place_beam(f.node, sky, f.a, lerpf(radius * 0.45, radius * 0.1, u))


func _u_emitter(f: Fx, delta: float) -> void:
	if _smoke == null:
		return
	var u := f.t / f.dur
	var k := (1.0 - u) * _lod()
	f.f2 += delta * f.f0 * k
	var s := f.f3
	while f.f2 >= 1.0:
		f.f2 -= 1.0
		_psmoke(f.a + Vector3(randf_range(-0.6, 0.6) * s, randf_range(0.0, 0.5), randf_range(-0.6, 0.6) * s), Vector3(randf_range(-0.3, 0.3), randf_range(1.4, 2.6), randf_range(-0.3, 0.3)), randf_range(1.6, 2.6), 0.9 * s, 3.0 * s, Color(0.1, 0.09, 0.09, 0.55), Color(0.18, 0.17, 0.17, 0.0), 0.0, 0.25)
	if f.t < f.f1 * 2.0 and _add != null:
		f.b.x += delta * 18.0 * _lod() * (1.0 - f.t / (f.f1 * 2.0))
		while f.b.x >= 1.0:
			f.b.x -= 1.0
			_padd(f.a + Vector3(randf_range(-0.7, 0.7) * s, randf_range(0.0, 0.6), randf_range(-0.7, 0.7) * s), Vector3(randf_range(-0.4, 0.4), randf_range(1.5, 3.0), randf_range(-0.4, 0.4)), randf_range(0.35, 0.6), 1.0 * s, 0.2 * s, Color(1.0, 0.6, 0.2, 0.8), Color(0.8, 0.15, 0.03, 0.0), -0.5, 0.6)


func _u_debris(f: Fx, delta: float) -> void:
	if f.node == null:
		return
	f.b.y -= 20.0 * delta
	f.a += f.b * delta
	var sz := f.f0
	if f.a.y < sz * 0.4:
		f.a.y = sz * 0.4
		if absf(f.b.y) > 1.5:
			f.b.y = -f.b.y * 0.35
			f.b.x *= 0.6
			f.b.z *= 0.6
		else:
			f.b = Vector3.ZERO
			f.f1 = 0.0
	f.tf = Transform3D(Basis(Vector3(0.4, 1.0, 0.3).normalized(), f.f1 * delta) * f.tf.basis, Vector3.ZERO)
	var u := f.t / f.dur
	var shrink := 1.0 - clampf((u - 0.7) / 0.3, 0.0, 1.0)
	f.node.global_transform = Transform3D(f.tf.basis.orthonormalized().scaled(Vector3.ONE * sz * shrink), f.a)
	if u < 0.35 and _smoke != null and randf() < 0.35:
		_psmoke(f.a, Vector3(0.0, 0.5, 0.0), 0.6, 0.4, 1.0, Color(0.25, 0.23, 0.22, 0.4), Color(0.15, 0.15, 0.15, 0.0))


func _u_blasts(f: Fx) -> void:
	var due := mini(int(f.t / f.f2) + 1, f.i0)
	while f.i1 < due:
		f.i1 += 1
		var a := randf() * TAU
		var r := randf() * f.f0
		var p := f.a + Vector3(cos(a) * r, randf_range(0.2, 1.0) * f.f1, sin(a) * r)
		_boom(p, f.f3 * randf_range(0.7, 1.2), Color(1.0, 0.55, 0.2), f.i1 % 2 == 0)


func _u_light(f: Fx) -> void:
	var l := f.node as OmniLight3D
	if l == null or not is_instance_valid(l):
		return
	var u := f.t / f.dur
	l.light_energy = f.f0 * (1.0 - u) * (1.0 - u)


func _u_scorch(f: Fx) -> void:
	if f.node == null:
		return
	var a := minf(f.t / 0.6, 1.0) * (1.0 - clampf((f.t - (f.dur - 6.0)) / 6.0, 0.0, 1.0)) * 0.7
	f.node.set_instance_shader_parameter(P_TINT, Color(0.02, 0.02, 0.02, a))


func _u_column(f: Fx) -> void:
	if f.node == null:
		return
	var u := f.t / f.dur
	_tint(f.node, Color(f.c.r, f.c.g, f.c.b, (1.0 - u) * (1.0 - u)))
	_place_beam(f.node, f.a, f.a + Vector3(0.0, 14.0, 0.0), f.f0 * (1.0 - 0.7 * u))


## Destroços/modelos reaproveitados: hop do veículo, colapso da estrutura, queda da aeronave.
func _u_model(f: Fx, delta: float) -> bool:
	var m := f.node
	if m == null or not is_instance_valid(m):
		return true
	if f.t >= f.dur:
		return true
	var fade_len := 3.0
	var fade := clampf((f.t - (f.dur - fade_len)) / fade_len, 0.0, 1.0)
	var sink := fade * 1.2
	match f.i0:
		MODEL_WRECK:
			var hop := 0.0
			var tilt := 0.0
			if f.t < 0.5:
				var k := f.t / 0.5
				hop = 1.1 * sin(PI * k)
				tilt = k
			else:
				tilt = 1.0
			var b := Basis(Vector3(f.f1, 0.0, f.f2).normalized() if (absf(f.f1) + absf(f.f2)) > 0.01 else Vector3.RIGHT, 0.12 * tilt)
			m.global_transform = Transform3D(b * f.tf.basis, f.a + Vector3(0.0, hop - sink, 0.0))
		MODEL_COLLAPSE:
			var k2 := clampf(f.t / 1.4, 0.0, 1.0)
			var e2 := 1.0 - (1.0 - k2) * (1.0 - k2)
			var shake := (1.0 - k2) * 0.15
			var sc := lerpf(1.0, 0.45, e2)
			var b2 := Basis(Vector3(f.f1, 0.0, f.f2).normalized() if (absf(f.f1) + absf(f.f2)) > 0.01 else Vector3.RIGHT, 0.1 * e2) * f.tf.basis.scaled_local(Vector3(1.0, sc, 1.0))
			m.global_transform = Transform3D(b2, f.a + Vector3(randf_range(-shake, shake), -f.f0 * 0.3 * e2 - sink, randf_range(-shake, shake)))
		MODEL_AIR:
			if f.i1 == 0:
				f.b.y -= 24.0 * delta
				f.a += f.b * delta
				var pitch := minf(f.t * 1.4, 1.0) * 0.9
				var bb := f.tf.basis * Basis.from_euler(Vector3(pitch, 0.0, f.f3 * f.t))
				m.global_transform = Transform3D(bb, f.a)
				if _add != null:
					_padd(f.a, Vector3(0.0, 1.0, 0.0), 0.3, 1.1, 0.3, Color(1.0, 0.7, 0.3, 0.8), Color(0.9, 0.2, 0.05, 0.0))
					_psmoke(f.a, _rv() * 0.4, 1.1, 0.9, 2.4, Color(0.12, 0.11, 0.11, 0.55), Color(0.2, 0.2, 0.2, 0.0), 0.0, 0.6)
				if f.a.y <= 0.45 or f.t > 3.5:
					f.i1 = 1
					f.a.y = 0.45
					f.dur = f.t + 7.0
					var land := Vector3(f.a.x, 0.0, f.a.z)
					_boom(land, 1.7, Color(1.0, 0.55, 0.2), true)
					shockwave(land, 5.5, Color(1.0, 0.7, 0.4), 0.5)
					_shake(land, 0.4, 0.4)
					_column(land + Vector3(0.0, 0.8, 0.0), 5.0, 9.0, 5.0, 1.0)
					_add_scorch(land, 3.2)
					f.tf = m.global_transform
			else:
				m.global_transform = Transform3D(f.tf.basis, f.a - Vector3(0.0, sink, 0.0))
	if fade > 0.0:
		for mi in f.meshes:
			if is_instance_valid(mi):
				(mi as MeshInstance3D).transparency = fade
	return false
