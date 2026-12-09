extends Node
## Capturas do menu principal v2 em vários instantes (janela real, NÃO headless). Args: --out=<pasta>

func _ready() -> void:
	var out := "user://shots_v2"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var main: Control = (load("res://scenes/core/Main.tscn") as PackedScene).instantiate()
	main.set("change_scene_enabled", false)
	add_child(main)
	if "--bg" in OS.get_cmdline_user_args():
		for ch in main.get_children():
			if not (ch is MenuBackground):
				(ch as CanvasItem).visible = false
		await _wait_until(7.0)
		await _shot(out, "bg")
		get_tree().quit()
		return
	for t in [0.8, 1.6, 3.0, 6.5]:
		await _wait_until(t)
		await _shot(out, "t%.1f" % t)
	var items: Array = main.get("_items")
	(items[3] as Control).grab_focus()
	await get_tree().create_timer(0.8).timeout
	await _shot(out, "hover_codex")
	get_tree().quit()


var _start := Time.get_ticks_msec()

func _wait_until(t: float) -> void:
	while (Time.get_ticks_msec() - _start) / 1000.0 < t:
		await get_tree().process_frame


func _shot(out: String, nm: String) -> void:
	await RenderingServer.frame_post_draw
	var m: Node = get_child(0)
	print(nm, " fps=", Engine.get_frames_per_second(), " fade=", (m.get("_fade") as ColorRect).color.a, " dim=", (m.get("_dim") as ColorRect).color.a, " item_a=", (m.get("_items")[0] as Control).modulate.a)
	var img := get_viewport().get_texture().get_image()
	img.save_png(out + "/" + nm + ".png")
