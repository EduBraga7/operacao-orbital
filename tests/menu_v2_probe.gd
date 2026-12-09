extends Node
func _ready() -> void:
	var main: Control = (load("res://scenes/core/Main.tscn") as PackedScene).instantiate()
	main.set("change_scene_enabled", false)
	add_child(main)
	var t0 := Time.get_ticks_msec()
	for k in 8:
		await get_tree().create_timer(1.0).timeout
		var items: Array = main.get("_items")
		var it: Control = items[1]
		print("t=%.1f fps=%d item_a=%.2f label_x=%.1f vis=%s pos=%s" % [(Time.get_ticks_msec()-t0)/1000.0, Engine.get_frames_per_second(), it.modulate.a, (it.get_child(1) as Control).position.x, it.is_visible_in_tree(), it.global_position])
	get_tree().quit()
