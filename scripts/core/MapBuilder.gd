class_name MapBuilder
extends Node3D
## Constrói o mapa visual + obstáculos de navegação a partir do dicionário do mapa.
## OWNER: agente world-nav.
##
## Responsabilidades:
##  - Terreno: chão (PlaneMesh grande) com ShaderMaterial de bioma (res://assets/materials/terrain.gdshader)
##    que inclui amostragem da névoa. Uniforms OBRIGATÓRIOS do shader (o FogOfWar os define):
##      uniform sampler2D fog_texture;   // R: 0 = inexplorado, ~0.5 = explorado, 1 = visível
##      uniform bool fog_enabled;
##      uniform vec2 map_min;            // canto mínimo XZ do mapa (metros)
##      uniform vec2 map_size;           // tamanho XZ do mapa (metros)
##  - Borda do mapa: penhascos/rochas decorativos fora da área jogável (border_props: sempre visíveis).
##  - Obstáculos de map_def.obstacles (rochas, cristais, destroços, penhascos) com modelos (Models.create_prop)
##    e bloqueio no Pathfinder (set_blocked_circle / set_blocked_rect).
##  - Decoração sem colisão (pedrinhas, plantas) — sem bloquear navegação, nunca sobre bases.
##  - Ambiente por bioma: céu, névoa atmosférica, cor/ângulo do sol, luz ambiente (apply_environment).

const GROUND_EXTEND := 90.0
const DECOR_MIN_DIST_START := 30.0
const DECOR_MIN_DIST_EXPANSION := 24.0
const DECOR_MIN_DIST_POINT := 10.0
const SHADER_PATH := "res://assets/materials/terrain.gdshader"

## Paleta e ambiente por bioma. Cores do chão: a/b = tons base, c = manchas, d = detalhe/rachaduras,
## glow = emissivo (lava, bioluminescência), edge = linha de energia da borda, fog = tom da névoa inexplorada.
const BIOMES := {
	"desert": {
		"id": 0, "a": Color(0.60, 0.40, 0.25), "b": Color(0.49, 0.31, 0.20), "c": Color(0.70, 0.54, 0.37),
		"d": Color(0.30, 0.18, 0.12), "glow": Color(1.0, 0.5, 0.2), "edge": Color(1.0, 0.62, 0.28),
		"fog": Color(0.50, 0.28, 0.15), "bump": 1.0,
		"sky_top": Color(0.30, 0.46, 0.68), "sky_horizon": Color(0.86, 0.66, 0.48),
		"ground_bottom": Color(0.30, 0.20, 0.14), "ground_horizon": Color(0.72, 0.52, 0.38),
		"ambient": Color(0.78, 0.66, 0.58), "ambient_energy": 0.55,
		"sun_color": Color(1.0, 0.92, 0.80), "sun_energy": 1.25, "sun_rot": Vector3(-52.0, 38.0, 0.0),
		"fog_color": Color(0.46, 0.32, 0.24), "fog_density": 0.0007,
	},
	"ice": {
		"id": 1, "a": Color(0.44, 0.51, 0.60), "b": Color(0.24, 0.38, 0.56), "c": Color(0.35, 0.44, 0.56),
		"d": Color(0.70, 0.80, 0.92), "glow": Color(0.5, 0.9, 1.0), "edge": Color(0.45, 0.85, 1.0),
		"fog": Color(0.12, 0.2, 0.32), "bump": 1.0,
		"sky_top": Color(0.28, 0.5, 0.8), "sky_horizon": Color(0.78, 0.88, 0.96),
		"ground_bottom": Color(0.35, 0.45, 0.58), "ground_horizon": Color(0.72, 0.82, 0.92),
		"ambient": Color(0.66, 0.76, 0.92), "ambient_energy": 0.5,
		"sun_color": Color(0.92, 0.96, 1.0), "sun_energy": 1.0, "sun_rot": Vector3(-48.0, 30.0, 0.0),
		"fog_color": Color(0.30, 0.38, 0.50), "fog_density": 0.0007,
	},
	"volcanic": {
		"id": 2, "a": Color(0.15, 0.13, 0.14), "b": Color(0.24, 0.19, 0.18), "c": Color(0.33, 0.28, 0.27),
		"d": Color(0.1, 0.08, 0.08), "glow": Color(1.0, 0.36, 0.06), "edge": Color(1.0, 0.42, 0.12),
		"fog": Color(0.30, 0.08, 0.03), "bump": 1.2,
		"sky_top": Color(0.14, 0.08, 0.10), "sky_horizon": Color(0.62, 0.24, 0.12),
		"ground_bottom": Color(0.08, 0.05, 0.05), "ground_horizon": Color(0.45, 0.18, 0.10),
		"ambient": Color(0.78, 0.50, 0.42), "ambient_energy": 0.62,
		"sun_color": Color(1.0, 0.70, 0.52), "sun_energy": 1.2, "sun_rot": Vector3(-38.0, 32.0, 0.0),
		"fog_color": Color(0.24, 0.09, 0.05), "fog_density": 0.0010,
	},
	"jungle": {
		"id": 3, "a": Color(0.10, 0.34, 0.30), "b": Color(0.07, 0.24, 0.28), "c": Color(0.26, 0.16, 0.38),
		"d": Color(0.85, 0.25, 0.75), "glow": Color(0.2, 1.0, 0.8), "edge": Color(0.3, 1.0, 0.8),
		"fog": Color(0.04, 0.16, 0.16), "bump": 1.0,
		"sky_top": Color(0.10, 0.22, 0.34), "sky_horizon": Color(0.36, 0.62, 0.58),
		"ground_bottom": Color(0.05, 0.14, 0.14), "ground_horizon": Color(0.22, 0.46, 0.44),
		"ambient": Color(0.58, 0.80, 0.78), "ambient_energy": 0.68,
		"sun_color": Color(0.88, 1.0, 0.92), "sun_energy": 1.05, "sun_rot": Vector3(-56.0, 28.0, 0.0),
		"fog_color": Color(0.10, 0.24, 0.24), "fog_density": 0.0010,
	},
	"lunar": {
		"id": 4, "a": Color(0.50, 0.50, 0.52), "b": Color(0.38, 0.38, 0.41), "c": Color(0.60, 0.60, 0.62),
		"d": Color(0.20, 0.20, 0.24), "glow": Color(0.6, 0.8, 1.0), "edge": Color(0.55, 0.78, 1.0),
		"fog": Color(0.10, 0.12, 0.18), "bump": 1.4,
		"sky_top": Color(0.01, 0.01, 0.03), "sky_horizon": Color(0.07, 0.08, 0.13),
		"ground_bottom": Color(0.02, 0.02, 0.03), "ground_horizon": Color(0.10, 0.10, 0.14),
		"ambient": Color(0.50, 0.56, 0.72), "ambient_energy": 0.50,
		"sun_color": Color(1.0, 0.98, 0.94), "sun_energy": 1.45, "sun_rot": Vector3(-40.0, 34.0, 0.0),
		"fog_color": Color(0.08, 0.09, 0.14), "fog_density": 0.0004,
	},
}

## Pesos de decoração por bioma: [tipo, peso]. Plantas só na selva; cristais em gelo/lunar/selva.
const DECOR_TABLE := {
	"desert": [["rock_small", 74], ["debris", 7], ["wreck", 2]],
	"ice": [["rock_small", 46], ["crystal", 30], ["debris", 5], ["wreck", 1]],
	"volcanic": [["rock_small", 76], ["debris", 7], ["wreck", 2]],
	"jungle": [["plant", 54], ["crystal", 14], ["rock_small", 24], ["debris", 3]],
	"lunar": [["rock_small", 68], ["crystal", 8], ["debris", 8], ["wreck", 2]],
}

var game: Game = null
var map_def: Dictionary = {}
var biome: String = "desert"
## Retângulo jogável no plano XZ: position = (min_x, min_z), size = (largura, profundidade).
var bounds: Rect2 = Rect2(-100, -100, 200, 200)
## Visuais de props/obstáculos/decoração (o FogOfWar esconde os que estão em células inexploradas p/ o jogador local).
var props: Array[Node3D] = []
## Penhascos/rochas da borda (fora da área jogável): não entram em `props`, ficam sempre visíveis.
var border_props: Array[Node3D] = []
## Obstáculos de navegação criados: [{"type", "pos": Vector2, "radius"/"size", "rot"}] (útil p/ minimapa/IA).
var obstacles: Array[Dictionary] = []

var _ground: MeshInstance3D = null
var _ground_mat: ShaderMaterial = null
var _decor_root: Node3D = null
var _prop_root: Node3D = null
var _border_root: Node3D = null


## Constrói tudo. Chamado por Game.setup_match DEPOIS de game.pathfinder.setup().
func build(p_game: Game, p_map_def: Dictionary) -> void:
	game = p_game
	map_def = p_map_def
	biome = str(map_def.get("biome", "desert"))
	if not BIOMES.has(biome):
		biome = "desert"
	var size: Vector2 = map_def.get("size", Vector2(240, 240))
	bounds = Rect2(-size * 0.5, size)
	_clear()
	var base_seed: int = int(map_def.get("seed", 1))
	_build_ground(size, base_seed)
	_prop_root = Node3D.new()
	_prop_root.name = "Obstacles"
	add_child(_prop_root)
	_decor_root = Node3D.new()
	_decor_root.name = "Decor"
	add_child(_decor_root)
	_border_root = Node3D.new()
	_border_root.name = "Border"
	add_child(_border_root)
	_build_obstacles(base_seed)
	_build_border(base_seed)
	_scatter_decor(base_seed)


func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	props.clear()
	border_props.clear()
	obstacles.clear()
	_ground = null
	_ground_mat = null


func get_ground_material() -> ShaderMaterial:
	return _ground_mat


## Altura do chão (mapa plano: 0).
func get_ground_height(_pos: Vector3) -> float:
	return 0.0


func clamp_to_bounds(pos: Vector3, margin: float = 2.0) -> Vector3:
	var m: float = minf(margin, minf(bounds.size.x, bounds.size.y) * 0.45)
	return Vector3(clampf(pos.x, bounds.position.x + m, bounds.end.x - m), pos.y, clampf(pos.z, bounds.position.y + m, bounds.end.y - m))


# ------------------------------------------------------------------ chão

func _build_ground(size: Vector2, base_seed: int) -> void:
	var cfg: Dictionary = BIOMES[biome]
	_ground = MeshInstance3D.new()
	_ground.name = "Ground"
	var pm := PlaneMesh.new()
	pm.size = size + Vector2(GROUND_EXTEND, GROUND_EXTEND) * 2.0
	pm.subdivide_width = 0
	pm.subdivide_depth = 0
	_ground.mesh = pm
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader: Shader = load(SHADER_PATH)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("fog_enabled", false)
	mat.set_shader_parameter("map_min", bounds.position)
	mat.set_shader_parameter("map_size", bounds.size)
	mat.set_shader_parameter("biome_id", int(cfg["id"]))
	mat.set_shader_parameter("col_a", cfg["a"])
	mat.set_shader_parameter("col_b", cfg["b"])
	mat.set_shader_parameter("col_c", cfg["c"])
	mat.set_shader_parameter("col_d", cfg["d"])
	mat.set_shader_parameter("col_glow", cfg["glow"])
	mat.set_shader_parameter("col_edge", cfg["edge"])
	mat.set_shader_parameter("fog_tint", cfg["fog"])
	mat.set_shader_parameter("bump_strength", float(cfg["bump"]))
	mat.set_shader_parameter("seed_offset", float(posmod(base_seed, 997)) * 0.37)
	_ground.material_override = mat
	_ground_mat = mat
	add_child(_ground)
	# Corpo estático para raios de física (seleção/mira no chão): camada 1 "Ground".
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(pm.size.x, 1.0, pm.size.y)
	cs.shape = box
	cs.position = Vector3(0.0, -0.5, 0.0)
	body.add_child(cs)
	add_child(body)


# ------------------------------------------------------------------ props

func _make_prop(kind: String, pseed: int) -> Node3D:
	var n: Node3D = Models.create_prop(kind, pseed, biome)
	if n == null:
		n = Node3D.new()
	return n


## AABB combinada das malhas do nó (no espaço local do próprio nó). Tamanho zero se não houver malhas.
func _measure(root: Node3D) -> AABB:
	var result := AABB()
	var has: bool = false
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var node: Node = item[0]
		var xf: Transform3D = item[1]
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node
			if mi.mesh != null:
				var bb: AABB = xf * mi.mesh.get_aabb()
				result = bb if not has else result.merge(bb)
				has = true
		for ch in node.get_children():
			if ch is Node3D:
				stack.append([ch, xf * (ch as Node3D).transform])
	return result


func _no_shadows(root: Node) -> void:
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in root.get_children():
		_no_shadows(ch)


func _build_obstacles(base_seed: int) -> void:
	var list: Array = map_def.get("obstacles", [])
	var pf: Pathfinder = game.pathfinder if game != null else null
	var idx: int = 0
	for o in list:
		var od: Dictionary = o
		var kind: String = str(od.get("type", "rock_large"))
		var pos2: Vector2 = od.get("pos", Vector2.ZERO)
		var center := Vector3(pos2.x, 0.0, pos2.y)
		var pseed: int = base_seed * 31 + idx * 7919 + 13
		var rrng := RandomNumberGenerator.new()
		rrng.seed = pseed
		var node: Node3D = _make_prop(kind, pseed)
		_prop_root.add_child(node)
		node.position = center
		var info: Dictionary = {"type": kind, "pos": pos2}
		var bb: AABB = _measure(node)
		var hx: float = bb.size.x * 0.5
		var hz: float = bb.size.z * 0.5
		var hy: float = bb.size.y
		if od.has("size"):
			# Retângulo (penhasco/parede): size = comprimento (X local) x espessura (Z local); rot = yaw.
			var sz: Vector2 = od["size"]
			var rot: float = float(od.get("rot", 0.0))
			var sx: float = (sz.x * 0.5) / maxf(hx, 0.05) if hx > 0.01 else 1.0
			var szz: float = (sz.y * 0.5) / maxf(hz, 0.05) if hz > 0.01 else 1.0
			var sy: float = clampf((sx + szz) * 0.5, 0.6, 1.25)
			if hy > 0.01:
				sy = minf(sy, 6.5 / hy)
			node.scale = Vector3(sx, sy, szz)
			node.rotation.y = rot
			if pf != null:
				pf.set_blocked_rect(center, sz * 0.5, rot, true)
			info["size"] = sz
			info["rot"] = rot
		else:
			var radius: float = float(od.get("radius", 4.0))
			var r0: float = maxf(hx, hz)
			var s: float = radius * 0.95 / r0 if r0 > 0.01 else 1.0
			s = clampf(s, 0.1, 20.0)
			var sy2: float = s
			var max_h: float = 2.4 * radius + 3.0
			if hy * s > max_h:
				sy2 = max_h / hy
			node.scale = Vector3(s, sy2, s)
			node.rotation.y = rrng.randf() * TAU
			if pf != null:
				pf.set_blocked_circle(center, radius, true)
			info["radius"] = radius
		props.append(node)
		obstacles.append(info)
		idx += 1


# ------------------------------------------------------------------ borda

func _build_border(base_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = base_seed * 17 + 5
	var hx: float = bounds.size.x * 0.5
	var hz: float = bounds.size.y * 0.5
	var ext: float = 28.0
	# Fileira 1: penhascos contínuos logo fora da borda
	for side in 4:
		var along_x: bool = side < 2
		var half_len: float = hx if along_x else hz
		var sgn: float = 1.0 if (side % 2 == 0) else -1.0
		var t: float = -half_len - ext
		while t < half_len + ext:
			var seg: float = rng.randf_range(20.0, 30.0)
			var thick: float = rng.randf_range(9.0, 14.0)
			var off: float = 4.5 + thick * 0.5 + rng.randf_range(-1.0, 1.5)
			var mid: float = t + seg * 0.5
			var pos: Vector3
			var rot: float
			if along_x:
				pos = Vector3(mid, 0.0, sgn * (hz + off))
				rot = 0.0
			else:
				pos = Vector3(sgn * (hx + off), 0.0, mid)
				rot = PI * 0.5
			_add_border_prop("cliff", rng, pos, rot, Vector2(seg * 1.05, thick), 0.0)
			t += seg * 0.92
	# Fileira 2: rochas grandes/altas mais atrás
	for side in 4:
		var along_x2: bool = side < 2
		var half_len2: float = hx if along_x2 else hz
		var sgn2: float = 1.0 if (side % 2 == 0) else -1.0
		var t2: float = -half_len2 - ext
		while t2 < half_len2 + ext:
			var rr: float = rng.randf_range(5.0, 9.0)
			var off2: float = rng.randf_range(16.0, 34.0)
			var pos2: Vector3
			if along_x2:
				pos2 = Vector3(t2, 0.0, sgn2 * (hz + off2))
			else:
				pos2 = Vector3(sgn2 * (hx + off2), 0.0, t2)
			_add_border_prop("rock_large", rng, pos2, rng.randf() * TAU, Vector2(rr, rr), rng.randf_range(1.2, 2.2))
			t2 += rng.randf_range(12.0, 20.0)


## size: para penhasco = (comprimento, espessura); para rocha = (raio, raio). tall > 0: fator extra de altura.
func _add_border_prop(kind: String, rng: RandomNumberGenerator, pos: Vector3, rot: float, size: Vector2, tall: float) -> void:
	var node: Node3D = _make_prop(kind, rng.randi())
	_border_root.add_child(node)
	node.position = pos
	node.rotation.y = rot
	var bb: AABB = _measure(node)
	var hx: float = bb.size.x * 0.5
	var hz: float = bb.size.z * 0.5
	var hy: float = bb.size.y
	if kind == "cliff":
		var sx: float = (size.x * 0.5) / hx if hx > 0.05 else 1.0
		var sz: float = (size.y * 0.5) / hz if hz > 0.05 else 1.0
		var sy: float = clampf((sx + sz) * 0.5, 0.8, 1.6)
		if hy > 0.01:
			sy = minf(sy, 9.0 / hy)
		node.scale = Vector3(sx, sy, sz)
	else:
		var r0: float = maxf(hx, hz)
		var s: float = size.x / r0 if r0 > 0.05 else 1.0
		var sy2: float = s * maxf(tall, 1.0)
		if hy > 0.01:
			sy2 = minf(sy2, 14.0 / hy)
		node.scale = Vector3(s, sy2, s)
	border_props.append(node)


# ------------------------------------------------------------------ decoração

func _scatter_decor(base_seed: int) -> void:
	var density: float = float(map_def.get("decor_density", 1.0))
	if density <= 0.0:
		return
	var table: Array = DECOR_TABLE.get(biome, DECOR_TABLE["desert"])
	var total_w: float = 0.0
	for e in table:
		total_w += float(e[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = base_seed * 7 + 99
	var area: float = bounds.size.x * bounds.size.y
	var target: int = clampi(int(area / 280.0 * density), 0, 700)
	# Zonas proibidas: [centro Vector2, raio]
	var zones: Array = []
	for s in map_def.get("start_sites", []):
		zones.append([_p2(s), DECOR_MIN_DIST_START])
	for s in map_def.get("expansion_sites", []):
		zones.append([_p2(s), DECOR_MIN_DIST_EXPANSION])
	for s in map_def.get("resource_nodes", []):
		zones.append([_p2(s), DECOR_MIN_DIST_POINT])
	for s in map_def.get("control_points", []):
		zones.append([_p2(s), DECOR_MIN_DIST_POINT])
	for s in map_def.get("crate_spawns", []):
		zones.append([_p2(s), DECOR_MIN_DIST_POINT])
	for s in map_def.get("wave_spawns", []):
		zones.append([_p2(s), 8.0])
	for o in obstacles:
		var orad: float = float(o.get("radius", 0.0))
		if o.has("size"):
			var osz: Vector2 = o["size"]
			orad = maxf(osz.x, osz.y) * 0.5
		zones.append([o["pos"], orad + 2.5])
	var placed: int = 0
	var attempts: int = target * 4
	var inner: Rect2 = bounds.grow(-4.0)
	while placed < target and attempts > 0:
		attempts -= 1
		var p := Vector2(rng.randf_range(inner.position.x, inner.end.x), rng.randf_range(inner.position.y, inner.end.y))
		var ok: bool = true
		for z in zones:
			var zc: Vector2 = z[0]
			var zr: float = float(z[1])
			if p.distance_squared_to(zc) < zr * zr:
				ok = false
				break
		if not ok:
			continue
		# Escolha ponderada do tipo
		var roll: float = rng.randf() * total_w
		var kind: String = str(table[0][0])
		for e in table:
			roll -= float(e[1])
			if roll <= 0.0:
				kind = str(e[0])
				break
		var node: Node3D = _make_prop(kind, rng.randi())
		_decor_root.add_child(node)
		node.position = Vector3(p.x, 0.0, p.y)
		node.rotation.y = rng.randf() * TAU
		var sc: float = rng.randf_range(0.65, 1.3)
		if kind == "wreck" or kind == "crystal":
			sc = rng.randf_range(0.8, 1.2)
		node.scale = Vector3(sc, sc * rng.randf_range(0.9, 1.15), sc)
		if kind == "rock_small" or kind == "debris" or kind == "plant":
			_no_shadows(node)
		props.append(node)
		placed += 1


static func _p2(entry: Variant) -> Vector2:
	if entry is Dictionary:
		var v: Vector2 = (entry as Dictionary).get("pos", Vector2.ZERO)
		return v
	if entry is Vector2:
		return entry
	return Vector2.ZERO


# ------------------------------------------------------------------ ambiente

## Aplica céu/névoa/sol do bioma.
func apply_environment(world_env: WorldEnvironment, sun: DirectionalLight3D) -> void:
	var cfg: Dictionary = BIOMES.get(biome, BIOMES["desert"])
	if world_env != null:
		var env := Environment.new()
		var sky := Sky.new()
		var sm := ProceduralSkyMaterial.new()
		sm.sky_top_color = cfg["sky_top"]
		sm.sky_horizon_color = cfg["sky_horizon"]
		sm.sky_curve = 0.18
		sm.ground_bottom_color = cfg["ground_bottom"]
		sm.ground_horizon_color = cfg["ground_horizon"]
		sm.ground_curve = 0.05
		sm.sun_angle_max = 25.0
		sm.sun_curve = 0.12
		sky.sky_material = sm
		sky.radiance_size = Sky.RADIANCE_SIZE_128
		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = cfg["ambient"]
		env.ambient_light_energy = float(cfg["ambient_energy"])
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_exposure = 1.0
		env.tonemap_white = 6.0
		env.glow_enabled = true
		env.glow_intensity = 0.7
		env.glow_strength = 1.0
		env.glow_bloom = 0.03
		env.glow_hdr_threshold = 1.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = cfg["fog_color"]
		env.fog_light_energy = 1.0
		env.fog_density = float(cfg["fog_density"])
		env.fog_sky_affect = 0.4
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.08
		env.adjustment_contrast = 1.05
		world_env.environment = env
	if sun != null:
		sun.light_color = cfg["sun_color"]
		sun.light_energy = float(cfg["sun_energy"])
		sun.rotation_degrees = cfg["sun_rot"]
		sun.shadow_enabled = true
		sun.shadow_opacity = 0.85
		sun.shadow_blur = 1.3
		sun.light_angular_distance = 0.6
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = 240.0
		sun.directional_shadow_blend_splits = true
		sun.shadow_normal_bias = 1.2
		sun.shadow_bias = 0.06
