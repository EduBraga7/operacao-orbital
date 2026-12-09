extends Node
## Valida os dados do jogo (GameDB.validate) e imprime um resumo do conteúdo.
## Uso: godot --headless --path . res://tests/DataCheck.tscn


func _ready() -> void:
	GameDB.load_all()
	var errs := GameDB.validate()
	for fid in GameDB.get_faction_ids():
		var f := GameDB.get_faction(fid)
		print("Facção %s (%s): %d unidades, %d prédios, %d melhorias, %d comandantes, %d poderes" % [
			fid, f.get("name", "?"), f.get("units", {}).size(), f.get("buildings", {}).size(),
			f.get("upgrades", {}).size(), f.get("commanders", {}).size(), f.get("powers", {}).size()])
	for mid in GameDB.get_map_ids():
		var m := GameDB.get_map(mid)
		print("Mapa %s (%s): %d jogadores, bioma %s" % [mid, m.get("name", "?"), int(m.get("max_players", 0)), m.get("biome", "?")])
	for e in errs:
		printerr("DADOS: ", e)
	print("DataCheck: %d erros" % errs.size())
	get_tree().quit(1 if errs.size() > 0 else 0)
