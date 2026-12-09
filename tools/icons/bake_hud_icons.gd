extends SceneTree
## Converte os SVG do Tabler Icons (MIT) em PNG brancos 96 px para o HUD.
## godot --headless --path . -s res://tools/icons/bake_hud_icons.gd -- --src=<pasta com o_*.svg / f_*.svg>

const MAP := {
	"supply": "o_box", "energy": "f_bolt", "pop": "o_users", "infantry": "o_user-shield",
	"vehicle": "o_tank", "aircraft": "o_plane", "building": "o_building-factory-2", "turret": "o_crosshair",
	"hub": "o_building-fortress", "upgrade": "o_arrow-big-up-lines", "power": "o_sparkles",
	"recycle": "o_recycle", "lock": "o_lock", "research": "o_flask", "rally": "o_flag-3",
	"ability": "o_flame", "stop": "o_player-stop", "hold": "o_shield", "attackmove": "o_swords",
	"clock": "o_clock", "lp": "f_star", "vet": "o_chevrons-up", "info": "o_info-circle",
	"armory": "o_shield-half",
}


func _init() -> void:
	var src := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--src="):
			src = a.substr(6)
	DirAccess.make_dir_recursive_absolute("res://assets/icons/hud")
	for k in MAP:
		var txt := FileAccess.get_file_as_string(src.path_join(str(MAP[k]) + ".svg"))
		txt = txt.replace("currentColor", "#ffffff").replace("stroke-width=\"2\"", "stroke-width=\"1.7\"")
		var img := Image.new()
		var err := img.load_svg_from_string(txt, 4.0)
		if err != OK:
			push_error("falhou " + k)
			continue
		img.save_png("res://assets/icons/hud/%s.png" % k)
	print("icones: ", MAP.size())
	quit()
