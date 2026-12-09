extends MultiMeshInstance3D
## Camada de partículas simuladas na CPU e desenhadas num único MultiMesh (1 draw call).
## Usada pelo Effects (não tem class_name: use preload). OWNER: agente effects.
## Layout do buffer por instância (TRANSFORM_3D + cores + dados custom): 12 + 4 + 4 floats.
## Transform: base = (tamanho,0,0),(semente,tamanho,0),(0,0,tamanho); origem = posição.
## Custom: xyz = direção da estria (mundo), w = alongamento (1 = redondo).

const STRIDE := 20

var cap: int = 600
var n: int = 0

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _dir := PackedVector3Array()
var _age := PackedFloat32Array()
var _life := PackedFloat32Array()
var _s0 := PackedFloat32Array()
var _s1 := PackedFloat32Array()
var _grav := PackedFloat32Array()
var _drag := PackedFloat32Array()
var _stretch := PackedFloat32Array()
var _seed := PackedFloat32Array()
var _c0 := PackedColorArray()
var _c1 := PackedColorArray()
var _buf := PackedFloat32Array()
var _mm: MultiMesh = null
var _last_n: int = -1
var _seed_counter: float = 0.0


func setup(shader: Shader, p_cap: int) -> void:
	cap = p_cap
	_pos.resize(cap)
	_vel.resize(cap)
	_dir.resize(cap)
	_age.resize(cap)
	_life.resize(cap)
	_s0.resize(cap)
	_s1.resize(cap)
	_grav.resize(cap)
	_drag.resize(cap)
	_stretch.resize(cap)
	_seed.resize(cap)
	_c0.resize(cap)
	_c1.resize(cap)
	_buf.resize(cap * STRIDE)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = shader
	quad.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = cap
	_mm.visible_instance_count = 0
	_mm.custom_aabb = AABB(Vector3(-600, -60, -600), Vector3(1200, 260, 1200))
	multimesh = _mm
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = _mm.custom_aabb
	extra_cull_margin = 16384.0


## Emite uma partícula. Cores interpoladas c0 -> c1 durante a vida. stretch > 1 = estria alinhada à velocidade.
## Retorna false se a camada estiver cheia.
func emit(pos: Vector3, vel: Vector3, life: float, s0: float, s1: float, c0: Color, c1: Color, grav: float = 0.0, drag: float = 0.0, stretch: float = 1.0) -> bool:
	if n >= cap:
		return false
	var i := n
	n += 1
	_pos[i] = pos
	_vel[i] = vel
	_dir[i] = vel.normalized() if stretch > 1.001 else Vector3.ZERO
	_age[i] = 0.0
	_life[i] = maxf(life, 0.02)
	_s0[i] = s0
	_s1[i] = s1
	_grav[i] = grav
	_drag[i] = drag
	_stretch[i] = stretch
	_seed_counter += 0.6180339
	_seed[i] = _seed_counter - floorf(_seed_counter)
	_c0[i] = c0
	_c1[i] = c1
	return true


func fill_ratio() -> float:
	return float(n) / float(maxi(cap, 1))


func clear_all() -> void:
	n = 0
	if _mm != null:
		_mm.visible_instance_count = 0
	_last_n = 0


## Avança a simulação e envia o buffer à GPU.
func step(delta: float) -> void:
	if _mm == null:
		return
	if n == 0:
		if _last_n != 0:
			_mm.visible_instance_count = 0
			_last_n = 0
		return
	var i := n - 1
	while i >= 0:
		var age: float = _age[i] + delta
		if age >= _life[i]:
			# swap-remove
			var last := n - 1
			if i != last:
				_pos[i] = _pos[last]
				_vel[i] = _vel[last]
				_dir[i] = _dir[last]
				_age[i] = _age[last]
				_life[i] = _life[last]
				_s0[i] = _s0[last]
				_s1[i] = _s1[last]
				_grav[i] = _grav[last]
				_drag[i] = _drag[last]
				_stretch[i] = _stretch[last]
				_seed[i] = _seed[last]
				_c0[i] = _c0[last]
				_c1[i] = _c1[last]
			n -= 1
		else:
			_age[i] = age
			var v: Vector3 = _vel[i]
			var g: float = _grav[i]
			if g != 0.0:
				v.y -= g * delta
			var dr: float = _drag[i]
			if dr > 0.0:
				v *= maxf(0.0, 1.0 - dr * delta)
			var p: Vector3 = _pos[i] + v * delta
			if g > 0.0 and p.y < 0.04:
				p.y = 0.04
				v.y = absf(v.y) * 0.25
				v.x *= 0.6
				v.z *= 0.6
			_pos[i] = p
			_vel[i] = v
			if _stretch[i] > 1.001:
				var sp := v.length()
				if sp > 0.05:
					_dir[i] = v / sp
		i -= 1
	var o := 0
	for j in n:
		var t: float = _age[j] / _life[j]
		var sz: float = lerpf(_s0[j], _s1[j], t)
		var p2: Vector3 = _pos[j]
		var col: Color = _c0[j].lerp(_c1[j], t)
		var d: Vector3 = _dir[j]
		_buf[o] = sz
		_buf[o + 1] = _seed[j]
		_buf[o + 2] = 0.0
		_buf[o + 3] = p2.x
		_buf[o + 4] = 0.0
		_buf[o + 5] = sz
		_buf[o + 6] = 0.0
		_buf[o + 7] = p2.y
		_buf[o + 8] = 0.0
		_buf[o + 9] = 0.0
		_buf[o + 10] = sz
		_buf[o + 11] = p2.z
		_buf[o + 12] = col.r
		_buf[o + 13] = col.g
		_buf[o + 14] = col.b
		_buf[o + 15] = col.a
		_buf[o + 16] = d.x
		_buf[o + 17] = d.y
		_buf[o + 18] = d.z
		_buf[o + 19] = _stretch[j]
		o += STRIDE
	_mm.buffer = _buf
	_mm.visible_instance_count = n
	_last_n = n
