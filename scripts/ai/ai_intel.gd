extends RefCounted
## "Quadro-negro" da IA: sensores (respeitam a névoa), memória de estruturas inimigas, composição inimiga,
## ameaças às bases e utilitários de agrupamento. Compartilhado pelos demais ai_*.gd. OWNER: agente ai.

const Cfg = preload("res://scripts/ai/ai_config.gd")

var game: Game = null
var pl: PlayerState = null
var pid: int = 0
var P: Cfg = null

var my_start: Vector3 = Vector3.ZERO
## pid inimigo -> posição inicial (conhecida desde o início da partida; vale na dificuldade toda).
var enemy_starts: Dictionary = {}
var enemy_pids: Array[int] = []

# --- instantâneo (atualizado em refresh())
var my_units: Array[Unit] = []
var my_power: float = 0.0
var vis_enemy_units: Array[Unit] = []
var vis_enemy_structs: Array[Entity] = []
var vis_enemy_power: float = 0.0
## entity_id -> Entity (estruturas inimigas já avistadas e ainda vivas)
var known_structs: Dictionary = {}
## entity_id da unidade -> papel ("capture", "wave", "expand", "retreat"); ausente = exército da base.
var roles: Dictionary = {}
## Valor (custo) inimigo visto por classe, com memória decrescente.
var class_value: Dictionary = {"infantry": 0.0, "vehicle": 0.0, "aircraft": 0.0}

# --- ameaças
var threats: Array[Unit] = []
var threat_pos: Vector3 = Vector3.INF
var threat_power: float = 0.0
var threat_main: bool = false
var threat_time: float = -1000.0
var hit_pos: Vector3 = Vector3.INF
var hit_time: float = -1000.0

# --- reservas de recursos (o planejador reserva; a produção respeita)
var reserve_sup: float = 0.0
var reserve_ene: float = 0.0

var _last_refresh: float = 0.0
var _asset_pts: Array[Vector3] = []


func setup(p_game: Game, p_player: PlayerState, p_cfg: Cfg) -> void:
	game = p_game
	pl = p_player
	pid = p_player.id
	P = p_cfg
	my_start = p_player.start_pos
	for p in game.players:
		if p.id == pid or p.team == C.HORDE_TEAM:
			continue
		if game.are_enemies(pid, p.id):
			enemy_starts[p.id] = p.start_pos


func release() -> void:
	game = null
	pl = null
	known_structs.clear()


# ------------------------------------------------------------------ percepção

func can_see(e: Entity) -> bool:
	if game == null or e == null or not is_instance_valid(e):
		return false
	var fog: FogOfWar = game.fog
	if fog == null or not fog.enabled:
		return true
	return fog.is_entity_visible_to_team(pl.team, e)


func main_hub() -> BaseHub:
	return game.get_main_hub(pid)


## Bases prontas do jogador (principal primeiro).
func my_hubs() -> Array[BaseHub]:
	var out: Array[BaseHub] = []
	var mh := main_hub()
	if mh != null and mh.is_ready():
		out.append(mh)
	for h in game.get_hubs(pid):
		if h != mh and h.alive and h.is_ready():
			out.append(h)
	return out


func home_pos() -> Vector3:
	var mh := main_hub()
	if mh != null:
		return mh.global_position
	for h in game.get_hubs(pid):
		if h.alive:
			return h.global_position
	return my_start


func alive_enemy_pids() -> Array[int]:
	var out: Array[int] = []
	for p in game.players:
		if p.id != pid and p.alive and p.team != C.HORDE_TEAM and game.are_enemies(pid, p.id):
			out.append(p.id)
	return out


## Posição inicial do inimigo vivo mais próximo de `from`.
func nearest_enemy_start(from: Vector3) -> Vector3:
	var best := Vector3.INF
	var bd := INF
	for epid in alive_enemy_pids():
		var sp: Vector3 = enemy_starts.get(epid, Vector3.INF)
		if not sp.is_finite():
			continue
		var d := C.dist2d(sp, from)
		if d < bd:
			bd = d
			best = sp
	return best


## Atualiza só a lista de unidades próprias (barato; usado entre avaliações completas).
func refresh_my_units() -> void:
	my_units.clear()
	my_power = 0.0
	for u in game.get_units(pid):
		if u.alive:
			my_units.append(u)
			my_power += u.get_power_rating()


func refresh() -> void:
	var now := game.elapsed
	var dt := clampf(now - _last_refresh, 0.05, 5.0)
	_last_refresh = now
	enemy_pids = alive_enemy_pids()
	# --- minhas unidades
	my_units.clear()
	my_power = 0.0
	for u in game.get_units(pid):
		if u.alive:
			my_units.append(u)
			my_power += u.get_power_rating()
	# --- inimigos visíveis
	vis_enemy_units.clear()
	vis_enemy_structs.clear()
	vis_enemy_power = 0.0
	var cur := {"infantry": 0.0, "vehicle": 0.0, "aircraft": 0.0}
	var hostile_pids: Array[int] = []
	for p in game.players:
		if p.id != pid and p.alive and game.are_enemies(pid, p.id):
			hostile_pids.append(p.id)
	for epid in hostile_pids:
		for u in game.get_units(epid):
			if not u.alive or not u.targetable or not can_see(u):
				continue
			vis_enemy_units.append(u)
			vis_enemy_power += u.get_power_rating()
			var cname := C.uclass_to_string(u.uclass)
			if cur.has(cname):
				cur[cname] = float(cur[cname]) + maxf(u.value, 40.0)
		for s in game.get_structures(epid):
			if not s.alive:
				continue
			if can_see(s):
				vis_enemy_structs.append(s)
				known_structs[s.entity_id] = s
	# memória de estruturas: remove as destruídas
	var dead: Array = []
	for k in known_structs.keys():
		var s: Variant = known_structs[k]
		if not is_instance_valid(s) or not (s as Entity).alive:
			dead.append(k)
	for k in dead:
		known_structs.erase(k)
	# memória decrescente da composição (meia-vida ~140 s)
	var decay := pow(0.995, dt)
	for cname in class_value.keys():
		class_value[cname] = maxf(float(class_value[cname]) * decay, float(cur[cname]))
	_scan_threats(now)


## Detecta inimigos visíveis perto de estruturas aliadas (ou pontos capturados) e golpes recentes.
func _scan_threats(now: float) -> void:
	threats.clear()
	threat_pos = Vector3.INF
	threat_power = 0.0
	threat_main = false
	_asset_pts.clear()
	var mh := main_hub()
	var hit_best: Entity = null
	for p in game.players:
		if p.team != pl.team or not p.alive:
			continue
		for s in game.get_structures(p.id):
			if not s.alive:
				continue
			_asset_pts.append(s.global_position)
			if p.id == pid and now - s.last_damage_time < 5.0:
				if hit_best == null or s.last_damage_time > hit_best.last_damage_time:
					hit_best = s
	for cp in game.get_capture_points():
		if cp.alive and cp.owner_id >= 0 and cp.team == pl.team:
			_asset_pts.append(cp.global_position)
	var r2 := 38.0 * 38.0
	var sum := Vector3.ZERO
	var wsum := 0.0
	for u in vis_enemy_units:
		if not u.alive:
			continue
		var up := u.global_position
		var near := false
		for ap in _asset_pts:
			if C.dist2d_sq(up, ap) <= r2:
				near = true
				break
		if not near:
			continue
		threats.append(u)
		var w := maxf(u.get_power_rating(), 5.0)
		threat_power += u.get_power_rating()
		sum += up * w
		wsum += w
		if mh != null and C.dist2d(up, mh.global_position) < 55.0:
			threat_main = true
	if wsum > 0.0:
		threat_pos = Vector3(sum.x / wsum, 0.0, sum.z / wsum)
		threat_time = now
	if hit_best != null:
		hit_pos = hit_best.global_position
		hit_time = hit_best.last_damage_time
		if not threat_pos.is_finite():
			# dano de origem invisível (artilharia, aéreo fora da visão): trata como ameaça pequena
			threat_pos = C.flat(hit_best.global_position)
			threat_power = maxf(threat_power, 60.0)
			threat_time = now


# ------------------------------------------------------------------ composição

## Pesos (soma 1) por classe inimiga: memória do que foi visto + um pequeno a priori.
func enemy_weights() -> Dictionary:
	var prior := {"infantry": 0.4, "vehicle": 0.35, "aircraft": 0.25}
	var strength := 160.0
	var total := 0.0
	var out := {}
	for cname in prior.keys():
		var v := float(class_value[cname]) + float(prior[cname]) * strength
		out[cname] = v
		total += v
	for cname in out.keys():
		out[cname] = float(out[cname]) / maxf(total, 1.0)
	return out


## Participação (0..1) de cada classe no valor do meu exército vivo.
func my_class_shares() -> Dictionary:
	var vals := {"infantry": 0.0, "vehicle": 0.0, "aircraft": 0.0}
	var total := 0.0
	for u in my_units:
		var cname := C.uclass_to_string(u.uclass)
		if vals.has(cname):
			var v := maxf(u.value, 40.0)
			vals[cname] = float(vals[cname]) + v
			total += v
	var out := {}
	for cname in vals.keys():
		out[cname] = (float(vals[cname]) / total) if total > 0.0 else 0.33
	return out


# ------------------------------------------------------------------ agrupamento

## Maior aglomerado (por valor) de entidades. Retorna {"pos", "count", "value", "members": Array}.
## Sem entidades: {"count": 0, "value": 0.0, "pos": Vector3.INF, "members": []}.
func find_cluster(ents: Array, radius: float) -> Dictionary:
	var res := {"pos": Vector3.INF, "count": 0, "value": 0.0, "members": []}
	if ents.is_empty():
		return res
	var cs := maxf(radius, 4.0)
	var cells := {}
	for e in ents:
		var ent: Entity = e
		var key := _cell_key(ent.global_position, cs)
		var arr: Array = cells.get(key, [])
		arr.append(ent)
		cells[key] = arr
	var best_sum := -1.0
	var best_key := 0
	for key in cells.keys():
		var cx := int(key) / 8192 - 1024
		var cz := int(key) % 8192 - 1024
		var s := 0.0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var k2 := (cx + dx + 1024) * 8192 + (cz + dz + 1024)
				var a: Variant = cells.get(k2, null)
				if a != null:
					for e in (a as Array):
						s += maxf((e as Entity).value, 40.0)
		if s > best_sum:
			best_sum = s
			best_key = int(key)
	# centro: média ponderada das entidades nas 9 células
	var bcx := best_key / 8192 - 1024
	var bcz := best_key % 8192 - 1024
	var center := Vector3.ZERO
	var wsum := 0.0
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var k3 := (bcx + dx + 1024) * 8192 + (bcz + dz + 1024)
			var a2: Variant = cells.get(k3, null)
			if a2 != null:
				for e in (a2 as Array):
					var w := maxf((e as Entity).value, 40.0)
					center += (e as Entity).global_position * w
					wsum += w
	if wsum <= 0.0:
		return res
	center /= wsum
	center.y = 0.0
	var members: Array = []
	var value := 0.0
	for e in ents:
		var ent2: Entity = e
		if C.dist2d(ent2.global_position, center) <= radius:
			members.append(ent2)
			value += maxf(ent2.value, 40.0)
	res["pos"] = center
	res["count"] = members.size()
	res["value"] = value
	res["members"] = members
	return res


static func _cell_key(pos: Vector3, cs: float) -> int:
	var cx := int(floor(pos.x / cs)) + 1024
	var cz := int(floor(pos.z / cs)) + 1024
	return clampi(cx, 0, 8191) * 8192 + clampi(cz, 0, 8191)


# ------------------------------------------------------------------ alvos

## Estruturas inimigas conhecidas e vivas.
func known_enemy_structs() -> Array[Entity]:
	var out: Array[Entity] = []
	for k in known_structs.keys():
		var s: Variant = known_structs[k]
		if is_instance_valid(s) and (s as Entity).alive and (s as Entity).owner_id >= 0 and game.are_enemies(pid, (s as Entity).owner_id):
			out.append(s)
	return out


## Valor estimado de defesa inimiga (torretas + unidades visíveis) perto de uma posição.
func enemy_power_near(pos: Vector3, radius: float) -> float:
	var total := 0.0
	for u in vis_enemy_units:
		if u.alive and C.dist2d(u.global_position, pos) <= radius:
			total += u.get_power_rating()
	for s in known_enemy_structs():
		if s is Turret and C.dist2d(s.global_position, pos) <= radius:
			total += 90.0
	return total
