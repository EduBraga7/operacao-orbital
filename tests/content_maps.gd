extends Node
## Validador de mapas (agente de conteúdo): limites, folgas, simetria e alcançabilidade (flood fill em grade de 2 m).
## Uso: godot --headless --path . --quit-after 600 res://tests/content_maps.tscn [-- --out=C:/caminho/maps.json] [--only=id]
## Sai com código 1 se houver erros. O JSON gerado alimenta tools/content_render_maps.py (PNGs de layout).

const CELL := 2.0
## Folga de navegação em volta dos obstáculos (raio de unidades grandes).
const INFLATE := 2.5
const START_CLEAR := 28.0
const EXP_CLEAR := 22.0
const NODE_MIN_FROM_START := 30.0
const BORDER_MARGIN := 6.0

var _errors: PackedStringArray = PackedStringArray()
var _report: Array = []


func _ready() -> void:
	GameDB.load_all()
	var args := OS.get_cmdline_user_args()
	var out_path := ""
	var only := ""
	for a in args:
		if a.begins_with("--out="):
			out_path = a.substr(6)
		elif a.begins_with("--only="):
			only = a.substr(7)
	var dump := {}
	for mid in GameDB.MAP_IDS:
		if only != "" and mid != only:
			continue
		var m: Dictionary = GameDB.get_map(mid)
		if m.is_empty():
			_err(mid, "mapa ausente")
			continue
		for conv in [1.0, -1.0]:
			_validate(mid, m, conv)
		dump[mid] = _to_json(m)
	for line in _report:
		print(line)
	for e in _errors:
		printerr("MAPA: ", e)
	print("ContentMaps: %d erros" % _errors.size())
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(dump))
			f.close()
	get_tree().quit(1 if _errors.size() > 0 else 0)


func _err(mid: String, msg: String) -> void:
	var line := "%s: %s" % [mid, msg]
	if not _errors.has(line):
		_errors.append(line)


func _to_json(v: Variant) -> Variant:
	if v is Vector2:
		return [v.x, v.y]
	if v is Color:
		return [v.r, v.g, v.b]
	if v is Dictionary:
		var d := {}
		for k in v.keys():
			d[str(k)] = _to_json(v[k])
		return d
	if v is Array:
		var a := []
		for x in v:
			a.append(_to_json(x))
		return a
	return v


# ------------------------------------------------------------------ geometria

## Distância assinada da borda do obstáculo até p (negativa = dentro). conv = convenção de rotação (+1/-1).
func _obs_dist(o: Dictionary, p: Vector2, conv: float) -> float:
	var c: Vector2 = o["pos"]
	if o.has("size"):
		var sz: Vector2 = o["size"]
		var r := float(o.get("rot", 0.0)) * conv
		var d := p - c
		var lx := d.x * cos(r) - d.y * sin(r)
		var lz := d.x * sin(r) + d.y * cos(r)
		var qx := absf(lx) - sz.x * 0.5
		var qz := absf(lz) - sz.y * 0.5
		var outside := Vector2(maxf(qx, 0.0), maxf(qz, 0.0)).length()
		var inside := minf(maxf(qx, qz), 0.0)
		return outside + inside
	return p.distance_to(c) - float(o.get("radius", 3.0))


func _min_obs_dist(m: Dictionary, p: Vector2, conv: float) -> float:
	var best := 1e9
	for o in m.get("obstacles", []):
		best = minf(best, _obs_dist(o, p, conv))
	return best


# -------------------------------------------------------------------- validação

func _validate(mid: String, m: Dictionary, conv: float) -> void:
	var size: Vector2 = m["size"]
	var half := size * 0.5
	var maxp := int(m.get("max_players", 2))
	var starts: Array = m.get("start_sites", [])
	var exps: Array = m.get("expansion_sites", [])
	var nodes: Array = m.get("resource_nodes", [])
	var ctrls: Array = m.get("control_points", [])
	var crates: Array = m.get("crate_spawns", [])
	var waves: Array = m.get("wave_spawns", [])
	var obs: Array = m.get("obstacles", [])
	var first := conv > 0.0
	# campos e tamanhos
	if first:
		var want_size := 240.0 if maxp == 2 else 320.0
		if mid != "campo_treino" and (absf(size.x - want_size) > 0.1 or absf(size.y - want_size) > 0.1):
			_err(mid, "tamanho %s != %s" % [size, want_size])
		if mid == "campo_treino" and (size.x > 240.0 or size.x < 160.0):
			_err(mid, "tutorial deve ter ~200x200")
		if starts.size() < maxp:
			_err(mid, "start_sites < max_players")
		if str(m.get("desc", "")) == "" or not m.has("seed") or not m.has("decor_density"):
			_err(mid, "desc/seed/decor_density ausentes")
		if mid != "campo_treino":
			var lim_e: Array = [2, 4] if maxp == 2 else [4, 6]
			if exps.size() < lim_e[0] or exps.size() > lim_e[1]:
				_err(mid, "expansões %d fora de %s" % [exps.size(), lim_e])
			if ctrls.size() < 3 or ctrls.size() > 5:
				_err(mid, "pontos de controle %d fora de 3..5" % ctrls.size())
			if crates.size() < 6 or crates.size() > 12:
				_err(mid, "caixas %d fora de 6..12" % crates.size())
			if waves.size() < 4:
				_err(mid, "wave_spawns < 4")
			var ns := 0
			var ne := 0
			for n in nodes:
				if n["type"] == "supply":
					ns += 1
				else:
					ne += 1
			if ns < maxp * 2 or ne < maxp * 2:
				_err(mid, "poucos nós de recurso (supply %d, energy %d)" % [ns, ne])
	# limites do mapa
	for group in [["start", starts, 26.0], ["expansão", exps, 22.0], ["nó", nodes, BORDER_MARGIN + 4.0], ["controle", ctrls, BORDER_MARGIN + 4.0],
			["caixa", crates, BORDER_MARGIN + 2.0], ["onda", waves, 2.0]]:
		for it in group[1]:
			var p: Vector2 = it["pos"] if it is Dictionary else it
			if absf(p.x) > half.x - float(group[2]) or absf(p.y) > half.y - float(group[2]):
				if first:
					_err(mid, "%s fora dos limites: %s" % [group[0], p])
	# folgas
	if first:
		var sites: Array = []
		for s in starts:
			sites.append(["start", s["pos"], START_CLEAR])
		for s in exps:
			sites.append(["expansão", s["pos"], EXP_CLEAR])
		var pts: Array = []
		for n in nodes:
			pts.append(["nó " + str(n["type"]), n["pos"]])
		for c in ctrls:
			pts.append(["controle", c["pos"]])
		for c in crates:
			pts.append(["caixa", c])
		for si in sites.size():
			var st: Array = sites[si]
			var sp: Vector2 = st[1]
			var rad: float = st[2]
			if _min_obs_dist(m, sp, 1.0) < rad - 0.01 or _min_obs_dist(m, sp, -1.0) < rad - 0.01:
				_err(mid, "obstáculo dentro da folga de %s %s (raio %d)" % [st[0], sp, int(rad)])
			for sj in sites.size():
				if sj == si:
					continue
				var other: Vector2 = sites[sj][1]
				var need: float = rad + float(sites[sj][2])
				if sp.distance_to(other) < need - 0.01:
					_err(mid, "%s %s muito perto de %s %s (%.1f m < %.0f)" % [st[0], sp, sites[sj][0], other, sp.distance_to(other), need])
			for pt in pts:
				var pp: Vector2 = pt[1]
				var lim := rad + (4.0 if st[0] == "start" else 2.0)
				if str(pt[0]).begins_with("nó") and st[0] == "start":
					lim = NODE_MIN_FROM_START
				if sp.distance_to(pp) < lim:
					_err(mid, "%s %s dentro da folga de %s %s (%.1f m)" % [pt[0], pp, st[0], sp, sp.distance_to(pp)])
		# pontos de interesse não colados em obstáculos (precisam ser pisáveis e capturáveis)
		for pt in pts:
			var pp2: Vector2 = pt[1]
			var d1 := _min_obs_dist(m, pp2, 1.0)
			var d2 := _min_obs_dist(m, pp2, -1.0)
			var need2 := 5.0 if str(pt[0]).begins_with("nó") or pt[0] == "controle" else 2.5
			if minf(d1, d2) < need2:
				_err(mid, "%s %s muito perto de obstáculo (%.1f m)" % [pt[0], pp2, minf(d1, d2)])
		for w in waves:
			if minf(_min_obs_dist(m, w, 1.0), _min_obs_dist(m, w, -1.0)) < 3.0:
				_err(mid, "wave_spawn %s dentro de obstáculo" % w)
		# distâncias entre nós/pontos
		for i in pts.size():
			for j in range(i + 1, pts.size()):
				if str(pts[i][0]) != "caixa" and str(pts[j][0]) != "caixa" and (pts[i][1] as Vector2).distance_to(pts[j][1]) < 14.0:
					_err(mid, "%s %s e %s %s muito próximos" % [pts[i][0], pts[i][1], pts[j][0], pts[j][1]])
		# obstáculos sobrepostos aos pontos de wave/caixa já tratados; obstáculos nos limites
		for o in obs:
			var op: Vector2 = o["pos"]
			var ext := float(o.get("radius", 0.0))
			if o.has("size"):
				ext = (o["size"] as Vector2).length() * 0.5
			if absf(op.x) + ext > half.x + 4.0 or absf(op.y) + ext > half.y + 4.0:
				_err(mid, "obstáculo %s %s para fora do mapa" % [o["type"], op])
		_check_symmetry(mid, m, maxp)
	# alcançabilidade
	_check_reach(mid, m, conv)


## Transformações de simetria: {"a","b","c","d": matriz 2x2, "rot": "keep"|"neg"|"add90"}. Modo em map["symmetry"]: point | d2 | c4.
func _transforms(m: Dictionary, maxp: int) -> Array:
	var mode: String = str(m.get("symmetry", "point" if maxp <= 2 else "d2"))
	match mode:
		"c4":
			return [
				{"a": 0.0, "b": -1.0, "c": 1.0, "d": 0.0, "rot": "add90"},
				{"a": -1.0, "b": 0.0, "c": 0.0, "d": -1.0, "rot": "keep"},
				{"a": 0.0, "b": 1.0, "c": -1.0, "d": 0.0, "rot": "add90"},
			]
		"d2":
			return [
				{"a": -1.0, "b": 0.0, "c": 0.0, "d": 1.0, "rot": "neg"},
				{"a": 1.0, "b": 0.0, "c": 0.0, "d": -1.0, "rot": "neg"},
				{"a": -1.0, "b": 0.0, "c": 0.0, "d": -1.0, "rot": "keep"},
			]
	return [{"a": -1.0, "b": 0.0, "c": 0.0, "d": -1.0, "rot": "keep"}]


func _tp(t: Dictionary, p: Vector2) -> Vector2:
	return Vector2(float(t["a"]) * p.x + float(t["b"]) * p.y, float(t["c"]) * p.x + float(t["d"]) * p.y)


func _has_point(list: Array, p: Vector2, tol: float = 0.6) -> bool:
	for q in list:
		if (q as Vector2).distance_to(p) <= tol:
			return true
	return false


func _check_symmetry(mid: String, m: Dictionary, maxp: int) -> void:
	if mid == "campo_treino":
		return
	var tfs := _transforms(m, maxp)
	var lists := {
		"start": _positions(m.get("start_sites", [])), "expansão": _positions(m.get("expansion_sites", [])),
		"controle": _positions(m.get("control_points", [])), "caixa": m.get("crate_spawns", []), "onda": m.get("wave_spawns", []),
	}
	for k in lists.keys():
		for p in lists[k]:
			for t in tfs:
				if not _has_point(lists[k], _tp(t, p)):
					_err(mid, "simetria: %s %s sem par %s" % [k, p, _tp(t, p)])
	for ty in ["supply", "energy"]:
		var pl: Array = []
		for n in m.get("resource_nodes", []):
			if n["type"] == ty:
				pl.append(n["pos"])
		for p in pl:
			for t in tfs:
				if not _has_point(pl, _tp(t, p)):
					_err(mid, "simetria: nó %s %s sem par %s" % [ty, p, _tp(t, p)])
	var obs: Array = m.get("obstacles", [])
	for o in obs:
		for t in tfs:
			var target := _tp(t, o["pos"])
			var found := false
			for q in obs:
				if q["type"] != o["type"] or (q["pos"] as Vector2).distance_to(target) > 0.6:
					continue
				if o.has("size"):
					if not q.has("size") or (q["size"] as Vector2).distance_to(o["size"]) > 0.1:
						continue
					var r1 := float(o.get("rot", 0.0))
					var r2 := float(q.get("rot", 0.0))
					var want := r1
					if t["rot"] == "neg":
						want = -r1
					elif t["rot"] == "add90":
						want = r1 + PI * 0.5
					if absf(fposmod(r2 - want + PI * 0.5, PI) - PI * 0.5) > 0.02:
						continue
				elif absf(float(q.get("radius", 0)) - float(o.get("radius", 0))) > 0.05:
					continue
				found = true
				break
			if not found:
				_err(mid, "simetria: obstáculo %s %s sem par em %s" % [o["type"], o["pos"], target])


func _positions(items: Array) -> Array:
	var out: Array = []
	for it in items:
		out.append(it["pos"])
	return out


# ------------------------------------------------------------- grade e flood fill

func _build_grid(m: Dictionary, conv: float) -> Dictionary:
	var size: Vector2 = m["size"]
	var w := int(size.x / CELL)
	var h := int(size.y / CELL)
	var blocked := PackedByteArray()
	blocked.resize(w * h)
	var obs: Array = m.get("obstacles", [])
	for gz in h:
		for gx in w:
			var p := Vector2(-size.x * 0.5 + (gx + 0.5) * CELL, -size.y * 0.5 + (gz + 0.5) * CELL)
			var b := false
			if absf(p.x) > size.x * 0.5 - 4.0 or absf(p.y) > size.y * 0.5 - 4.0:
				b = true
			else:
				for o in obs:
					if _obs_dist(o, p, conv) < INFLATE:
						b = true
						break
			blocked[gz * w + gx] = 1 if b else 0
	return {"w": w, "h": h, "blocked": blocked, "size": size}


func _cell_of(g: Dictionary, p: Vector2) -> Vector2i:
	var size: Vector2 = g["size"]
	return Vector2i(clampi(int((p.x + size.x * 0.5) / CELL), 0, int(g["w"]) - 1), clampi(int((p.y + size.y * 0.5) / CELL), 0, int(g["h"]) - 1))


## Distância de caminho (m) a partir de `from` por BFS 8-vizinhos; -1 = inalcançável. Opcionalmente com clearance mínimo (m).
func _bfs(g: Dictionary, from: Vector2, clear: PackedFloat32Array, min_clear: float) -> PackedFloat32Array:
	var w: int = g["w"]
	var h: int = g["h"]
	var blocked: PackedByteArray = g["blocked"]
	var dist := PackedFloat32Array()
	dist.resize(w * h)
	dist.fill(-1.0)
	var c0 := _nearest_free(g, _cell_of(g, from), clear, min_clear)
	if c0.x < 0:
		return dist
	var queue: Array[Vector2i] = [c0]
	dist[c0.y * w + c0.x] = 0.0
	var qi := 0
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	while qi < queue.size():
		var c: Vector2i = queue[qi]
		qi += 1
		var dc := dist[c.y * w + c.x]
		for d in dirs:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
				continue
			var idx := n.y * w + n.x
			if blocked[idx] == 1 or dist[idx] >= 0.0:
				continue
			if min_clear > 0.0 and clear[idx] < min_clear:
				continue
			if d.x != 0 and d.y != 0:
				if blocked[c.y * w + n.x] == 1 or blocked[n.y * w + c.x] == 1:
					continue
			dist[idx] = dc + (CELL * 1.4142 if (d.x != 0 and d.y != 0) else CELL)
			queue.append(n)
	return dist


func _nearest_free(g: Dictionary, c: Vector2i, clear: PackedFloat32Array, min_clear: float) -> Vector2i:
	var w: int = g["w"]
	var h: int = g["h"]
	var blocked: PackedByteArray = g["blocked"]
	for r in range(0, 6):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var n := Vector2i(c.x + dx, c.y + dz)
				if n.x < 0 or n.y < 0 or n.x >= w or n.y >= h:
					continue
				var idx := n.y * w + n.x
				if blocked[idx] == 0 and (min_clear <= 0.0 or clear[idx] >= min_clear):
					return n
	return Vector2i(-1, -1)


## Clearance (m) de cada célula livre até o bloqueio mais próximo (transformada de distância em duas passagens).
func _clearance(g: Dictionary) -> PackedFloat32Array:
	var w: int = g["w"]
	var h: int = g["h"]
	var blocked: PackedByteArray = g["blocked"]
	var d := PackedFloat32Array()
	d.resize(w * h)
	for i in w * h:
		d[i] = 0.0 if blocked[i] == 1 else 1e6
	for z in h:
		for x in w:
			var i := z * w + x
			if x > 0:
				d[i] = minf(d[i], d[i - 1] + 1.0)
			if z > 0:
				d[i] = minf(d[i], d[i - w] + 1.0)
				if x > 0:
					d[i] = minf(d[i], d[i - w - 1] + 1.4142)
				if x < w - 1:
					d[i] = minf(d[i], d[i - w + 1] + 1.4142)
	for z in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := z * w + x
			if x < w - 1:
				d[i] = minf(d[i], d[i + 1] + 1.0)
			if z < h - 1:
				d[i] = minf(d[i], d[i + w] + 1.0)
				if x < w - 1:
					d[i] = minf(d[i], d[i + w + 1] + 1.4142)
				if x > 0:
					d[i] = minf(d[i], d[i + w - 1] + 1.4142)
	for i in w * h:
		d[i] *= CELL
	return d


func _check_reach(mid: String, m: Dictionary, conv: float) -> void:
	var g := _build_grid(m, conv)
	var clear := _clearance(g)
	var starts: Array = _positions(m.get("start_sites", []))
	if starts.is_empty():
		return
	var w: int = g["w"]
	var dist := _bfs(g, starts[0], clear, 0.0)
	var targets: Array = []
	for s in starts:
		targets.append(["start", s])
	for s in m.get("expansion_sites", []):
		targets.append(["expansão", s["pos"]])
	for s in m.get("resource_nodes", []):
		targets.append(["nó", s["pos"]])
	for s in m.get("control_points", []):
		targets.append(["controle", s["pos"]])
	for s in m.get("crate_spawns", []):
		targets.append(["caixa", s])
	for s in m.get("wave_spawns", []):
		targets.append(["onda", s])
	for t in targets:
		var c := _nearest_free(g, _cell_of(g, t[1]), clear, 0.0)
		if c.x < 0 or dist[c.y * w + c.x] < 0.0:
			_err(mid, "inalcançável (conv %+d): %s %s" % [int(conv), t[0], t[1]])
	if conv < 0.0:
		return
	# relatório: larguras de corredor e comprimento de rota entre starts
	var line := "%s: " % mid
	if starts.size() >= 2:
		var c1 := _nearest_free(g, _cell_of(g, starts[1]), clear, 0.0)
		var plen := dist[c1.y * w + c1.x]
		var straight: float = (starts[0] as Vector2).distance_to(starts[1])
		var lo := 0.0
		var hi := 30.0
		for _i in 10:
			var mid_t := (lo + hi) * 0.5
			var dd := _bfs(g, starts[0], clear, mid_t)
			var cc := _nearest_free(g, _cell_of(g, starts[1]), clear, mid_t)
			if cc.x >= 0 and dd[cc.y * w + cc.x] >= 0.0:
				lo = mid_t
			else:
				hi = mid_t
		line += "rota start0->1 %.0f m (reta %.0f, razão %.2f), corredor mínimo ~%.1f m" % [plen, straight, plen / straight, lo * 2.0]
		if lo * 2.0 < 8.0:
			_err(mid, "corredor estreito demais entre bases (%.1f m)" % (lo * 2.0))
		if plen / straight > 1.6:
			_err(mid, "rota entre bases muito sinuosa (%.2f)" % (plen / straight))
	# justiça: distância de caminho de cada start ao ponto de controle central / nós
	if m.get("control_points", []).size() > 0 and starts.size() >= 2:
		var cp0: Vector2 = m["control_points"][0]["pos"]
		var ds: Array = []
		for s in starts:
			var d2 := _bfs(g, s, clear, 0.0)
			var cc2 := _nearest_free(g, _cell_of(g, cp0), clear, 0.0)
			ds.append(d2[cc2.y * w + cc2.x])
		line += " | dist ao ponto 1: " + str(ds.map(func(x): return int(x)))
		var mx: float = ds.max()
		var mn: float = ds.min()
		if mx - mn > 6.0 and mid != "campo_treino":
			_err(mid, "distâncias desiguais ao ponto de controle 1: %s" % str(ds))
	_report.append(line)
