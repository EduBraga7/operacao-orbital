extends RefCounted
## Kit de geometria e materiais procedurais (usado pelos fallbacks de Models). OWNER: models-lib.
## Todas as formas são "Shape" (vértices/normais/índices) com sombreamento plano ou suave, geradas por código,
## cacheadas por chave e combinadas em UMA malha por nó via ModelBake (poucos draw calls por modelo).
## Convenção: Y para cima, frente +Z, origem no chão (a menos que o builder diga o contrário).

static var _shapes: Dictionary = {}
static var _mats: Dictionary = {}
static var _pals: Dictionary = {}


## Geometria acumulada. Faces com enrolamento horário visto de fora (frente no Godot).
class Shape:
	extends RefCounted
	var v: PackedVector3Array = PackedVector3Array()
	var n: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()

	func tri(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		var cr: Vector3 = (b - a).cross(c - a)
		if cr.length_squared() < 1e-12:
			return
		var base: int = v.size()
		v.append(a)
		if cr.dot(na + nb + nc) > 0.0:
			v.append(c)
			v.append(b)
			n.append(na)
			n.append(nc)
			n.append(nb)
		else:
			v.append(b)
			v.append(c)
			n.append(na)
			n.append(nb)
			n.append(nc)
		idx.append(base)
		idx.append(base + 1)
		idx.append(base + 2)

	## Polígono convexo plano (normal para fora em relação ao ponto `inside`).
	func poly(pts: Array, inside: Vector3) -> void:
		var cnt: int = pts.size()
		if cnt < 3:
			return
		var nrm := Vector3.ZERO
		var cen := Vector3.ZERO
		for i in cnt:
			var p: Vector3 = pts[i]
			var q: Vector3 = pts[(i + 1) % cnt]
			nrm += Vector3((p.y - q.y) * (p.z + q.z), (p.z - q.z) * (p.x + q.x), (p.x - q.x) * (p.y + q.y))
			cen += p
		cen /= float(cnt)
		if nrm.length_squared() < 1e-12:
			return
		nrm = nrm.normalized()
		if nrm.dot(cen - inside) < 0.0:
			nrm = -nrm
		var p0: Vector3 = pts[0]
		for i in range(1, cnt - 1):
			var p1: Vector3 = pts[i]
			var p2: Vector3 = pts[i + 1]
			tri(p0, p1, p2, nrm, nrm, nrm)


# --------------------------------------------------------------------------- formas

static func _key(parts: Array) -> String:
	var s := ""
	for p in parts:
		s += str(p) + "|"
	return s


## Hexaedro (topologia de cubo) com chanfro `bev` nas arestas. Índice do canto: x + 2*y + 4*z (bit 1 = lado +).
static func hex(P: Array, bev: float) -> Shape:
	var s := Shape.new()
	var center := Vector3.ZERO
	for p in P:
		center += p as Vector3
	center /= 8.0
	if bev <= 0.0:
		for a in 3:
			for bit in 2:
				var b: int = (a + 1) % 3
				var c: int = (a + 2) % 3
				var pts: Array = []
				for cc_cb in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					var ci: int = (bit << a) | ((cc_cb[0] as int) << b) | ((cc_cb[1] as int) << c)
					pts.append(P[ci])
				s.poly(pts, center)
		return s
	# vértices de face: fv[a*2+bit][canto]
	var fv: Array = []
	for a in 3:
		for bit in 2:
			var d: Dictionary = {}
			var b2: int = (a + 1) % 3
			var c2: int = (a + 2) % 3
			for cb in 2:
				for cc in 2:
					var ci2: int = (bit << a) | (cb << b2) | (cc << c2)
					var p0: Vector3 = P[ci2]
					var pb: Vector3 = P[ci2 ^ (1 << b2)]
					var pc: Vector3 = P[ci2 ^ (1 << c2)]
					d[ci2] = p0 + (pb - p0).normalized() * bev + (pc - p0).normalized() * bev
			fv.append(d)
	for a in 3:
		for bit in 2:
			var d2: Dictionary = fv[a * 2 + bit]
			var b3: int = (a + 1) % 3
			var c3: int = (a + 2) % 3
			var pts2: Array = []
			for cc_cb2 in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var ci3: int = (bit << a) | ((cc_cb2[0] as int) << b3) | ((cc_cb2[1] as int) << c3)
				pts2.append(d2[ci3])
			s.poly(pts2, center)
	# faixas das arestas
	for k in 3:
		var a2: int = (k + 1) % 3
		var b4: int = (k + 2) % 3
		for ba in 2:
			for bb in 2:
				var c1: int = (ba << a2) | (bb << b4)
				var c2b: int = c1 | (1 << k)
				var f1: Dictionary = fv[a2 * 2 + ba]
				var f2: Dictionary = fv[b4 * 2 + bb]
				s.poly([f1[c1], f1[c2b], f2[c2b], f2[c1]], center)
	# cantos
	for ci4 in 8:
		var f0: Dictionary = fv[0 * 2 + (ci4 & 1)]
		var f1b: Dictionary = fv[1 * 2 + ((ci4 >> 1) & 1)]
		var f2b: Dictionary = fv[2 * 2 + ((ci4 >> 2) & 1)]
		s.poly([f0[ci4], f1b[ci4], f2b[ci4]], center)
	return s


## Caixa centrada na origem. `taper` escala o topo em (x, z) (cunha/trapézio).
static func box(size: Vector3, bev: float = 0.0, taper: Vector2 = Vector2.ONE) -> Shape:
	var key: String = _key(["box", size, bev, taper])
	if _shapes.has(key):
		return _shapes[key]
	var h: Vector3 = size * 0.5
	var P: Array = []
	for i in 8:
		var sx: float = 1.0 if (i & 1) != 0 else -1.0
		var sy: float = 1.0 if (i & 2) != 0 else -1.0
		var sz: float = 1.0 if (i & 4) != 0 else -1.0
		var tx: float = taper.x if sy > 0.0 else 1.0
		var tz: float = taper.y if sy > 0.0 else 1.0
		P.append(Vector3(sx * h.x * tx, sy * h.y, sz * h.z * tz))
	var b: float = minf(bev, minf(size.x, minf(size.y, size.z)) * 0.45)
	var s: Shape = hex(P, b)
	_shapes[key] = s
	return s


## Tronco com bases retangulares diferentes (base em y=-h/2, topo em y=+h/2), topo deslocável em z.
static func frustum(bottom: Vector2, top: Vector2, h: float, top_dz: float = 0.0, bev: float = 0.0) -> Shape:
	var key: String = _key(["fr", bottom, top, h, top_dz, bev])
	if _shapes.has(key):
		return _shapes[key]
	var P: Array = []
	for i in 8:
		var sx: float = 1.0 if (i & 1) != 0 else -1.0
		var sy: float = 1.0 if (i & 2) != 0 else -1.0
		var sz: float = 1.0 if (i & 4) != 0 else -1.0
		if sy > 0.0:
			P.append(Vector3(sx * top.x * 0.5, h * 0.5, sz * top.y * 0.5 + top_dz))
		else:
			P.append(Vector3(sx * bottom.x * 0.5, -h * 0.5, sz * bottom.y * 0.5))
	var s: Shape = hex(P, minf(bev, minf(h, minf(top.x, top.y)) * 0.45))
	_shapes[key] = s
	return s


## Superfície de revolução (eixo Y). profile = (raio, y) em ordem; suave se o ângulo entre segmentos < split_deg.
static func lathe(profile: PackedVector2Array, segs: int, smooth: bool = true, closed: bool = false, split_deg: float = 55.0) -> Shape:
	var s := Shape.new()
	var cnt: int = profile.size()
	var seg_n: Array = []
	for i in cnt - 1:
		var d: Vector2 = profile[i + 1] - profile[i]
		if d.length_squared() < 1e-10:
			seg_n.append(Vector2.ZERO)
		else:
			seg_n.append(Vector2(d.y, -d.x).normalized())
	var nseg: int = cnt - 1 + (1 if closed else 0)
	var cos_lim: float = cos(deg_to_rad(split_deg))
	for i in nseg:
		var i1: int = (i + 1) % cnt
		var nrm: Vector2 = seg_n[i] if i < seg_n.size() else _seg_normal(profile[i], profile[i1])
		if nrm == Vector2.ZERO:
			continue
		var prev_i: int = i - 1
		if prev_i < 0:
			prev_i = nseg - 1 if closed else -1
		var next_i: int = i + 1
		if next_i >= nseg:
			next_i = 0 if closed else -1
		var n_a: Vector2 = nrm
		var n_b: Vector2 = nrm
		if smooth:
			if prev_i >= 0:
				var pn: Vector2 = _seg_normal_at(profile, prev_i, cnt, closed)
				if pn != Vector2.ZERO and pn.dot(nrm) > cos_lim:
					n_a = (pn + nrm).normalized()
			if next_i >= 0:
				var nn: Vector2 = _seg_normal_at(profile, next_i, cnt, closed)
				if nn != Vector2.ZERO and nn.dot(nrm) > cos_lim:
					n_b = (nn + nrm).normalized()
		var p_a: Vector2 = profile[i]
		var p_b: Vector2 = profile[i1]
		for k in segs:
			var a0: float = TAU * float(k) / float(segs)
			var a1: float = TAU * float(k + 1) / float(segs)
			var c0: float = cos(a0)
			var s0: float = sin(a0)
			var c1: float = cos(a1)
			var s1: float = sin(a1)
			var v00 := Vector3(p_a.x * c0, p_a.y, p_a.x * s0)
			var v10 := Vector3(p_a.x * c1, p_a.y, p_a.x * s1)
			var v01 := Vector3(p_b.x * c0, p_b.y, p_b.x * s0)
			var v11 := Vector3(p_b.x * c1, p_b.y, p_b.x * s1)
			var n00: Vector3
			var n10: Vector3
			var n01: Vector3
			var n11: Vector3
			if smooth:
				n00 = Vector3(n_a.x * c0, n_a.y, n_a.x * s0)
				n10 = Vector3(n_a.x * c1, n_a.y, n_a.x * s1)
				n01 = Vector3(n_b.x * c0, n_b.y, n_b.x * s0)
				n11 = Vector3(n_b.x * c1, n_b.y, n_b.x * s1)
			else:
				var am: float = (a0 + a1) * 0.5
				n00 = Vector3(nrm.x * cos(am), nrm.y, nrm.x * sin(am))
				n10 = n00
				n01 = n00
				n11 = n00
			s.tri(v00, v10, v11, n00, n10, n11)
			s.tri(v00, v11, v01, n00, n11, n01)
	return s


static func _seg_normal(a: Vector2, b: Vector2) -> Vector2:
	var d: Vector2 = b - a
	if d.length_squared() < 1e-10:
		return Vector2.ZERO
	return Vector2(d.y, -d.x).normalized()


static func _seg_normal_at(profile: PackedVector2Array, i: int, cnt: int, closed: bool) -> Vector2:
	var i1: int = (i + 1) % cnt
	if not closed and i >= cnt - 1:
		return Vector2.ZERO
	return _seg_normal(profile[i], profile[i1])


## Cilindro/cone truncado centrado na origem (altura h). segs baixos + smooth=false = prisma facetado.
static func cyl(r_top: float, r_bot: float, h: float, segs: int = 12, smooth: bool = true) -> Shape:
	var key: String = _key(["cyl", r_top, r_bot, h, segs, smooth])
	if _shapes.has(key):
		return _shapes[key]
	var prof := PackedVector2Array([Vector2(0, -h * 0.5), Vector2(r_bot, -h * 0.5), Vector2(r_top, h * 0.5), Vector2(0, h * 0.5)])
	var s: Shape = lathe(prof, segs, smooth)
	_shapes[key] = s
	return s


## Cilindro com bordas chanfradas (tampa e base com anel) — visual mais "industrial".
static func cyl_bev(r: float, h: float, bev: float, segs: int = 16) -> Shape:
	var key: String = _key(["cylb", r, h, bev, segs])
	if _shapes.has(key):
		return _shapes[key]
	var b: float = minf(bev, minf(r, h) * 0.45)
	var prof := PackedVector2Array([Vector2(0, -h * 0.5), Vector2(r - b, -h * 0.5), Vector2(r, -h * 0.5 + b), Vector2(r, h * 0.5 - b), Vector2(r - b, h * 0.5), Vector2(0, h * 0.5)])
	var s: Shape = lathe(prof, segs, true, false, 40.0)
	_shapes[key] = s
	return s


## Elipsoide (rx horizontal, ry vertical), centrado.
static func ell(rx: float, ry: float, segs: int = 12, rings: int = 6) -> Shape:
	var key: String = _key(["ell", rx, ry, segs, rings])
	if _shapes.has(key):
		return _shapes[key]
	var prof := PackedVector2Array()
	for i in rings + 1:
		var t: float = PI * float(i) / float(rings)
		prof.append(Vector2(rx * sin(t), -ry * cos(t)))
	var s: Shape = lathe(prof, segs, true, false, 80.0)
	_shapes[key] = s
	return s


## Domo (meia-esfera achatável) com base plana em y=0; altura h.
static func dome(r: float, h: float, segs: int = 14, rings: int = 5) -> Shape:
	var key: String = _key(["dome", r, h, segs, rings])
	if _shapes.has(key):
		return _shapes[key]
	var prof := PackedVector2Array([Vector2(0, 0)])
	for i in rings + 1:
		var t: float = (PI * 0.5) * float(i) / float(rings)
		prof.append(Vector2(r * cos(t), h * sin(t)))
	var s: Shape = lathe(prof, segs, true, false, 80.0)
	_shapes[key] = s
	return s


static func torus(R: float, r: float, segs: int = 20, rsegs: int = 6) -> Shape:
	var key: String = _key(["tor", R, r, segs, rsegs])
	if _shapes.has(key):
		return _shapes[key]
	var prof := PackedVector2Array()
	for i in rsegs:
		var t: float = TAU * float(i) / float(rsegs)
		prof.append(Vector2(R + r * cos(t), r * sin(t)))
	var s: Shape = lathe(prof, segs, true, true, 80.0)
	_shapes[key] = s
	return s


## Extrusão de um polígono convexo no plano XZ (pts = (x, z)) entre y0 e y1; `scale_top` encolhe o topo.
static func prism(pts: PackedVector2Array, y0: float, y1: float, scale_top: float = 1.0) -> Shape:
	var key: String = _key(["pr", pts, y0, y1, scale_top])
	if _shapes.has(key):
		return _shapes[key]
	var s := Shape.new()
	var cen := Vector2.ZERO
	for p in pts:
		cen += p
	cen /= float(pts.size())
	var bot: Array = []
	var top: Array = []
	for p in pts:
		bot.append(Vector3(p.x, y0, p.y))
		var q: Vector2 = cen + (p - cen) * scale_top
		top.append(Vector3(q.x, y1, q.y))
	var inside := Vector3(cen.x, (y0 + y1) * 0.5, cen.y)
	s.poly(bot, inside)
	s.poly(top, inside)
	var cnt: int = pts.size()
	for i in cnt:
		var j: int = (i + 1) % cnt
		s.poly([bot[i], bot[j], top[j], top[i]], inside)
	_shapes[key] = s
	return s


## Prisma regular de n lados (facetado), base em y=-h/2.
static func ngon(n: int, r_bot: float, r_top: float, h: float, rot: float = 0.0) -> Shape:
	var key: String = _key(["ng", n, r_bot, r_top, h, rot])
	if _shapes.has(key):
		return _shapes[key]
	var s := Shape.new()
	var bot: Array = []
	var top: Array = []
	for i in n:
		var a: float = rot + TAU * float(i) / float(n)
		bot.append(Vector3(cos(a) * r_bot, -h * 0.5, sin(a) * r_bot))
		top.append(Vector3(cos(a) * r_top, h * 0.5, sin(a) * r_top))
	s.poly(bot, Vector3.ZERO)
	if r_top > 0.001:
		s.poly(top, Vector3.ZERO)
	for i in n:
		var j: int = (i + 1) % n
		if r_top > 0.001:
			s.poly([bot[i], bot[j], top[j], top[i]], Vector3.ZERO)
		else:
			s.poly([bot[i], bot[j], top[0]], Vector3.ZERO)
	_shapes[key] = s
	return s


## Cristal facetado: base em y=0, corpo até 70% da altura, ponta em y=h.
static func gem(r: float, h: float, sides: int = 6, tip: float = 0.0) -> Shape:
	var key: String = _key(["gem", r, h, sides, tip])
	if _shapes.has(key):
		return _shapes[key]
	var prof := PackedVector2Array([Vector2(0, 0), Vector2(r * 0.85, 0), Vector2(r, h * 0.12), Vector2(r * 0.92, h * 0.68), Vector2(tip, h)])
	var s: Shape = lathe(prof, sides, false)
	_shapes[key] = s
	return s


## Pedra facetada determinística (icosfera deformada). Base achatada em y=0.
static func rock(seed_i: int, rx: float, ry: float, rz: float, rough: float = 0.28) -> Shape:
	var key: String = _key(["rock", seed_i, rx, ry, rz, rough])
	if _shapes.has(key):
		return _shapes[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i * 7919 + 13
	var t: float = (1.0 + sqrt(5.0)) * 0.5
	var base_v: Array = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var faces: Array = [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	var verts: Array = []
	for v in base_v:
		verts.append((v as Vector3).normalized())
	# subdivisão 1: cada face em 4
	var tris: Array = []
	var mid_cache: Dictionary = {}
	for f in faces:
		var a: int = f[0]
		var b: int = f[1]
		var c: int = f[2]
		var ab: int = _mid(verts, mid_cache, a, b)
		var bc: int = _mid(verts, mid_cache, b, c)
		var ca: int = _mid(verts, mid_cache, c, a)
		tris.append([a, ab, ca])
		tris.append([b, bc, ab])
		tris.append([c, ca, bc])
		tris.append([ab, bc, ca])
	var pos: Array = []
	for v in verts:
		var jitter: float = 1.0 + rng.randf_range(-rough, rough)
		var p: Vector3 = (v as Vector3) * jitter
		p = Vector3(p.x * rx, p.y * ry, p.z * rz)
		if p.y < -ry * 0.35:
			p.y = -ry * 0.35
		pos.append(p + Vector3(0, ry * 0.35, 0))
	var s := Shape.new()
	for tr in tris:
		var pa: Vector3 = pos[tr[0]]
		var pb: Vector3 = pos[tr[1]]
		var pc: Vector3 = pos[tr[2]]
		var nrm: Vector3 = (pb - pa).cross(pc - pa).normalized()
		var cen: Vector3 = (pa + pb + pc) / 3.0 - Vector3(0, ry * 0.35, 0)
		if nrm.dot(cen) < 0.0:
			nrm = -nrm
		s.tri(pa, pb, pc, nrm, nrm, nrm)
	_shapes[key] = s
	return s


static func _mid(verts: Array, cache: Dictionary, a: int, b: int) -> int:
	var k: int = mini(a, b) * 1000 + maxi(a, b)
	if cache.has(k):
		return cache[k]
	var m: Vector3 = ((verts[a] as Vector3) + (verts[b] as Vector3)).normalized()
	verts.append(m)
	cache[k] = verts.size() - 1
	return verts.size() - 1


# --------------------------------------------------------------------------- materiais

## Material PBR simples, cacheado. `nm` vira resource_name (use "TeamPaint"/"TeamGlow" para tingimento).
static func mat(c: Color, metallic: float = 0.3, rough: float = 0.55, emit_c: Color = Color(0, 0, 0, 0), emit_e: float = 0.0, nm: String = "") -> StandardMaterial3D:
	var key: String = _key([c.to_html(true), metallic, rough, emit_c.to_html(true), emit_e, nm])
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metallic
	m.roughness = rough
	m.metallic_specular = 0.5
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit_c
		m.emission_energy_multiplier = emit_e
	if c.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.resource_name = nm
	_mats[key] = m
	return m


static func team_paint() -> StandardMaterial3D:
	return mat(Color(0.85, 0.85, 0.85), 0.35, 0.45, Color(0, 0, 0, 0), 0.0, "TeamPaint")


static func team_glow() -> StandardMaterial3D:
	return mat(Color(0.35, 0.35, 0.35), 0.0, 0.3, Color(1, 1, 1), 2.5, "TeamGlow")


## Emissivo de cor fixa.
static func glow(c: Color, e: float = 2.5) -> StandardMaterial3D:
	return mat(c.darkened(0.55), 0.0, 0.35, c, e)


## Paleta de materiais por facção (cacheada): hull, dark, metal, accent, glass, glow, rubber, paint, tglow, trim.
static func palette(f: String) -> Dictionary:
	if _pals.has(f):
		return _pals[f]
	var p: Dictionary = {}
	match f:
		"cx":
			p = {
				"hull": mat(Color(0.30, 0.18, 0.46), 0.25, 0.4),
				"dark": mat(Color(0.12, 0.07, 0.20), 0.3, 0.5),
				"metal": mat(Color(0.82, 0.78, 0.90), 0.55, 0.25),
				"accent": mat(Color(0.92, 0.88, 0.97), 0.3, 0.25),
				"glass": mat(Color(0.75, 0.15, 0.80), 0.1, 0.1, Color(0.95, 0.25, 0.95), 1.4),
				"glow": glow(Color(0.98, 0.32, 1.0), 3.0),
				"rubber": mat(Color(0.06, 0.04, 0.09), 0.1, 0.8),
				"trim": mat(Color(0.55, 0.40, 0.75), 0.4, 0.3),
			}
		"vs":
			p = {
				"hull": mat(Color(0.88, 0.88, 0.86), 0.12, 0.28),
				"dark": mat(Color(0.20, 0.21, 0.24), 0.5, 0.4),
				"metal": mat(Color(0.52, 0.55, 0.58), 0.8, 0.28),
				"accent": mat(Color(0.95, 0.74, 0.25), 0.7, 0.28),
				"glass": mat(Color(0.12, 0.55, 0.40), 0.1, 0.1, Color(0.3, 1.0, 0.6), 1.2),
				"glow": glow(Color(0.40, 1.0, 0.62), 3.0),
				"rubber": mat(Color(0.07, 0.07, 0.08), 0.1, 0.8),
				"trim": mat(Color(0.65, 0.66, 0.68), 0.5, 0.3),
			}
		_:
			p = {
				"hull": mat(Color(0.34, 0.39, 0.27), 0.35, 0.55),
				"dark": mat(Color(0.16, 0.18, 0.15), 0.4, 0.6),
				"metal": mat(Color(0.60, 0.62, 0.64), 0.75, 0.38),
				"accent": mat(Color(0.95, 0.70, 0.14), 0.3, 0.45),
				"glass": mat(Color(0.15, 0.38, 0.52), 0.2, 0.12, Color(0.3, 0.75, 1.0), 0.9),
				"glow": glow(Color(1.0, 0.72, 0.18), 2.6),
				"rubber": mat(Color(0.07, 0.07, 0.07), 0.05, 0.9),
				"trim": mat(Color(0.45, 0.47, 0.45), 0.5, 0.5),
			}
	p["paint"] = team_paint()
	p["tglow"] = team_glow()
	_pals[f] = p
	return p


static func faction_main_color(f: String) -> Color:
	match f:
		"cx":
			return Color(0.8, 0.25, 0.9)
		"vs":
			return Color(0.4, 1.0, 0.6)
	return Color(1.0, 0.72, 0.18)
