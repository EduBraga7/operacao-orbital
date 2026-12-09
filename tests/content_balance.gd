extends Node
## Tabela de balanceamento (agente de conteúdo): poder = DPS x VidaEfetiva / custo^2 (lei quadrada de Lanchester)
## e matriz de confrontos com orçamento igual (razão > 1 = linha vence coluna).
## Uso: godot --headless --path . --quit-after 300 res://tests/content_balance.tscn [-- --matrix]
## Heurísticas: VS +15% dano (sinergia média) e custo efetivo -10% (reciclagem); CET veículos +5% vida (reparo).

var _rows: Array[Dictionary] = []


func _ready() -> void:
	var show_matrix := "--matrix" in OS.get_cmdline_user_args()
	var solve := "--solve" in OS.get_cmdline_user_args()
	GameDB.load_all()
	for fid in GameDB.get_faction_ids():
		var f := GameDB.get_faction(fid)
		var units: Dictionary = f.get("units", {})
		for uid in units.keys():
			var u: Dictionary = units[uid]
			if int(u.get("pop", 0)) <= 0 and float(u.get("temporary", 0.0)) > 0.0:
				continue
			if float(u.get("speed", 1.0)) <= 0.0:
				continue
			_rows.append(_make_row(fid, u))
	if solve:
		_solve()
		get_tree().quit(0)
		return
	_print_table()
	if show_matrix:
		_print_matrix()
	get_tree().quit(0)


func _make_row(fid: String, u: Dictionary) -> Dictionary:
	var cost: Dictionary = u.get("cost", {})
	var c := float(cost.get("sup", 0)) + float(cost.get("ene", 0))
	if fid == "vs":
		c *= 0.9
	return {"fid": fid, "u": u, "id": str(u.get("id", "")), "cls": str(u.get("class", "infantry")), "cost": c}


func _splash_mult(w: Dictionary, target_cls: String) -> float:
	var s := float(w.get("splash", 0.0))
	if s <= 0.0 or target_cls == "building":
		return 1.0
	return 1.0 + 0.06 * s


func _abil_dps(u: Dictionary, target_cls: String) -> float:
	var a: Dictionary = u.get("ability", {})
	if a.is_empty():
		return 0.0
	var cd := maxf(float(a.get("cooldown", 30.0)), 1.0)
	var t := str(a.get("type", ""))
	var ucls := str(u.get("class", "infantry"))
	var rps := CombatRules.rps_mult(C.uclass_from_string(ucls), C.uclass_from_string(target_cls))
	match t:
		"aoe_damage":
			return float(a.get("damage", 0)) * 0.6 * rps / cd
		"single_shot":
			return float(a.get("damage", 0)) * rps / cd
		"salvo":
			return float(a.get("count", 1)) * float(a.get("damage", 0)) * 0.6 * rps / cd
		"dot_cone":
			return float(a.get("dps", 0)) * float(a.get("duration", 0)) * 0.6 / cd
		"beam_channel":
			return float(a.get("dps", 0)) * float(a.get("duration", 0)) / cd
		"spawn_drones":
			var du: Dictionary = GameDB.find_unit_any(str(a.get("unit_id", "")))
			if du.is_empty():
				return 0.0
			var dw: Dictionary = du.get("weapon", {})
			var drps := CombatRules.rps_mult(C.UClass.AIRCRAFT, C.uclass_from_string(target_cls))
			var ddps := float(dw.get("damage", 0.0)) / maxf(float(dw.get("cooldown", 1.0)), 0.05) * drps
			return ddps * float(a.get("count", 1)) * minf(float(a.get("duration", 0)) / cd, 1.0) * 0.8
	return 0.0


## DPS da unidade contra a classe alvo (arma + habilidade).
func dps_vs(u: Dictionary, target_cls: String, with_ability: bool = true) -> float:
	var w: Dictionary = u.get("weapon", {})
	if w.is_empty():
		return 0.0
	if target_cls == "aircraft" and not bool(w.get("hits_air", true)):
		return 0.0 if not with_ability else _abil_dps(u, target_cls) * 0.5
	if target_cls != "aircraft" and not bool(w.get("hits_ground", true)):
		return 0.0
	var ucls := str(u.get("class", "infantry"))
	var rps := CombatRules.rps_mult(C.uclass_from_string(ucls), C.uclass_from_string(target_cls))
	var bonus: float = float(w.get("bonus_vs", {}).get(target_cls, 1.0))
	var base := float(w.get("damage", 0.0)) / maxf(float(w.get("cooldown", 1.0)), 0.05)
	var d := base * rps * bonus * _splash_mult(w, target_cls)
	if with_ability:
		d += _abil_dps(u, target_cls)
	return d


func ehp_vs(u: Dictionary, attacker_w: Dictionary, fid: String) -> float:
	var sh := 0.0 if bool(attacker_w.get("ignore_shield", false)) else float(u.get("shield", 0.0))
	var armor := clampf(float(u.get("armor", 0.0)), 0.0, 0.9)
	var e := (float(u.get("hp", 0.0)) + sh) / (1.0 - armor)
	if fid == "cet" and str(u.get("class", "")) == "vehicle":
		e *= 1.05
	return e


func power(a: Dictionary, b: Dictionary) -> float:
	var u: Dictionary = a["u"]
	var d := dps_vs(u, str(b["cls"]))
	if str(a["fid"]) == "vs":
		d *= 1.15
	var e := ehp_vs(u, (b["u"] as Dictionary).get("weapon", {}), str(a["fid"]))
	return d * e / (float(a["cost"]) * float(a["cost"]))


func matchup(a: Dictionary, b: Dictionary) -> float:
	var pa := power(a, b)
	var pb := power(b, a)
	if pa <= 0.0 and pb <= 0.0:
		return 1.0
	if pb <= 0.0:
		return 9.9
	return minf(pa / pb, 9.9)


func _print_table() -> void:
	print("== PODER = DPS x VIDA_EF / CUSTO^2 (x1000, vs infantaria / veiculo / aeronave) ==")
	print("%-18s %-8s %5s %5s %6s %5s | %6s %6s %6s | %s" % ["unidade", "classe", "custo", "hp+sh", "dps", "sec", "vs_inf", "vs_veh", "vs_air", "pop"])
	for r in _rows:
		var u: Dictionary = r["u"]
		var w: Dictionary = u.get("weapon", {})
		var base := float(w.get("damage", 0.0)) / maxf(float(w.get("cooldown", 1.0)), 0.05)
		var hp_sh := float(u.get("hp", 0.0)) + float(u.get("shield", 0.0))
		var line := "%-18s %-8s %5d %5d %6.1f %5.1f |" % [r["id"], r["cls"], int(r["cost"]), int(hp_sh), base, float(w.get("range", 0.0))]
		for tc in ["infantry", "vehicle", "aircraft"]:
			var fake := {"cls": tc, "u": {"weapon": {}, "shield": 0, "armor": 0.0, "hp": 1.0, "class": tc}}
			var d := dps_vs(u, tc)
			if str(r["fid"]) == "vs":
				d *= 1.15
			var e := ehp_vs(u, {}, str(r["fid"]))
			var p := d * e / (float(r["cost"]) * float(r["cost"])) * 1000.0
			line += " %6.0f" % p
			fake.clear()
		line += " | %d" % int(u.get("pop", 0))
		print(line)


func _short(r: Dictionary) -> String:
	var s: String = str(r["id"])
	var idx := s.find("_")
	s = s.substr(idx + 1) if idx >= 0 else s
	return s.substr(0, 4)


func _print_matrix() -> void:
	print("== MATRIZ (linha vs coluna; >1 = linha vence com orçamento igual) ==")
	var head := "%-18s" % ""
	for r in _rows:
		head += " %4s" % (str(r["fid"]).substr(0, 1) + _short(r).substr(0, 3))
	print(head)
	for a in _rows:
		var line := "%-18s" % a["id"]
		for b in _rows:
			line += " %4.1f" % matchup(a, b)
		print(line)


## Alvos de poder (x1000) por unidade: [classe de referência, poder alvo].
const TARGETS := {
	"cet_riflemen": ["infantry", 540], "cet_engineers": ["infantry", 130], "cet_rocketeers": ["vehicle", 950],
	"cet_falcon": ["infantry", 780], "cet_titan": ["infantry", 750], "cet_bastion": ["infantry", 450],
	"cet_wasp": ["aircraft", 520], "cet_condor": ["vehicle", 760],
	"cx_stingers": ["infantry", 600], "cx_weavers": ["infantry", 140], "cx_plasma_hunters": ["vehicle", 1050],
	"cx_specter": ["infantry", 840], "cx_colossus": ["infantry", 840], "cx_phase_blade": ["infantry", 800],
	"cx_manta": ["vehicle", 860], "cx_devastator": ["aircraft", 570],
	"vs_sentinels": ["infantry", 540], "vs_menders": ["infantry", 130], "vs_lancers": ["vehicle", 950],
	"vs_strider": ["infantry", 750], "vs_monolith": ["infantry", 720], "vs_swarmer": ["infantry", 400],
	"vs_prism": ["aircraft", 520], "vs_ark": ["vehicle", 760],
}


func _solve() -> void:
	print("== SUGESTÃO DE DANO (arma) para atingir o poder-alvo ==")
	for r in _rows:
		var id: String = r["id"]
		if not TARGETS.has(id):
			continue
		var u: Dictionary = r["u"]
		var w: Dictionary = u.get("weapon", {})
		var ref: String = TARGETS[id][0]
		var target_pow: float = float(TARGETS[id][1]) / 1000.0
		var fake := {"fid": "x", "cls": ref, "u": {"weapon": {}, "shield": 0, "armor": 0.0, "hp": 1.0, "class": ref}}
		var e := ehp_vs(u, {}, str(r["fid"]))
		var need := target_pow * float(r["cost"]) * float(r["cost"]) / e
		if str(r["fid"]) == "vs":
			need /= 1.15
		var abil := _abil_dps(u, ref)
		var rps := CombatRules.rps_mult(C.uclass_from_string(str(r["cls"])), C.uclass_from_string(ref))
		var bonus: float = float(w.get("bonus_vs", {}).get(ref, 1.0))
		var base_dps := (need - abil) / maxf(rps * bonus * _splash_mult(w, ref), 0.01)
		var dmg := base_dps * float(w.get("cooldown", 1.0))
		print("%-18s dano %6.1f  (atual %5.1f)  hab_dps %.1f" % [id, dmg, float(w.get("damage", 0.0)), abil])
		fake.clear()
