class_name MenuCredits
extends Control
## Tela de créditos. OWNER: agente ui-menus.

signal back_requested

const CREDITS := [
	["Design e programação", "Equipe Operação Orbital", "Regras, IA, interface e balanceamento"],
	["Arte 3D", "Blender + geração por IA", "Modelos, cenários e direção de arte"],
	["Áudio", "Síntese procedural", "Efeitos e trilhas geradas em código"],
	["Motor", "Godot Engine 4", "Licença MIT"],
	["Tipografia", "Saira · Inter", "SIL Open Font License"],
	["Ícones", "Tabler Icons", "Licença MIT"],
]

var _back_btn: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", MenuStyle.MARGIN_X)
	margin.add_theme_constant_override("margin_right", 96)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 36)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)
	root.add_child(MenuKit.header("Operação Orbital", "Créditos"))
	root.add_child(MenuStyle.text("Um RTS tático em português do Brasil.", 16, MenuStyle.INK_DIM))
	root.add_child(MenuKit.spacer(36))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 96)
	grid.add_theme_constant_override("v_separation", 34)
	root.add_child(grid)
	for e in CREDITS:
		var c := VBoxContainer.new()
		c.add_theme_constant_override("separation", 6)
		c.add_child(MenuKit.section(str(e[0])))
		c.add_child(MenuStyle.caps(str(e[1]), 22, MenuStyle.INK, 300, 3))
		c.add_child(MenuStyle.text(str(e[2]), 14, MenuStyle.INK_FAINT))
		grid.add_child(c)
	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(fill)
	root.add_child(MenuStyle.text("Todo o conteúdo — facções, personagens, mapas, nomes e textos — é original. Feito com carinho para quem ama estratégia em tempo real.", 13, MenuStyle.INK_FAINT))
	root.add_child(MenuKit.spacer(18))
	_back_btn = MenuKit.back_button(request_back)
	root.add_child(_back_btn)


func request_back() -> void:
	back_requested.emit()


func focus_first() -> void:
	if _back_btn != null:
		_back_btn.grab_focus()
