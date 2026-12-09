extends Node
## Autoload "Settings": preferências do usuário (user://settings.cfg). OWNER: agente audio.

const DEFAULT_PATH: String = "user://settings.cfg"

var master_volume: float = 0.8
var music_volume: float = 0.6
var sfx_volume: float = 0.8
var edge_scroll: bool = true
var camera_speed: float = 1.0
var fullscreen: bool = false
var always_show_healthbars: bool = false
var screen_shake: bool = true
## Caminho do arquivo (os testes trocam para não sobrescrever o do usuário).
var config_path: String = DEFAULT_PATH


func _ready() -> void:
	load_settings()
	apply()


func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(config_path) != OK:
		return
	master_volume = clampf(float(cf.get_value("audio", "master", master_volume)), 0.0, 1.0)
	music_volume = clampf(float(cf.get_value("audio", "music", music_volume)), 0.0, 1.0)
	sfx_volume = clampf(float(cf.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	edge_scroll = bool(cf.get_value("game", "edge_scroll", edge_scroll))
	camera_speed = clampf(float(cf.get_value("game", "camera_speed", camera_speed)), 0.25, 3.0)
	always_show_healthbars = bool(cf.get_value("game", "always_show_healthbars", always_show_healthbars))
	screen_shake = bool(cf.get_value("game", "screen_shake", screen_shake))
	fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))


func save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("audio", "master", master_volume)
	cf.set_value("audio", "music", music_volume)
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("game", "edge_scroll", edge_scroll)
	cf.set_value("game", "camera_speed", camera_speed)
	cf.set_value("game", "always_show_healthbars", always_show_healthbars)
	cf.set_value("game", "screen_shake", screen_shake)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.save(config_path)


## Aplica janela (tela cheia) e volumes (Sfx.apply_volumes()).
func apply() -> void:
	if DisplayServer.get_name() != "headless":
		var mode: int = DisplayServer.window_get_mode()
		var is_full: bool = mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if fullscreen and not is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not fullscreen and is_full:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var sfx: Node = get_node_or_null("/root/Sfx")
	if sfx != null and sfx.has_method("apply_volumes"):
		sfx.call("apply_volumes")
