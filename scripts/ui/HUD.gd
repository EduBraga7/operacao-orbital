class_name HUD
extends CanvasLayer
## Interface da partida. OWNER: agente ui-hud.
## process_mode = ALWAYS (funciona com o jogo pausado). Construída em código a partir de setup(game).
## Elementos: barra superior (HudTopBar), painel de poderes do comandante (HudPowers, esq.), minimapa (inf. esq.),
## painel de seleção/comandos (HudSelection, inf. centro), feed de alertas (HudAlerts, dir.), toasts (HudToasts),
## tutorial (HudTutorial), espectador (HudSpectator), menu radial de construção (RadialMenu + HudContext),
## WorldOverlay (barras de vida, caixa de seleção, linhas de reunião, prévia de área),
## menu de pausa (HudPause) e tela de fim (HudEndScreen).
## Textos atualizam a ~10 Hz; listas só são reconstruídas quando mudam.

const GAME_SCENE := "res://scenes/core/Game.tscn"
const MAIN_SCENE := "res://scenes/core/Main.tscn"
const RADIAL_SCENE := "res://scenes/ui/RadialMenu.tscn"
const REFRESH_INTERVAL := 0.1

var game: Game = null

var _built: bool = false
var _spectator: bool = false
var _local_id: int = -1
var _ended: bool = false
var _acc: float = 0.0
var _tick_count: int = 0

var _overlay: WorldOverlay = null
var _root: Control = null
var _modal: Control = null
var _topbar: HudTopBar = null
var _powers: HudPowers = null
var _spec_panel: HudSpectator = null
var _minimap_frame: PanelContainer = null
var _minimap: Minimap = null
var _selection: HudSelection = null
var _right_col: VBoxContainer = null
var _tutorial: HudTutorial = null
var _alerts: HudAlerts = null
var _toasts: HudToasts = null
var _hint_panel: PanelContainer = null
var _hint_label: Label = null
var _menu_layer: Control = null
var _menu: RadialMenu = null
var _pause: HudPause = null
var _end: HudEndScreen = null

var _menu_target: Object = null
var _menu_pos: Vector2 = Vector2.ZERO
var _menu_page: String = ""


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 5


## Monta toda a interface. Chamado por Game.setup_match (uma única vez).
func setup(p_game: Game) -> void:
	if _built:
		return
	_built = true
	game = p_game
	var lp := game.get_local_player()
	_spectator = lp == null or not lp.is_local
	_local_id = -1 if _spectator or lp == null else lp.id

	# 1) camada de mundo (barras de vida etc.): PRIMEIRO filho, atrás dos painéis
	_overlay = WorldOverlay.new()
	add_child(_overlay)
	_overlay.setup(game)

	# 2) painéis
	var theme := UITheme.build_theme()
	_root = Control.new()
	_root.name = "HudRoot"
	_root.theme = theme
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# degradês nas bordas: dão leitura ao texto sem caixas opacas
	_root.add_child(_edge_fade(true, 150.0, 0.86))
	_root.add_child(_edge_fade(false, 260.0, 0.78))
	_root.add_child(_side_fade())

	_topbar = HudTopBar.new()
	_root.add_child(_topbar)
	_topbar.setup(game, _spectator)
	_topbar.menu_pressed.connect(toggle_pause_menu)

	if _spectator:
		_spec_panel = HudSpectator.new()
		_root.add_child(_spec_panel)
		_spec_panel.setup(game)
	else:
		_powers = HudPowers.new()
		_root.add_child(_powers)
		_powers.setup(game)
		_powers.toast_requested.connect(show_toast)

	_build_minimap()

	_selection = HudSelection.new()
	_root.add_child(_selection)
	_selection.setup(game, _local_id)
	_selection.toast_requested.connect(show_toast)
	_selection.option_requested.connect(_on_panel_option)

	_right_col = VBoxContainer.new()
	_right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_right_col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_right_col.offset_left = -344.0
	_right_col.offset_right = -24.0
	_right_col.offset_top = 70.0
	_right_col.offset_bottom = 70.0
	_right_col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_right_col.add_theme_constant_override("separation", 8)
	_root.add_child(_right_col)
	if MatchConfig.mode_id == "tutorial":
		_tutorial = HudTutorial.new()
		_right_col.add_child(_tutorial)
		_tutorial.setup(game)
	_alerts = HudAlerts.new()
	_right_col.add_child(_alerts)
	_alerts.setup(game, _local_id, _spectator)

	_toasts = HudToasts.new()
	_toasts.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_toasts.offset_left = -320.0
	_toasts.offset_right = 320.0
	_toasts.offset_top = -318.0
	_toasts.offset_bottom = -192.0
	_toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_root.add_child(_toasts)

	_build_hint()

	# 3) menu radial
	_menu_layer = Control.new()
	_menu_layer.name = "MenuLayer"
	_menu_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_menu_layer)
	var rscene: PackedScene = load(RADIAL_SCENE)
	if rscene != null:
		_menu = rscene.instantiate() as RadialMenu
	if _menu != null:
		_menu_layer.add_child(_menu)
		_menu.option_selected.connect(_on_menu_option)
		_menu.menu_closed.connect(_on_menu_closed)

	# 4) modais (pausa e fim de partida) acima de tudo
	_modal = Control.new()
	_modal.name = "HudModal"
	_modal.theme = theme
	_modal.process_mode = Node.PROCESS_MODE_ALWAYS
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_modal)
	_pause = HudPause.new()
	_modal.add_child(_pause)
	_pause.resume_requested.connect(_resume_game)
	_pause.restart_requested.connect(_restart_match)
	_pause.quit_requested.connect(_quit_to_menu)
	_end = HudEndScreen.new()
	_modal.add_child(_end)
	_end.play_again_requested.connect(_restart_match)
	_end.main_menu_requested.connect(_quit_to_menu)

	if not EventBus.match_ended.is_connected(_on_match_ended):
		EventBus.match_ended.connect(_on_match_ended)
	refresh_now()


func _build_minimap() -> void:
	_minimap_frame = PanelContainer.new()
	_minimap_frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_minimap_frame.offset_left = 20.0
	_minimap_frame.offset_right = 262.0
	_minimap_frame.offset_top = -262.0
	_minimap_frame.offset_bottom = -20.0
	_minimap_frame.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_minimap_frame.add_theme_stylebox_override("panel", UITheme.box(Color(0.0, 0.0, 0.0, 0.35), Color(1, 1, 1, 0.16), 1, 0, 4.0, 4.0))
	_minimap_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_minimap_frame)
	_minimap = Minimap.new()
	_minimap.custom_minimum_size = Vector2(232, 232)
	_minimap.size = Vector2(232, 232)
	_minimap_frame.add_child(_minimap)
	_minimap.setup(game)


func _edge_fade(top: bool, h: float, a: float) -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.0, 0.01, 0.025, a))
	g.set_color(1, Color(0.0, 0.01, 0.025, 0.0))
	g.add_point(0.45, Color(0.0, 0.01, 0.025, a * 0.55))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 4
	tex.height = 128
	tex.fill_from = Vector2(0, 0) if top else Vector2(0, 1)
	tex.fill_to = Vector2(0, 1) if top else Vector2(0, 0)
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE if top else Control.PRESET_BOTTOM_WIDE)
	if top:
		r.offset_bottom = h
	else:
		r.offset_top = -h
	return r


## Sombra suave no canto superior esquerdo (coluna de poderes) para ler sobre terreno claro.
func _side_fade() -> TextureRect:
	var g := Gradient.new()
	g.set_color(0, Color(0.0, 0.01, 0.025, 0.72))
	g.set_color(1, Color(0.0, 0.01, 0.025, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 128
	tex.height = 128
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.0, 0.18)
	tex.fill_to = Vector2(0.74, 0.18)
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	r.offset_right = 560.0
	r.offset_bottom = 640.0
	return r


func _build_hint() -> void:
	_hint_panel = PanelContainer.new()
	_hint_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_hint_panel.offset_top = 56.0
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.add_theme_stylebox_override("panel", UITheme.notice_box(UITheme.WARN, 16.0, 7.0))
	_hint_panel.visible = false
	_root.add_child(_hint_panel)
	_hint_label = UITheme.make_label("", 16, UITheme.WARN, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_panel.add_child(_hint_label)


# ------------------------------------------------------------------ atualização

func _process(delta: float) -> void:
	if not _built or game == null:
		return
	var dt := delta / maxf(Engine.time_scale, 0.05)
	_alerts.tick(dt)
	_toasts.tick(dt)
	_acc += dt
	if _acc >= REFRESH_INTERVAL:
		_acc = 0.0
		refresh_now()


## Atualiza todos os painéis imediatamente (normalmente feito a ~10 Hz por _process).
func refresh_now() -> void:
	if not _built or game == null:
		return
	_tick_count += 1
	_topbar.refresh()
	if _powers != null:
		_powers.refresh()
	if _spec_panel != null and _tick_count % 5 == 0:
		_spec_panel.refresh()
	_selection.refresh()
	if _tutorial != null:
		_tutorial.refresh()
	var hint := ""
	if game.controller != null:
		hint = game.controller.get_mode_hint()
	if hint != "":
		if _hint_label.text != hint:
			_hint_label.text = hint
		_hint_panel.visible = true
	else:
		_hint_panel.visible = false


## Id do jogador local (-1 em modo espectador).
func get_local_id() -> int:
	return _local_id


func is_spectator() -> bool:
	return _spectator


# ------------------------------------------------------------------ avisos

func show_toast(text: String, kind: String = "info") -> void:
	if _toasts != null:
		_toasts.show_toast(text, kind)


# ------------------------------------------------------------------ menu contextual

## Abre o menu radial contextual. target: BaseHub | Building | BuildSlot | TurretSlot | Turret | ExpansionSite.
## As opções chamam Commands.* e mostram o motivo em toast quando falham.
func open_context_menu(target: Object, screen_pos: Vector2) -> void:
	if not _built or _menu == null or _spectator or _ended or _local_id < 0:
		return
	if target == null or not is_instance_valid(target):
		return
	if _pause != null and _pause.visible:
		return
	if not (target is ExpansionSite):
		if HudContext.owner_of(target) != _local_id:
			return
	_menu_target = target
	_menu_pos = screen_pos
	_menu_page = ""
	if _show_menu():
		Sfx.play_ui("ui_open")


func close_context_menu() -> void:
	if _menu != null and _menu.is_open():
		_menu.close_menu()
	_menu_target = null
	_menu_page = ""


func is_context_menu_open() -> bool:
	return _menu != null and _menu.is_open()


## (Re)abre o radial com as opções atuais do alvo. Retorna false (e fecha) se não há opções.
func _show_menu() -> bool:
	if _menu == null or _menu_target == null or not is_instance_valid(_menu_target):
		close_context_menu()
		return false
	if _menu_target is Entity and not (_menu_target as Entity).alive:
		close_context_menu()
		return false
	var opts := HudContext.build_options(game, _local_id, _menu_target, _menu_page)
	if opts.is_empty():
		close_context_menu()
		return false
	var title := HudContext.title_for(_menu_target)
	if _menu_page == "research":
		title = "Pesquisas"
	elif _menu_page == "confirm_recycle":
		title = "Reciclar?"
	_menu.open_menu(_menu_pos, title, opts)
	return true


func _on_menu_option(option_id: String, payload: Variant) -> void:
	_run_option(option_id, payload, true)


func _on_panel_option(option_id: String, payload: Variant) -> void:
	_run_option(option_id, payload, false)


func _on_menu_closed() -> void:
	_menu_target = null
	_menu_page = ""


## Executa uma opção (do radial ou dos botões do painel de seleção) com feedback padrão.
func _run_option(option_id: String, payload: Variant, from_menu: bool) -> void:
	if game == null or _ended:
		return
	var res := HudContext.execute(game, _local_id, option_id, payload)
	var action := str(res.get("action", ""))
	if action == "noop":
		return
	if action == "close":
		close_context_menu()
		return
	if action == "page":
		Sfx.play_ui("ui_click")
		_menu_page = str(res.get("page", ""))
		_show_menu()
		return
	if action == "confirm_recycle":
		Sfx.play_ui("ui_click")
		var d: Dictionary = payload if payload is Dictionary else {}
		var t: Object = d.get("target", null) if is_instance_valid(d.get("target", null)) else null
		if t == null:
			return
		_menu_target = t
		_menu_page = "confirm_recycle"
		if not from_menu or _menu_pos == Vector2.ZERO:
			_menu_pos = get_viewport().get_mouse_position()
		_show_menu()
		return
	if bool(res.get("ok", false)):
		Sfx.play_ui("ui_click")
		if from_menu:
			if bool(res.get("keep_open", false)):
				_menu_page = _menu_page if _menu_page != "confirm_recycle" else ""
				_show_menu()
			else:
				close_context_menu()
		_selection.refresh()
	else:
		Sfx.play_ui("ui_error")
		show_toast(str(res.get("reason", "Ação indisponível")), "warn")


## true se o mouse está sobre algum elemento interativo do HUD (o PlayerController ignora cliques no mundo).
func is_mouse_over_ui() -> bool:
	if not _built:
		return false
	var vp := get_viewport()
	if vp == null:
		return false
	var c: Control = vp.gui_get_hovered_control()
	if c == null or not is_instance_valid(c):
		return false
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return false
	if _overlay != null and (c == _overlay or _overlay.is_ancestor_of(c)):
		return false
	return true


# ------------------------------------------------------------------ entrada

func _unhandled_input(event: InputEvent) -> void:
	if _pause != null and _pause.visible and event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
			_pause.handle_escape()
			get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ pausa

func toggle_pause_menu() -> void:
	if not _built or _ended or game == null:
		return
	if _pause.visible:
		_resume_game()
		return
	close_context_menu()
	if game.controller != null:
		game.controller.cancel_targeting()
	get_tree().paused = true
	_pause.open()


func _resume_game() -> void:
	_pause.close()
	get_tree().paused = false


func _leave_match() -> void:
	_pause.close()
	get_tree().paused = false
	Engine.time_scale = 1.0


func _restart_match() -> void:
	_leave_match()
	get_tree().change_scene_to_file(GAME_SCENE)


func _quit_to_menu() -> void:
	_leave_match()
	get_tree().change_scene_to_file(MAIN_SCENE)


# ------------------------------------------------------------------ fim de partida

func _on_match_ended(winning_team: int, stats: Dictionary) -> void:
	var lp := game.get_local_player() if game != null else null
	var won := lp != null and not _spectator and winning_team >= 0 and lp.team == winning_team
	# o som de vitória/derrota já é tocado pelo Game.end_match
	_present_end(won, winning_team, stats, false)


## Mostra a tela de fim (também chamada pelo Game quando o HUD não escuta match_ended).
func show_end_screen(won: bool, winning_team: int, stats: Dictionary) -> void:
	_present_end(won, winning_team, stats, true)


func _present_end(won: bool, winning_team: int, stats: Dictionary, play_sound: bool) -> void:
	if not _built or _end == null:
		return
	_ended = true
	close_context_menu()
	if game != null and game.controller != null:
		game.controller.cancel_targeting()
	_pause.close()
	get_tree().paused = false
	if play_sound and not MatchConfig.is_test and not _spectator:
		Sfx.play_ui("victory" if won else "defeat")
	var lp := game.get_local_player() if game != null else null
	var local_team := lp.team if lp != null else -1
	_end.present(won, winning_team, stats, _spectator, local_team)
