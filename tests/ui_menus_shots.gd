extends Node
## Capturas de tela dos menus (precisa de janela, NÃO headless). Args: --out=<pasta>
## godot --path . res://tests/ui_menus_shots.tscn -- --out=C:/pasta

func _ready() -> void:
	var out := "user://shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var main: Control = (load("res://scenes/core/Main.tscn") as PackedScene).instantiate()
	main.set("change_scene_enabled", false)
	add_child(main)
	for i in 90:
		await get_tree().process_frame
	await _shot(out, "main")
	for scr in ["skirmish", "survival", "codex", "settings", "credits"]:
		main.call("show_screen", scr, true)
		for i in 20:
			await get_tree().process_frame
		await _shot(out, scr)
	var cx: MenuCodex = null
	main.call("show_screen", "codex", true)
	for i in 5:
		await get_tree().process_frame
	cx = main.get("screen_node")
	for tab in ["units", "buildings", "commanders", "howto"]:
		cx.show_tab(tab)
		for i in 40:
			await get_tree().process_frame
		await _shot(out, "codex_" + tab)
	get_tree().quit()


func _shot(out: String, nm: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "/" + nm + ".png")
