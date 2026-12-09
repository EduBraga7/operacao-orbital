extends Node
## Testes de áudio: arquivos existem/carregam, todos os nomes tocam sem erro, música em loop,
## limitador de vozes e Settings (ida e volta no arquivo).
## Rodar: godot --headless --path . --quit-after 600 res://tests/audio_basic.tscn

const SFX_NAMES: Array[String] = [
	"shot_rifle", "shot_laser", "shot_plasma", "shot_rocket", "shot_cannon", "shot_artillery", "shot_flame", "hit_melee",
	"explosion_small", "explosion_big", "hit_shield", "hit_metal", "death_infantry", "death_vehicle", "death_building",
	"build_start", "build_complete", "unit_ready", "upgrade_complete", "research_complete",
	"select", "move_ack", "attack_ack", "ability",
	"power_ready", "power_strike", "power_beam", "power_heal", "power_emp", "power_spawn", "teleport", "reveal",
	"capture", "crate", "ui_click", "ui_hover", "ui_error", "ui_open",
	"alert_attack", "alert_info", "victory", "defeat", "wave_incoming",
]

var _fails: int = 0
var _checks: int = 0


func _ok(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		printerr("FALHOU: ", what)


func _ready() -> void:
	_test_files()
	await _test_play_all()
	await _test_limiter()
	await _test_music()
	_test_settings()
	Sfx.stop_all()
	print("audio_basic: %d verificações, %d falhas" % [_checks, _fails])
	get_tree().quit(1 if _fails > 0 else 0)


func _test_files() -> void:
	for n in SFX_NAMES:
		var path: String = "res://assets/audio/sfx/%s.wav" % n
		_ok(ResourceLoader.exists(path), "arquivo existe: " + path)
		var st: AudioStream = load(path) as AudioStream
		_ok(st != null and st.get_length() > 0.03, "carrega e tem duração: " + n)
		_ok(st == null or st.get_length() < 5.0, "SFX curto: " + n)
		_ok(Sfx.CFG.has(n), "Sfx.CFG conhece " + n)
	for m in Sfx.MUSIC_TRACKS:
		var mp: String = "res://assets/audio/music/%s.wav" % m
		_ok(ResourceLoader.exists(mp), "música existe: " + mp)
		var ms: AudioStream = load(mp) as AudioStream
		_ok(ms != null and ms.get_length() >= 59.0 and ms.get_length() <= 101.0, "música 60-100 s: " + m)
	for b in ["Master", "Music", "SFX"]:
		_ok(AudioServer.get_bus_index(b) != -1, "barramento " + b)


func _test_play_all() -> void:
	for n in SFX_NAMES:
		Sfx.play(n)
		Sfx.play(n, Vector3(3, 0, 3))
		Sfx.play_ui(n)
	_ok(Sfx.play("nome_inexistente") == null, "nome inexistente é silêncio")
	_ok(Sfx.play("explosion_big", Vector3(5000, 0, 5000)) == null, "som distante é descartado")
	await get_tree().process_frame
	_ok(Sfx.get_active_voices() <= Sfx.MAX_VOICES, "vozes <= teto")


func _test_limiter() -> void:
	await get_tree().create_timer(0.3).timeout
	# rajada no mesmo quadro: intervalo mínimo + limite por nome
	var played: int = 0
	for i in 300:
		if Sfx.play("shot_rifle", Vector3(i % 7, 0, i % 5), 0.0, 0.0) != null:
			played += 1
	_ok(played <= int(Sfx.CFG["shot_rifle"][1]), "limite por nome (%d)" % played)
	_ok(Sfx.get_active_count("shot_rifle") <= int(Sfx.CFG["shot_rifle"][1]), "contagem ativa por nome")
	# muitos nomes diferentes, vários rounds: nunca passa do teto global
	var worst: int = 0
	for round_i in 12:
		for n in SFX_NAMES:
			Sfx.play(n, Vector3(randf() * 40.0, 0, randf() * 40.0))
			Sfx.play(n)
		worst = maxi(worst, Sfx.get_active_voices())
		await get_tree().create_timer(0.06).timeout
	_ok(worst <= Sfx.MAX_VOICES, "teto global de vozes (pior=%d)" % worst)
	_ok(worst > 0, "algum som tocou")


func _test_music() -> void:
	for m in Sfx.MUSIC_TRACKS:
		var st: AudioStream = Sfx._load_music(m)
		_ok(st is AudioStreamWAV and (st as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "loop ativo: " + m)
		Sfx.play_music(m, 0.2)
		await get_tree().create_timer(0.1).timeout
		_ok(Sfx.current_music() == m, "música atual: " + m)
	Sfx.play_music("faixa_inexistente", 0.1)
	Sfx.stop_music(0.1)
	await get_tree().create_timer(0.3).timeout
	_ok(Sfx.current_music() == "", "música parada")
	Sfx.play_music("battle", 0.0)
	Sfx.stop_music(0.0)


func _test_settings() -> void:
	var path: String = "user://settings_test.cfg"
	var old_path: String = Settings.config_path
	var old_vals: Array = [Settings.master_volume, Settings.music_volume, Settings.sfx_volume, Settings.edge_scroll, Settings.camera_speed, Settings.screen_shake]
	Settings.config_path = path
	Settings.master_volume = 0.35
	Settings.music_volume = 0.0
	Settings.sfx_volume = 0.55
	Settings.edge_scroll = false
	Settings.camera_speed = 1.5
	Settings.screen_shake = false
	Settings.save_settings()
	Settings.master_volume = 1.0
	Settings.edge_scroll = true
	Settings.load_settings()
	_ok(is_equal_approx(Settings.master_volume, 0.35), "settings: master")
	_ok(is_equal_approx(Settings.sfx_volume, 0.55), "settings: sfx")
	_ok(not Settings.edge_scroll and not Settings.screen_shake, "settings: bools")
	_ok(is_equal_approx(Settings.camera_speed, 1.5), "settings: camera")
	Settings.apply()
	var mi: int = AudioServer.get_bus_index("Music")
	_ok(AudioServer.is_bus_mute(mi), "volume 0 muta o barramento Music")
	_ok(not AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "SFX não mutado")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	Settings.config_path = old_path
	Settings.master_volume = old_vals[0]
	Settings.music_volume = old_vals[1]
	Settings.sfx_volume = old_vals[2]
	Settings.edge_scroll = old_vals[3]
	Settings.camera_speed = old_vals[4]
	Settings.screen_shake = old_vals[5]
	Settings.apply()
