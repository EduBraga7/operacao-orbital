class_name MenuBackground
extends SubViewportContainer
## Key art do menu (v2): cena cinematográfica em tempo real.
## Planície rochosa ao entardecer, gigante gasoso no céu, unidade-herói (Tanque Titã) em contraluz,
## coluna de unidades sumindo na névoa, poeira no ar, profundidade de campo e câmera respirando.
## Usa os modelos do jogo (Models) — quando chegarem GLBs melhores, a cena melhora sozinha.
## OWNER: ui-menus. Só visual; seguro em headless.

const SKY_SHADER := """
shader_type sky;
uniform vec3 zenith : source_color = vec3(0.006, 0.012, 0.030);
uniform vec3 horizon : source_color = vec3(0.22, 0.27, 0.36);
uniform vec3 sun_glow : source_color = vec3(1.0, 0.80, 0.60);
uniform vec3 planet_dir = vec3(0.50, 0.40, -0.77);
uniform float planet_r = 0.24;
float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon, zenith, pow(up, 0.28));
	col = mix(col, horizon * 0.55, smoothstep(0.0, -0.08, d.y));
	float sd = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += sun_glow * (pow(sd, 8.0) * 0.22 + pow(sd, 90.0) * 0.6 + pow(sd, 1400.0) * 14.0);
	// estrelas no alto
	vec2 sp = vec2(atan(d.x, d.z), asin(d.y)) * 260.0;
	float st = step(0.9965, h21(floor(sp))) * smoothstep(0.12, 0.5, up);
	col += vec3(0.85, 0.9, 1.0) * st * h21(floor(sp) + 3.1) * 1.6;
	// gigante gasoso
	vec3 pd = normalize(planet_dir);
	float a = acos(clamp(dot(d, pd), -1.0, 1.0));
	float disk = smoothstep(planet_r, planet_r - 0.002, a);
	vec3 rel = d - pd * dot(d, pd);
	vec3 ldir = normalize(LIGHT0_DIRECTION - pd * dot(LIGHT0_DIRECTION, pd));
	float lit = clamp(dot(normalize(rel + vec3(1e-5)), ldir) * (a / planet_r), -1.0, 1.0);
	float term = smoothstep(-0.25, 0.9, lit);
	float lat = dot(rel, normalize(vec3(-0.25, 1.0, 0.1))) / planet_r;
	float bands = 0.5 + 0.5 * sin(lat * 26.0 + sin(lat * 7.0) * 2.0);
	vec3 pcol = mix(vec3(0.42, 0.50, 0.60), vec3(0.78, 0.74, 0.68), bands * 0.6);
	pcol *= mix(0.025, 1.0, term);
	float limb = smoothstep(planet_r + 0.025, planet_r, a) * (1.0 - disk);
	col = mix(col, pcol, disk);
	col += vec3(0.45, 0.65, 1.0) * limb * (0.15 + 0.85 * term) * 0.55;
	COLOR = col;
}
"""

const GROUND_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform vec3 base : source_color = vec3(0.30, 0.29, 0.29);
uniform vec3 dark : source_color = vec3(0.10, 0.10, 0.11);
uniform vec3 dust : source_color = vec3(0.46, 0.43, 0.40);
varying vec3 wpos;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fbm(vec2 p) { float s = 0.0; float a = 0.5; for (int i = 0; i < 5; i++) { s += a * n(p); p = p * 2.03 + 7.1; a *= 0.5; } return s; }
float height(vec2 p) {
	float far = smoothstep(16.0, 70.0, length(p - vec2(4.0, -2.0)));
	float ridges = pow(fbm(p * 0.018), 2.2) * 34.0 * far;
	return ridges + fbm(p * 0.22) * 0.35 + fbm(p * 1.7) * 0.05;
}
void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float e = 0.4;
	float hc = height(p);
	VERTEX.y += hc;
	vec3 tx = vec3(e, height(p + vec2(e, 0.0)) - hc, 0.0);
	vec3 tz = vec3(0.0, height(p + vec2(0.0, e)) - hc, e);
	NORMAL = normalize(cross(tz, tx));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float m = fbm(wpos.xz * 0.35);
	float fine = fbm(wpos.xz * 4.0);
	vec3 c = mix(dark, base, smoothstep(0.25, 0.75, m));
	c = mix(c, dust, smoothstep(0.55, 0.85, fine) * 0.35);
	ALBEDO = c * (0.85 + 0.3 * fine);
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
}
"""

const DUST_SHADER := """
shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled;
uniform vec4 tint : source_color = vec4(1.0, 0.86, 0.7, 1.0);
void vertex() { MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]); }
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = tint.rgb;
	ALPHA = smoothstep(1.0, 0.0, r) * tint.a * COLOR.a;
}
"""

const HERO_POS := Vector3(5.4, 0.0, -5.0)
const LOOK_AT := Vector3(2.6, 3.4, -6.0)

var _vp: SubViewport
var _cam: Camera3D
var _cam_base: Vector3 = Vector3(-3.2, 1.55, 9.5)
var _t: float = 0.0
var _mouse_off: Vector2 = Vector2.ZERO
var _intro: float = 0.0
var _hero_turret: Node3D


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp.size = Vector2i(1600, 900)
	add_child(_vp)
	_build_world()


func _build_world() -> void:
	var sky_mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	sky_mat.shader = sh
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.95
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.26, 0.31, 0.40)
	env.fog_density = 0.0045
	env.fog_sky_affect = 0.05
	env.fog_height = 3.0
	env.fog_height_density = 0.025
	env.fog_sun_scatter = 0.15
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0035
	env.volumetric_fog_albedo = Color(0.62, 0.68, 0.78)
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_ambient_inject = 0.25
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 0.92
	var we := WorldEnvironment.new()
	we.environment = env
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 26.0
	attrs.dof_blur_far_transition = 30.0
	attrs.dof_blur_amount = 0.06
	attrs.dof_blur_near_enabled = true
	attrs.dof_blur_near_distance = 3.0
	attrs.dof_blur_near_transition = 2.0
	we.camera_attributes = attrs
	_vp.add_child(we)

	# sol baixo atrás da cena (contraluz) + preenchimento frio
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-7.5, 160.0, 0.0)
	sun.light_color = Color(1.0, 0.84, 0.66)
	sun.light_energy = 3.2
	sun.light_volumetric_fog_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 80.0
	sun.shadow_blur = 0.6
	_vp.add_child(sun)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
	fill.light_color = Color(0.55, 0.68, 0.95)
	fill.light_energy = 0.35
	fill.light_volumetric_fog_energy = 0.0
	_vp.add_child(fill)

	_cam = Camera3D.new()
	_cam.fov = 36.0
	_cam.near = 0.1
	_cam.far = 600.0
	_vp.add_child(_cam)
	_cam.position = _cam_base
	_cam.look_at(LOOK_AT, Vector3.UP)

	_build_ground()
	_build_props()
	_build_units()
	_build_dust()


func _build_ground() -> void:
	var pm := PlaneMesh.new()
	pm.size = Vector2(420, 420)
	pm.subdivide_width = 260
	pm.subdivide_depth = 260
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GROUND_SHADER
	sm.shader = sh
	mi.material_override = sm
	mi.position = Vector3(0, 0, -150)
	mi.extra_cull_margin = 60.0
	_vp.add_child(mi)


func _build_props() -> void:
	var rocks := [
		["rock_large_a", Vector3(-16.0, -0.6, -30.0), 3.2],
		["rock_large_b", Vector3(22.0, -0.8, -38.0), 4.5],
		["rock_large_a", Vector3(-34.0, -1.0, -62.0), 7.0],
		["rock_large_b", Vector3(40.0, -1.0, -80.0), 8.0],
		["wreck_a", Vector3(-9.0, 0.0, -20.0), 1.3],
	]
	for i in rocks.size():
		var r: Array = rocks[i]
		var p: Node3D = Models.create_prop(str(r[0]), 9100 + i * 17, "lunar")
		if p == null:
			continue
		p.position = r[1]
		p.scale *= float(r[2])
		_vp.add_child(p)


func _unit(fid: String, uid: String, pos: Vector3, yaw: float, col: Color) -> Node3D:
	var def: Dictionary = GameDB.get_unit(fid, uid)
	if def.is_empty():
		return null
	var v: Node3D = Models.create_unit_visual(fid, def, col)
	if v == null:
		return null
	v.position = pos
	v.rotation_degrees.y = yaw
	_vp.add_child(v)
	return v


func _build_units() -> void:
	var team := Color(0.36, 0.44, 0.56)
	var hero := _unit("cet", "cet_titan", HERO_POS, 28.0, team)
	if hero != null:
		_hero_turret = hero.find_child("Turret", true, false) as Node3D
	# coluna avançando ao fundo, sumindo na névoa
	_unit("cet", "cet_titan", Vector3(12.0, 0.0, -17.0), 40.0, team)
	_unit("cet", "cet_falcon", Vector3(-2.5, 0.0, -24.0), 35.0, team)
	_unit("cet", "cet_titan", Vector3(5.0, 0.0, -36.0), 38.0, team)
	_unit("cet", "cet_falcon", Vector3(18.0, 0.0, -46.0), 35.0, team)
	# aeronaves cruzando alto
	var air := _unit("cet", "cet_condor", Vector3(-18.0, 26.0, -60.0), 114.0, team)
	if air != null:
		air.set_meta("fly", Vector3(0.9, 0.02, -0.4))
	var air2 := _unit("cet", "cet_wasp", Vector3(-26.0, 22.0, -52.0), 112.0, team)
	if air2 != null:
		air2.set_meta("fly", Vector3(1.4, 0.0, -0.55))


func _build_dust() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.06, 0.06)
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = DUST_SHADER
	sm.shader = sh
	sm.set_shader_parameter("tint", Color(1.0, 0.86, 0.7, 0.55))
	quad.material = sm
	var parts := GPUParticles3D.new()
	parts.amount = 420
	parts.lifetime = 14.0
	parts.preprocess = 14.0
	parts.draw_pass_1 = quad
	parts.visibility_aabb = AABB(Vector3(-30, -2, -40), Vector3(60, 16, 60))
	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(22, 5, 22)
	pmat.direction = Vector3(1, 0.15, 0.2)
	pmat.spread = 25.0
	pmat.initial_velocity_min = 0.25
	pmat.initial_velocity_max = 0.7
	pmat.gravity = Vector3(0, -0.02, 0)
	pmat.scale_min = 0.4
	pmat.scale_max = 1.6
	pmat.turbulence_enabled = true
	pmat.turbulence_noise_strength = 0.6
	pmat.turbulence_noise_scale = 6.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.add_point(0.2, Color(1, 1, 1, 1))
	ramp.add_point(0.8, Color(1, 1, 1, 1))
	ramp.set_color(ramp.get_point_count() - 1, Color(1, 1, 1, 0))
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pmat.color_ramp = gt
	parts.process_material = pmat
	parts.position = Vector3(2, 3, -6)
	_vp.add_child(parts)


func _process(delta: float) -> void:
	if _cam == null:
		return
	_t += delta
	_intro = minf(_intro + delta / 6.0, 1.0)
	var push := 1.0 - pow(1.0 - _intro, 3.0)
	var vs := size
	if vs.x > 1.0 and vs.y > 1.0 and not MenuKit.is_headless():
		var m := get_viewport().get_mouse_position()
		var target := Vector2(m.x / vs.x - 0.5, m.y / vs.y - 0.5)
		_mouse_off = _mouse_off.lerp(target, clampf(delta * 1.5, 0.0, 1.0))
	var breathe := Vector3(sin(_t * 0.13) * 0.25, sin(_t * 0.21) * 0.08, 0.0)
	var dolly := Vector3(0.6, 0.15, 2.2) * (1.0 - push)
	_cam.position = _cam_base + dolly + breathe + Vector3(_mouse_off.x * 0.7, -_mouse_off.y * 0.3, 0.0)
	_cam.look_at(LOOK_AT + Vector3(_mouse_off.x * 0.4, 0.0, 0.0), Vector3.UP)
	if _hero_turret != null:
		_hero_turret.rotation.y = sin(_t * 0.18) * 0.22
	for ch in _vp.get_children():
		if ch is Node3D and ch.has_meta("fly"):
			var n := ch as Node3D
			n.position += (ch.get_meta("fly") as Vector3) * delta * 6.0
			if n.position.x > 60.0:
				n.position.x = -50.0
				n.position.z = -55.0
	if _vp != null and size.x > 8.0 and size.y > 8.0 and Vector2i(size) != _vp.size:
		_vp.size = Vector2i(size)
