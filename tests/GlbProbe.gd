extends Node
## Inspeciona um GLB importado: árvore de nós, materiais e AABB. Uso:
## godot --headless --path . --quit-after 300 res://tests/GlbProbe.tscn -- --glb=res://assets/models/props/selftest_tank.glb


func _ready() -> void:
	var path := "res://assets/models/props/selftest_tank.glb"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--glb="):
			path = a.substr(6)
	var ps: PackedScene = load(path)
	if ps == null:
		printerr("GlbProbe: falha ao carregar ", path)
		get_tree().quit(1)
		return
	var root := ps.instantiate() as Node3D
	add_child(root)
	_dump(root, 0)
	get_tree().quit(0)


func _dump(n: Node, depth: int) -> void:
	var line := "  ".repeat(depth) + n.name + " (" + n.get_class() + ")"
	if n is Node3D:
		line += " pos=" + str((n as Node3D).position)
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		var mats := PackedStringArray()
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i)
			mats.append(m.resource_name if m else "<null>")
		line += " aabb=" + str(mi.get_aabb()) + " mats=" + ",".join(mats)
	print(line)
	for c in n.get_children():
		_dump(c, depth + 1)
