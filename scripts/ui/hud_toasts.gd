class_name HudToasts
extends VBoxContainer
## Avisos rápidos (toasts) centralizados acima do painel de seleção. OWNER: agente ui-hud.

const MAX_TOASTS := 3
const LIFE := 3.2
const FADE := 0.6

var _items: Array[Dictionary] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	add_theme_constant_override("separation", 4)


func show_toast(text: String, kind: String = "info") -> void:
	if text == "":
		return
	# mesmo texto: renova em vez de empilhar
	for it in _items:
		if it["text"] == text and is_instance_valid(it["node"]):
			it["age"] = 0.0
			return
	var col := HudAlerts.kind_color(kind)
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pc.add_theme_stylebox_override("panel", UITheme.notice_box(col, 16.0, 8.0))
	var l := UITheme.make_label(text, 16, UITheme.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_color", UITheme.TEXT if kind == "info" else col.lerp(Color.WHITE, 0.55))
	pc.add_child(l)
	add_child(pc)
	_items.append({"node": pc, "text": text, "age": 0.0})
	while _items.size() > MAX_TOASTS:
		var old: Dictionary = _items.pop_front()
		var n: Node = old["node"]
		if is_instance_valid(n):
			n.queue_free()


## dt em segundos reais.
func tick(dt: float) -> void:
	var i := 0
	while i < _items.size():
		var it := _items[i]
		var n: Control = it["node"]
		if not is_instance_valid(n):
			_items.remove_at(i)
			continue
		it["age"] = float(it["age"]) + dt
		var left := LIFE - float(it["age"])
		if left <= 0.0:
			n.queue_free()
			_items.remove_at(i)
			continue
		n.modulate.a = clampf(left / FADE, 0.0, 1.0)
		i += 1
