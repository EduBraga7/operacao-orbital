extends Node
## Autoload "GameDB": registro de dados do jogo (facções, mapas, modos).
## OWNER: arquiteto. Os dados vêm de scripts em res://scripts/data/ (OWNER: agente de conteúdo).
##
## Cada facção:  res://scripts/data/factions/faction_<id>.gd  -> static func data() -> Dictionary
## Cada mapa:    res://scripts/data/maps/map_<id>.gd           -> static func data() -> Dictionary
## Modos:        res://scripts/data/modes.gd                    -> static func data() -> Array
## Esquemas completos em docs/ARCHITECTURE.md (seção "Esquemas de dados").

const FACTION_IDS: Array[String] = ["cet", "cx", "vs"]
const MAP_IDS: Array[String] = ["cratera_kepler", "vale_thule", "plato_ferrugem", "selva_kaeli", "campo_treino"]

var _factions: Dictionary = {}
var _maps: Dictionary = {}
var _modes: Array = []
var _loaded := false


func _ready() -> void:
	load_all()


func load_all() -> void:
	if _loaded:
		return
	_loaded = true
	for fid in FACTION_IDS:
		var path := "res://scripts/data/factions/faction_%s.gd" % fid
		var d: Variant = _load_data(path)
		if d is Dictionary and not (d as Dictionary).is_empty():
			_factions[fid] = d
		else:
			push_error("GameDB: facção inválida ou ausente: %s" % path)
	for mid in MAP_IDS:
		var path := "res://scripts/data/maps/map_%s.gd" % mid
		var d: Variant = _load_data(path)
		if d is Dictionary and not (d as Dictionary).is_empty():
			_maps[mid] = d
		else:
			push_error("GameDB: mapa inválido ou ausente: %s" % path)
	var m: Variant = _load_data("res://scripts/data/modes.gd")
	if m is Array:
		_modes = m


func _load_data(path: String) -> Variant:
	if not ResourceLoader.exists(path):
		return null
	var scr: Script = load(path)
	if scr == null:
		return null
	return scr.call("data")


# --------------------------------------------------------------------- facções

func get_faction_ids() -> Array[String]:
	if not _loaded:
		load_all()
	var out: Array[String] = []
	for fid in FACTION_IDS:
		if _factions.has(fid):
			out.append(fid)
	return out


func get_faction(fid: String) -> Dictionary:
	if not _loaded:
		load_all()
	return _factions.get(fid, {})


func get_unit(fid: String, unit_id: String) -> Dictionary:
	return get_faction(fid).get("units", {}).get(unit_id, {})


func get_building(fid: String, building_id: String) -> Dictionary:
	return get_faction(fid).get("buildings", {}).get(building_id, {})


func get_turret(fid: String, turret_id: String) -> Dictionary:
	return get_faction(fid).get("turrets", {}).get(turret_id, {})


func get_upgrade(fid: String, upgrade_id: String) -> Dictionary:
	return get_faction(fid).get("upgrades", {}).get(upgrade_id, {})


func get_power(fid: String, power_id: String) -> Dictionary:
	return get_faction(fid).get("powers", {}).get(power_id, {})


func get_commander(fid: String, commander_id: String) -> Dictionary:
	return get_faction(fid).get("commanders", {}).get(commander_id, {})


## Lista de dicionários de comandantes da facção (ordem estável).
func get_commanders(fid: String) -> Array:
	var cmds: Dictionary = get_faction(fid).get("commanders", {})
	var out: Array = []
	for k in cmds.keys():
		out.append(cmds[k])
	return out


func get_hub(fid: String) -> Dictionary:
	return get_faction(fid).get("hub", {})


## Busca uma unidade em qualquer facção (útil para invocações/hordas).
func find_unit_any(unit_id: String) -> Dictionary:
	for fid in _factions.keys():
		var u := get_unit(fid, unit_id)
		if not u.is_empty():
			return u
	return {}


func faction_of_unit(unit_id: String) -> String:
	for fid in _factions.keys():
		if not get_unit(fid, unit_id).is_empty():
			return fid
	return ""


# ----------------------------------------------------------------------- mapas

func get_map_ids() -> Array[String]:
	if not _loaded:
		load_all()
	var out: Array[String] = []
	for mid in MAP_IDS:
		if _maps.has(mid):
			out.append(mid)
	return out


func get_map(map_id: String) -> Dictionary:
	if not _loaded:
		load_all()
	return _maps.get(map_id, {})


# ----------------------------------------------------------------------- modos

func get_modes() -> Array:
	if not _loaded:
		load_all()
	return _modes


func get_mode(mode_id: String) -> Dictionary:
	for m in _modes:
		if m is Dictionary and m.get("id", "") == mode_id:
			return m
	return {}


# ------------------------------------------------------------------- validação

## Verifica referências cruzadas dos dados. Retorna lista de erros (vazia = ok).
func validate() -> PackedStringArray:
	var errs := PackedStringArray()
	const ABILITY_TYPES := ["aoe_damage", "single_shot", "dot_cone", "salvo", "self_buff", "emp_pulse",
		"aura_buff", "heal_pulse", "blink", "deploy_mode", "spawn_drones", "beam_channel"]
	const POWER_TYPES := ["reveal", "strike", "beam", "heal_zone", "buff_zone", "stun_zone", "dot_zone", "spawn", "teleport"]
	const PROJECTILES := ["bullet", "plasma", "rocket", "shell", "laser", "flame", "melee", "missile", "artillery", "beam"]
	const BUILDING_IDS := ["supply", "power", "barracks", "garage", "hangar", "armory"]
	for fid in _factions.keys():
		var f: Dictionary = _factions[fid]
		for key in ["id", "name", "short", "hub", "buildings", "units", "turrets", "upgrades", "commanders", "powers", "start_units"]:
			if not f.has(key):
				errs.append("%s: campo '%s' ausente" % [fid, key])
		var units: Dictionary = f.get("units", {})
		var buildings: Dictionary = f.get("buildings", {})
		for bid in BUILDING_IDS:
			if not buildings.has(bid):
				errs.append("%s: prédio obrigatório '%s' ausente" % [fid, bid])
		for bid in buildings.keys():
			var b: Dictionary = buildings[bid]
			for uid in b.get("produces", []):
				if not units.has(uid):
					errs.append("%s/%s: produz unidade inexistente '%s'" % [fid, bid, uid])
			for upid in b.get("research", []):
				if not f.get("upgrades", {}).has(upid):
					errs.append("%s/%s: pesquisa inexistente '%s'" % [fid, bid, upid])
		for uid in units.keys():
			var u: Dictionary = units[uid]
			for key in ["id", "name", "class", "cost", "pop", "build_time", "hp", "speed", "radius", "vision", "weapon", "model"]:
				if not u.has(key):
					errs.append("%s/%s: campo '%s' ausente" % [fid, uid, key])
			if u.get("id", "") != uid:
				errs.append("%s/%s: id interno diferente da chave" % [fid, uid])
			var w: Dictionary = u.get("weapon", {})
			if not w.is_empty() and not PROJECTILES.has(w.get("projectile", "")):
				errs.append("%s/%s: projétil desconhecido '%s'" % [fid, uid, w.get("projectile", "")])
			var ab: Dictionary = u.get("ability", {})
			if not ab.is_empty():
				if not ABILITY_TYPES.has(ab.get("type", "")):
					errs.append("%s/%s: tipo de habilidade desconhecido '%s'" % [fid, uid, ab.get("type", "")])
				if ab.get("type", "") == "spawn_drones" and not units.has(ab.get("unit_id", "")):
					errs.append("%s/%s: spawn_drones com unit_id inexistente" % [fid, uid])
		for uid in f.get("start_units", []):
			if not units.has(uid):
				errs.append("%s: start_unit inexistente '%s'" % [fid, uid])
		var powers: Dictionary = f.get("powers", {})
		for pid in powers.keys():
			var p: Dictionary = powers[pid]
			var eff: Dictionary = p.get("effect", {})
			if not POWER_TYPES.has(eff.get("type", "")):
				errs.append("%s/%s: tipo de poder desconhecido '%s'" % [fid, pid, eff.get("type", "")])
			if eff.get("type", "") == "spawn":
				for entry in eff.get("units", []):
					if find_unit_any(str(entry.get("id", ""))).is_empty():
						errs.append("%s/%s: spawn de unidade inexistente '%s'" % [fid, pid, entry.get("id", "")])
		for cid in f.get("commanders", {}).keys():
			for pid in f["commanders"][cid].get("powers", []):
				if not powers.has(pid):
					errs.append("%s/%s: comandante referencia poder inexistente '%s'" % [fid, cid, pid])
		for tid in f.get("turrets", {}).keys():
			if f["turrets"][tid].get("weapon", {}).is_empty():
				errs.append("%s/%s: torreta sem arma" % [fid, tid])
	for mid in _maps.keys():
		var m: Dictionary = _maps[mid]
		for key in ["id", "name", "size", "biome", "max_players", "start_sites"]:
			if not m.has(key):
				errs.append("mapa %s: campo '%s' ausente" % [mid, key])
		if m.get("start_sites", []).size() < int(m.get("max_players", 2)):
			errs.append("mapa %s: start_sites < max_players" % mid)
	return errs
