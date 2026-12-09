extends Node
## Compila todos os scripts .gd do projeto e reporta os que falham.
## Uso: godot --headless --path . --quit-after 600 res://tests/CompileAll.tscn  (cena: autoloads ativos)
## Erros de parse aparecem acima ("SCRIPT ERROR"/"Parse Error") com arquivo e linha.


func _ready() -> void:
	var files := PackedStringArray()
	_collect("res://scripts", files)
	_collect("res://tests", files)
	var failed := PackedStringArray()
	for f in files:
		if f == "res://tests/CompileAll.gd":
			continue
		var s: Variant = ResourceLoader.load(f, "", ResourceLoader.CACHE_MODE_REUSE)
		if s == null or not (s is Script) or not (s as Script).can_instantiate():
			failed.append(f)
	for f in failed:
		printerr("FALHA AO COMPILAR: ", f)
	print("CompileAll: %d scripts verificados, %d falhas" % [files.size(), failed.size()])
	get_tree().quit(1 if failed.size() > 0 else 0)


func _collect(dir_path: String, out: PackedStringArray) -> void:
	var d := DirAccess.open(dir_path)
	if d == null:
		return
	d.list_dir_begin()
	var fname := d.get_next()
	while fname != "":
		if fname.begins_with("."):
			fname = d.get_next()
			continue
		var full := dir_path.path_join(fname)
		if d.current_is_dir():
			_collect(full, out)
		elif fname.ends_with(".gd"):
			out.append(full)
		fname = d.get_next()
	d.list_dir_end()
