extends Node
## Lint de conteúdo (agente de conteúdo): referências cruzadas, faixas de números legíveis, textos e
## regras de desenho (cada unidade com contra-dica, produção coerente com tiers, poderes escalonados).
## Uso: godot --headless --path . --quit-after 300 res://tests/content_data.tscn   (sai com 1 se houver erros)

var _errs: PackedStringArray = PackedStringArray()
var _warns: PackedStringArray = PackedStringArray()

const POWER_PARAMS := {
	"reveal": ["radius", "duration"],
	"strike": ["damage", "radius", "delay", "count", "pattern", "visual"],
	"beam": ["dps", "radius", "duration", "speed", "controllable"],
	"heal_zone": ["radius", "duration", "hps"],
	"buff_zone": ["radius", "duration", "mult", "affects"],
	"stun_zone": ["radius", "stun", "damage"],
	"dot_zone": ["radius", "duration", "dps"],
	"spawn": ["units", "pods"],
	"teleport": ["radius", "max_units"],
}
const ABILITY_PARAMS := {
	"aoe_damage": ["damage", "radius"], "single_shot": ["damage"], "dot_cone": ["dps", "duration", "range"],
	"salvo": ["count", "damage", "radius", "duration"], "self_buff": ["mult", "duration"],
	"emp_pulse": ["radius", "stun"], "aura_buff": ["radius", "mult", "duration"],
	"heal_pulse": ["radius", "heal"], "blink": ["distance"], "deploy_mode": ["range_mult", "damage_mult"],
	"spawn_drones": ["unit_id", "count", "duration"], "beam_channel": ["dps", "duration"],
}


func _e(msg: String) -> void:
	_errs.append(msg)


func _w(msg: String) -> void:
	_warns.append(msg)


func _ready() -> void:
	GameDB.load_all()
	for fid in GameDB.get_faction_ids():
		_check_faction(fid, GameDB.get_faction(fid))
	for w in _warns:
		print("AVISO: ", w)
	for e in _errs:
		printerr("CONTEUDO: ", e)
	print("ContentData: %d erros, %d avisos" % [_errs.size(), _warns.size()])
	get_tree().quit(1 if _errs.size() > 0 else 0)


func _cost_ok(who: String, c: Dictionary) -> void:
	for k in ["sup", "ene"]:
		var v: int = int(c.get(k, 0))
		if v % 5 != 0:
			_e("%s: custo %s=%d não é múltiplo de 5" % [who, k, v])


func _check_faction(fid: String, f: Dictionary) -> void:
	var units: Dictionary = f["units"]
	var blds: Dictionary = f["buildings"]
	var ups: Dictionary = f["upgrades"]
	var pws: Dictionary = f["powers"]
	if f["commanders"].size() != 2:
		_e("%s: precisa de exatamente 2 comandantes" % fid)
	if pws.size() != 8:
		_e("%s: precisa de 8 poderes (tem %d)" % [fid, pws.size()])
	if ups.size() < 6 or ups.size() > 8:
		_e("%s: melhorias fora de 6..8 (%d)" % [fid, ups.size()])
	for k in ["desc", "lore", "style"]:
		if str(f.get(k, "")) == "":
			_e("%s: texto '%s' vazio" % [fid, k])
	if not f.has("colors") or not f.has("mechanic"):
		_e("%s: colors/mechanic ausentes" % fid)
	# base
	var hub: Dictionary = f["hub"]
	if hub["model"] != "%s_hub" % fid:
		_e("%s: modelo da base incorreto" % fid)
	var lv: Array = hub["levels"]
	if lv.size() != 3:
		_e("%s: base precisa de 3 níveis" % fid)
	else:
		var slots: Array = [4, 5, 6]
		for i in 3:
			if int(lv[i]["slots"]) != slots[i]:
				_e("%s: slots do nível %d != %d" % [fid, i + 1, slots[i]])
			if i > 0:
				_cost_ok("%s/hub nv%d" % [fid, i + 1], lv[i]["cost"])
				if float(lv[i]["income"]["sup"]) <= float(lv[i - 1]["income"]["sup"]):
					_e("%s: renda da base não cresce no nível %d" % [fid, i + 1])
	if int(hub.get("turret_slots", 0)) != 2:
		_e("%s: turret_slots != 2" % fid)
	# prédios
	var produced := {}
	var researched := {}
	for bid in blds.keys():
		var b: Dictionary = blds[bid]
		var who := "%s/%s" % [fid, bid]
		if b["model"] != "%s_%s" % [fid, bid]:
			_e("%s: modelo '%s' fora da convenção" % [who, b["model"]])
		_cost_ok(who, b["cost"])
		var bt := float(b["build_time"])
		if bt < 5.0 or bt > 40.0:
			_e("%s: build_time %.0f fora de 5..40" % [who, bt])
		if not b.has("upgrade") or not (b["upgrade"] as Dictionary).has("cost"):
			_e("%s: sem melhoria de tier 2" % who)
		else:
			_cost_ok(who + " (up)", b["upgrade"]["cost"])
		if str(b.get("desc", "")) == "" or str(b.get("full_name", "")) == "":
			_e("%s: textos vazios" % who)
		for uid in b.get("produces", []):
			produced[uid] = bid
		for rid in b.get("research", []):
			researched[rid] = bid
		if b["role"] == "economy":
			if float(b["income_t2"]["sup"]) + float(b["income_t2"]["ene"]) <= float(b["income"]["sup"]) + float(b["income"]["ene"]):
				_e("%s: income_t2 não supera income" % who)
	for uid in ups.keys():
		if not researched.has(uid):
			_e("%s: melhoria '%s' não é pesquisada em nenhum prédio" % [fid, uid])
		var up: Dictionary = ups[uid]
		_cost_ok("%s/%s" % [fid, uid], up["cost"])
		if (up["effects"] as Array).is_empty():
			_e("%s/%s: sem efeitos" % [fid, uid])
		if int(up["tier"]) not in [1, 2]:
			_e("%s/%s: tier inválido" % [fid, uid])
	# unidades
	for uid in units.keys():
		var u: Dictionary = units[uid]
		var who := "%s/%s" % [fid, uid]
		var temp: bool = float(u.get("temporary", 0.0)) > 0.0 or float(u.get("speed", 1.0)) <= 0.0
		var cls: String = u["class"]
		if u["model"] != uid:
			_e("%s: model != id" % who)
		if not temp:
			if not produced.has(uid):
				_e("%s: não é produzida por nenhum prédio" % who)
			elif produced[uid] != u.get("building", ""):
				_e("%s: campo building '%s' difere de quem produz '%s'" % [who, u.get("building", ""), produced[uid]])
			_cost_ok(who, u["cost"])
			var bt := float(u["build_time"])
			if bt < 5.0 or bt > 40.0:
				_e("%s: build_time %.0f fora de 5..40" % [who, bt])
			if str(u.get("counters", "")) == "":
				_e("%s: sem texto 'counters'" % who)
			if int(u["tier"]) == 2 and int(u.get("hub_level", 1)) < 1:
				_e("%s: hub_level inválido" % who)
		for k in ["name", "short", "desc", "role"]:
			if str(u.get(k, "")) == "":
				_e("%s: texto '%s' vazio" % [who, k])
		var sq: int = int(u.get("squad_size", 1))
		if cls == "infantry" and not temp and (sq < 2 or sq > 5):
			_e("%s: squad_size %d fora de 2..5" % [who, sq])
		if cls != "infantry" and sq != 1:
			_e("%s: squad_size != 1 para não-infantaria" % who)
		if cls == "aircraft":
			var fh: float = float(u.get("fly_height", 0.0))
			if fh < 7.0 or fh > 11.0:
				_e("%s: fly_height %.1f fora de 7..11" % [who, fh])
			var sp: float = float(u["speed"])
			if not temp and (sp < 9.0 or sp > 14.0):
				_w("%s: velocidade de aeronave %.1f fora de 9..14" % [who, sp])
		elif float(u.get("fly_height", 0.0)) != 0.0:
			_e("%s: fly_height em unidade terrestre" % who)
		if cls == "infantry" and bool(u.get("can_capture", false)) == false and not temp:
			_w("%s: infantaria sem can_capture" % who)
		if cls != "infantry" and bool(u.get("can_capture", false)):
			_e("%s: só infantaria captura" % who)
		var r: float = float(u["radius"])
		if cls == "vehicle" and not temp and (r < 1.8 or r > 3.5):
			_e("%s: raio de veículo %.1f fora de 1.8..3.5" % [who, r])
		var vis: float = float(u["vision"])
		if not temp and (vis < 20.0 or vis > 34.0):
			_e("%s: visão %.0f fora de 20..34" % [who, vis])
		var w: Dictionary = u["weapon"]
		var rng: float = float(w.get("range", 0.0))
		var melee: bool = str(w.get("projectile", "")) == "melee"
		if not temp and ((rng < 3.0 and not melee) or rng > 45.0):
			_e("%s: alcance %.1f fora de 3..45" % [who, rng])
		if float(w.get("min_range", 0.0)) >= rng and rng > 0.0:
			_e("%s: min_range >= range" % who)
		if not bool(w.get("hits_air", true)) and not bool(w.get("hits_ground", true)):
			_e("%s: arma não acerta nada" % who)
		if float(w.get("damage", 0.0)) <= 0.0 or float(w.get("cooldown", 0.0)) <= 0.0:
			_e("%s: dano/cooldown inválidos" % who)
		var ab: Dictionary = u.get("ability", {})
		if not ab.is_empty():
			var t: String = ab.get("type", "")
			for p in ABILITY_PARAMS.get(t, []):
				if not ab.has(p):
					_e("%s: habilidade %s sem parâmetro '%s'" % [who, t, p])
			for k in ["id", "name", "desc", "cooldown", "target"]:
				if not ab.has(k):
					_e("%s: habilidade sem '%s'" % [who, k])
			if ab.get("target", "") not in ["point", "enemy", "self"]:
				_e("%s: alvo de habilidade inválido" % who)
		# classes: nenhuma unidade pode ser "sem resposta"
	# poderes
	var tiers := {}
	for cid in f["commanders"].keys():
		var c: Dictionary = f["commanders"][cid]
		var pl: Array = c["powers"]
		if pl.size() != 4:
			_e("%s/%s: precisa de 4 poderes" % [fid, cid])
			continue
		if not c["passive"].has("mods") or (c["passive"]["mods"] as Dictionary).is_empty():
			_e("%s/%s: passiva sem mods" % [fid, cid])
		var prev_lp := 0
		for i in 4:
			var p: Dictionary = pws[pl[i]]
			var who := "%s/%s" % [fid, pl[i]]
			if int(p["tier"]) != i + 1:
				_e("%s: tier %d deveria ser %d" % [who, int(p["tier"]), i + 1])
			if int(p["lp_cost"]) < prev_lp:
				_e("%s: lp_cost não escalona" % who)
			prev_lp = int(p["lp_cost"])
			if i == 3 and int(p["requires"]["hub_level"]) != 3:
				_e("%s: supremo exige base nível 3" % who)
			if i == 2 and int(p["requires"]["hub_level"]) < 2:
				_w("%s: poder de tier 3 sem exigir base nível 2" % who)
			if str(p.get("desc", "")) == "" or str(p.get("name", "")) == "":
				_e("%s: textos vazios" % who)
			var eff: Dictionary = p["effect"]
			for k in POWER_PARAMS.get(eff["type"], []):
				if not eff.has(k):
					_e("%s: efeito %s sem '%s'" % [who, eff["type"], k])
			if p["target"] not in ["point", "none"]:
				_e("%s: alvo inválido" % who)
			tiers[pl[i]] = true
	for pid in pws.keys():
		if not tiers.has(pid):
			_e("%s: poder '%s' não pertence a nenhum comandante" % [fid, pid])
	# torreta
	var t: Dictionary = f["turrets"]["turret"]
	if t["model"] != "%s_turret" % fid:
		_e("%s: modelo da torreta incorreto" % fid)
	if not t.has("upgrade") or not (t["upgrade"] as Dictionary).has("weapon"):
		_e("%s: torreta sem melhoria" % fid)
	# cobertura de classes: a facção precisa de anti-ar e anti-blindado
	var aa := 0
	var at := 0
	for uid in units.keys():
		var u: Dictionary = units[uid]
		var w: Dictionary = u["weapon"]
		if bool(w.get("hits_air", true)):
			aa += 1
		var bv: Dictionary = w.get("bonus_vs", {})
		if float(bv.get("vehicle", 1.0)) >= 1.5 or str(u.get("role", "")).contains("anti-tanque"):
			at += 1
	if aa < 3 or at < 1:
		_e("%s: cobertura de counters insuficiente (aa=%d, at=%d)" % [fid, aa, at])
