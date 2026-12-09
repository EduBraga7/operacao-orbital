extends Node
## Despeja tabelas em Markdown (unidades, prédios, poderes) para a documentação (docs/GDD.md).
## Uso: godot --headless --path . --quit-after 300 res://tests/content_dump.tscn -- --out=C:/caminho/dump.md


func _ready() -> void:
	GameDB.load_all()
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	var s := ""
	var cls_pt := {"infantry": "Infantaria", "vehicle": "Veículo", "aircraft": "Aeronave"}
	var eff_pt := {"reveal": "revelação", "strike": "ataque em área", "beam": "feixe controlável", "heal_zone": "zona de cura", "buff_zone": "zona de reforço",
		"stun_zone": "zona de atordoamento", "dot_zone": "zona de dano contínuo", "spawn": "invocação", "teleport": "teletransporte"}
	for fid in GameDB.get_faction_ids():
		var f := GameDB.get_faction(fid)
		s += "### %s\n\n" % f["name"]
		var h: Dictionary = f["hub"]
		var lv: Array = h["levels"]
		s += "**Base:** %s (vida %d).

" % [h["name"], int(h["hp"])]
		for l in lv:
			s += "N%d %d slots, pop %d, renda %s S/s e %s E/s%s; " % [int(l["level"]), int(l["slots"]), int(l["pop"]), str(l["income"]["sup"]), str(l["income"]["ene"]),
				"" if not l.has("cost") else " (custo %d/%d, %ds)" % [int(l["cost"]["sup"]), int(l["cost"]["ene"]), int(l["time"])]]
		s += "\n\n| Prédio | Custo | Tempo | Vida | Base | Função |\n|---|---|---|---|---|---|\n"
		for bid in f["buildings"].keys():
			var b: Dictionary = f["buildings"][bid]
			var fn := ""
			if b["role"] == "economy":
				fn = "renda %s/%s (T2 %s/%s)" % [str(b["income"]["sup"]), str(b["income"]["ene"]), str(b["income_t2"]["sup"]), str(b["income_t2"]["ene"])]
			elif b["role"] == "production":
				var names: Array = []
				for pu in b["produces"]:
					names.append(f["units"][pu]["short"])
				fn = "produz " + ", ".join(names)
			else:
				fn = "pesquisa %d melhorias" % (b["research"] as Array).size()
			s += "| %s | %d/%d | %ds | %d | N%d | %s |\n" % [b["name"], int(b["cost"]["sup"]), int(b["cost"]["ene"]), int(b["build_time"]), int(b["hp"]), int(b["hub_level"]), fn]
		s += "\n| Unidade | Classe | Prédio | Custo | Pop | Vida(+esc) | Dano/s | Alc. | Habilidade |\n|---|---|---|---|---|---|---|---|---|\n"
		for uid in f["units"].keys():
			var u: Dictionary = f["units"][uid]
			var w: Dictionary = u["weapon"]
			var ab: Dictionary = u.get("ability", {})
			var dps := float(w["damage"]) / float(w["cooldown"])
			s += "| %s | %s | %s | %d/%d | %d | %d%s | %.0f | %d | %s |\n" % [u["name"], cls_pt[u["class"]], "(invocada)" if str(u.get("building", "")) == "" else str(f["buildings"][u["building"]]["name"]) + " T" + str(u["tier"]),
				int(u["cost"]["sup"]), int(u["cost"]["ene"]), int(u["pop"]), int(u["hp"]), "" if float(u.get("shield", 0)) <= 0.0 else "+%d" % int(u["shield"]), dps, int(w["range"]),
				"-" if ab.is_empty() else "%s (%ds)" % [ab["name"], int(ab["cooldown"])]]
		s += "\n| Poder | Tier | LP | Energia | Recarga | Efeito |\n|---|---|---|---|---|---|\n"
		for cid in f["commanders"].keys():
			var c: Dictionary = f["commanders"][cid]
			for pid in c["powers"]:
				var p: Dictionary = f["powers"][pid]
				s += "| %s (%s) | %d | %d | %d | %ds | %s |\n" % [p["name"], c["name"], int(p["tier"]), int(p["lp_cost"]), int(p["cost"]["ene"]), int(p["cooldown"]), eff_pt[p["effect"]["type"]]]
		s += "\n"
	if out != "":
		var fa := FileAccess.open(out, FileAccess.WRITE)
		fa.store_string(s)
		fa.close()
	else:
		print(s)
	get_tree().quit(0)
