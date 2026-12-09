extends Control
## Ponto de entrada do jogo (cena principal): exibe o menu principal.
## OWNER: agente ui-menus (MainMenu, Escaramuça, Codex de facções, Configurações, Créditos).
## Para iniciar uma partida: preencher MatchConfig e get_tree().change_scene_to_file("res://scenes/core/Game.tscn").
##
## API para testes: show_screen(nome, instantaneo), build_match_config(tipo, cfg) (não troca de cena),
## `change_scene_enabled` (false = start_match só preenche MatchConfig).

const GAME_SCENE := "res://scenes/core/Game.tscn"
const GAME_TITLE := "OPERAÇÃO ORBITAL"
const TAGLINE := "Três facções. Uma órbita. Nenhuma trégua."
const FADE_TIME := 0.22

## Se false, start_match() apenas preenche o MatchConfig (usado nos testes).
var change_scene_enabled: bool = true
var current_screen: String = "main"
var screen_node: Control = null

var _background: MenuBackground
var _dim: ColorRect
var _holder: Control
var _main_panel: Control
var _fade: ColorRect
var _tween: Tween = null
var _busy: bool = false
var _first_button: Button = null


func _ready() -> void:
	theme = MenuStyle.build_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	Engine.time_scale = 1.0
	_background = MenuBackground.new()
	add_child(_background)
	# sombras de leitura: lateral esquerda (coluna do menu) e base da tela
	_shade = _gradient_rect(Vector2(0, 0.5), Vector2(0.62, 0.5), 0.78)
	add_child(_shade)
	add_child(_gradient_rect(Vector2(0.5, 1.0), Vector2(0.5, 0.72), 0.55))
	_dim = ColorRect.new()
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.color = Color(MenuStyle.SHADE, 0.0)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_main_panel = _build_main_panel()
	add_child(_main_panel)
	_holder = Control.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	_fade = ColorRect.new()
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 1)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)
	Sfx.play_music("menu")
	_fade_to(0.0, 1.6)
	_intro_main()
	if _first_button != null:
		_first_button.call_deferred("grab_focus")


func _gradient_rect(from: Vector2, to: Vector2, alpha: float) -> TextureRect:
	var grad := Gradient.new()
	grad.set_color(0, Color(MenuStyle.SHADE, alpha))
	grad.set_color(1, Color(MenuStyle.SHADE, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = from
	gt.fill_to = to
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


# ------------------------------------------------------------------ menu principal

const MAIN_ITEMS := [
	["Escaramuça", "skirmish", "Partida livre contra a IA, em qualquer mapa e com qualquer facção."],
	["Resistência", "survival", "Segure a linha contra ondas cada vez maiores, sozinho ou com aliados."],
	["Tutorial", "tutorial", "Aprenda a comandar no Campo de Treinamento."],
	["Codex", "codex", "Facções, unidades, prédios e comandantes em detalhe."],
	["Configurações", "settings", "Áudio, vídeo e controles."],
	["Créditos", "credits", "Quem fez Operação Orbital."],
	["Sair", "quit", "Voltar para a área de trabalho."],
]

var _shade: TextureRect
var _title_block: Control
var _items: Array[MenuItem] = []
var _desc: Label


func _build_main_panel() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var col := VBoxContainer.new()
	col.position = Vector2(MenuStyle.MARGIN_X, MenuStyle.MARGIN_TOP)
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)

	_title_block = VBoxContainer.new()
	_title_block.add_theme_constant_override("separation", 0)
	_title_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_title_block)
	_title_block.add_child(MenuStyle.caps("Operação", 20, MenuStyle.ACCENT, 500, 8))
	var title := MenuStyle.caps("Orbital", 104, MenuStyle.INK, 200, 10)
	title.add_theme_constant_override("line_spacing", -12)
	_title_block.add_child(title)
	_title_block.add_child(MenuKit.spacer(16))
	_title_block.add_child(MenuStyle.rule(56, MenuStyle.ACCENT, 2))
	_title_block.add_child(MenuKit.spacer(20))
	_title_block.add_child(MenuStyle.text(TAGLINE, 16, MenuStyle.INK_DIM))

	col.add_child(MenuKit.spacer(64))
	for it in MAIN_ITEMS:
		var b := MenuItem.new(str(it[0]), str(it[2]))
		b.pressed.connect(_on_main_pressed.bind(str(it[1])))
		b.highlighted.connect(_show_desc)
		col.add_child(b)
		_items.append(b)
		if _first_button == null:
			_first_button = b

	col.add_child(MenuKit.spacer(28))
	col.add_child(MenuStyle.rule(380))
	col.add_child(MenuKit.spacer(16))
	_desc = MenuStyle.text("", 15, MenuStyle.INK_DIM)
	_desc.custom_minimum_size = Vector2(380, 44)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_desc)

	var version := MenuStyle.text(MenuKit.VERSION, 12, MenuStyle.INK_FAINT)
	version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	version.position = Vector2(MenuStyle.MARGIN_X, -MenuStyle.MARGIN_BOTTOM + 8)
	version.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(version)

	var hints := MenuStyle.caps("Enter  selecionar      Esc  voltar", 12, MenuStyle.INK_FAINT, 500, 3)
	hints.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hints.offset_right = -MenuStyle.MARGIN_X
	hints.offset_bottom = -MenuStyle.MARGIN_BOTTOM + 8
	root.add_child(hints)
	return root


func _show_desc(text: String) -> void:
	if _desc == null or _desc.text == text:
		return
	var tw := MenuStyle.smooth(create_tween())
	tw.tween_property(_desc, "modulate:a", 0.0, 0.08)
	tw.tween_callback(func() -> void: _desc.text = text)
	tw.tween_property(_desc, "modulate:a", 1.0, 0.3)


## Entrada: título surge e sobe, itens entram em cascata.
func _intro_main() -> void:
	if MenuKit.is_headless() or _title_block == null:
		return
	_title_block.modulate.a = 0.0
	var tw := MenuStyle.smooth(create_tween().set_parallel(true))
	tw.tween_property(_title_block, "modulate:a", 1.0, 1.4).set_delay(0.5)
	for i in _items.size():
		_items[i].reveal(1.0 + i * 0.07)
	_desc.modulate.a = 0.0


func _on_main_pressed(action: String) -> void:
	if _busy:
		return
	match action:
		"skirmish", "survival", "codex", "settings", "credits":
			show_screen(action)
		"tutorial":
			start_tutorial()
		"quit":
			get_tree().quit()


# --------------------------------------------------------------------------- telas

## Troca de tela com fade. nome: main | skirmish | survival | codex | settings | credits.
func show_screen(screen: String, instant: bool = false) -> void:
	if instant or MenuKit.is_headless():
		_swap_screen(screen)
		return
	if _busy:
		return
	_busy = true
	_fade_to(1.0, FADE_TIME)
	_tween.finished.connect(func() -> void:
		_swap_screen(screen)
		_fade_to(0.0, FADE_TIME)
		_tween.finished.connect(func() -> void: _busy = false, CONNECT_ONE_SHOT), CONNECT_ONE_SHOT)


func _swap_screen(screen: String) -> void:
	if screen_node != null and is_instance_valid(screen_node):
		_holder.remove_child(screen_node)
		screen_node.queue_free()
	screen_node = null
	current_screen = screen
	var main_visible: bool = screen == "main"
	_main_panel.visible = main_visible
	_dim.color.a = 0.0 if main_visible else 0.55
	_shade.visible = main_visible
	match screen:
		"skirmish", "survival":
			var s := MenuSkirmish.new(screen == "survival")
			s.back_requested.connect(func() -> void: show_screen("main"))
			s.start_requested.connect(start_match)
			screen_node = s
		"codex":
			var c := MenuCodex.new()
			c.back_requested.connect(func() -> void: show_screen("main"))
			screen_node = c
		"credits":
			var cr := MenuCredits.new()
			cr.back_requested.connect(func() -> void: show_screen("main"))
			screen_node = cr
		"settings":
			var wrap := _SettingsScreen.new()
			wrap.back_requested.connect(func() -> void: show_screen("main"))
			screen_node = wrap
	if screen_node != null:
		_holder.add_child(screen_node)
		if screen_node.has_method("focus_first"):
			screen_node.call_deferred("focus_first")
	elif _first_button != null:
		_first_button.call_deferred("grab_focus")


func _fade_to(alpha: float, time: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_fade, "color:a", alpha, time)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and current_screen != "main" and not _busy:
		get_viewport().set_input_as_handled()
		Sfx.play_ui("ui_click")
		if screen_node != null and screen_node.has_method("request_back"):
			screen_node.call("request_back")
		else:
			show_screen("main")


# ---------------------------------------------------------------- iniciar partidas

## Preenche o MatchConfig sem trocar de cena. kind: "skirmish" | "survival" | "tutorial".
## `cfg` vazio: tutorial usa a configuração fixa; os outros usam a tela aberta (se for a correspondente) ou um padrão.
## Retorna a lista de erros (vazia = MatchConfig preenchido e válido).
func build_match_config(kind: String, cfg: Dictionary = {}) -> Array[String]:
	var c := cfg
	if c.is_empty():
		match kind:
			"tutorial":
				c = MenuMatch.tutorial_cfg()
			"skirmish", "survival":
				if screen_node is MenuSkirmish and (screen_node as MenuSkirmish).survival == (kind == "survival"):
					c = (screen_node as MenuSkirmish).build_cfg()
				else:
					var tmp := MenuSkirmish.new(kind == "survival")
					add_child(tmp)
					c = tmp.build_cfg()
					remove_child(tmp)
					tmp.queue_free()
	return MenuMatch.apply(c)


func start_tutorial() -> void:
	start_match(MenuMatch.tutorial_cfg())


## Valida, preenche o MatchConfig e (com fade) carrega a cena da partida.
func start_match(cfg: Dictionary) -> void:
	var errs := MenuMatch.apply(cfg)
	if not errs.is_empty():
		Sfx.play_ui("ui_error")
		return
	if not change_scene_enabled:
		return
	if _busy:
		return
	_busy = true
	Sfx.play_ui("ui_open")
	Sfx.stop_music(0.6)
	if MenuKit.is_headless():
		get_tree().change_scene_to_file(GAME_SCENE)
		return
	_fade_to(1.0, 0.4)
	_tween.finished.connect(func() -> void: get_tree().change_scene_to_file(GAME_SCENE), CONNECT_ONE_SHOT)


## Tela de configurações: painel centralizado sobre o fundo.
class _SettingsScreen extends Control:
	signal back_requested
	var _panel: SettingsPanel

	func _init() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _ready() -> void:
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(center)
		_panel = SettingsPanel.new()
		_panel.closed.connect(func() -> void: back_requested.emit())
		center.add_child(_panel)

	func request_back() -> void:
		_panel.request_back()

	func focus_first() -> void:
		_panel.focus_first()
