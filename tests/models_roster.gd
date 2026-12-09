extends RefCounted
## Tabela de unidades/prédios usada pelos testes de Models (independe do agente de conteúdo).

const UNITS := {
	"cet": [
		["cet_riflemen", "infantry", 4, 1.6], ["cet_engineers", "infantry", 2, 1.4], ["cet_rocketeers", "infantry", 3, 1.5],
		["cet_falcon", "vehicle", 1, 1.9], ["cet_titan", "vehicle", 1, 3.0], ["cet_bastion", "vehicle", 1, 2.8],
		["cet_wasp", "aircraft", 1, 2.0], ["cet_condor", "aircraft", 1, 3.5]],
	"cx": [
		["cx_stingers", "infantry", 5, 1.7], ["cx_weavers", "infantry", 2, 1.4], ["cx_plasma_hunters", "infantry", 3, 1.5],
		["cx_specter", "vehicle", 1, 1.9], ["cx_colossus", "vehicle", 1, 3.2], ["cx_phase_blade", "vehicle", 1, 2.4],
		["cx_manta", "aircraft", 1, 2.6], ["cx_devastator", "aircraft", 1, 3.4]],
	"vs": [
		["vs_sentinels", "infantry", 3, 1.5], ["vs_menders", "infantry", 2, 1.4], ["vs_lancers", "infantry", 2, 1.4],
		["vs_strider", "vehicle", 1, 2.0], ["vs_monolith", "vehicle", 1, 3.0], ["vs_swarmer", "vehicle", 1, 2.8],
		["vs_prism", "aircraft", 1, 2.0], ["vs_ark", "aircraft", 1, 3.6], ["vs_drone", "aircraft", 1, 1.0],
		["vs_ghost_tower", "vehicle", 1, 1.6]],
}
const BUILDINGS: Array[String] = ["supply", "power", "barracks", "garage", "hangar", "armory"]
const PROP_IDS: Array[String] = [
	"rock_small_a", "rock_small_b", "rock_large_a", "rock_large_b", "cliff_a", "crystal_a", "crystal_b", "wreck_a", "wreck_b",
	"plant_a", "plant_b", "spire_a", "debris_a", "supply_crate", "capture_supply", "capture_energy", "capture_control", "expansion_pad"]
const BIOMES: Array[String] = ["desert", "ice", "volcanic", "jungle", "lunar"]


static func unit_def(row: Array) -> Dictionary:
	var uid: String = row[0]
	return {"id": uid, "model": uid, "class": row[1], "squad_size": row[2], "radius": row[3], "model_scale": 1.0, "height": 1.9}
