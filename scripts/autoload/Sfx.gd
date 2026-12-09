extends Node
## Autoload "Sfx": efeitos sonoros e música. OWNER: agente audio.
## Arquivos: res://assets/audio/sfx/<nome>.wav e res://assets/audio/music/<nome>.ogg|.wav (gerados por
## tools/audio/generate_audio.py). Arquivo ausente = silêncio (sem erro).
## Pool de AudioStreamPlayer (2D) e AudioStreamPlayer3D; limite de instâncias simultâneas por nome
## (evita cacofonia em batalhas grandes); variação leve de pitch. Barramentos: Master, Music, SFX
## (criados em código se não existirem). Volumes de Settings.
##
## Sons 3D: a câmera RTS fica alta, então um AudioListener3D próprio acompanha o FOCO da câmera no chão
## (Game.current.camera_rig.get_focus(), com a rotação da câmera); sons longe da área vista são descartados.
##
## Nomes de sons (contrato — use só estes):
##  armas: shot_rifle, shot_laser, shot_plasma, shot_rocket, shot_cannon, shot_artillery, shot_flame, hit_melee
##  impacto: explosion_small, explosion_big, hit_shield, hit_metal
##  morte: death_infantry, death_vehicle, death_building
##  base: build_start, build_complete, unit_ready, upgrade_complete, research_complete
##  ordens: select, move_ack, attack_ack, ability
##  poderes: power_ready, power_strike, power_beam, power_heal, power_emp, power_spawn, teleport, reveal
##  mapa: capture, crate
##  ui: ui_click, ui_hover, ui_error, ui_open
##  alertas/fim: alert_attack, alert_info, victory, defeat, wave_incoming
##  música: menu, battle, tension

const SFX_DIR: String = "res://assets/audio/sfx/"
const VOICE_DIR: String = "res://assets/audio/voices/"
const MUSIC_DIR: String = "res://assets/audio/music/"
const MUSIC_TRACKS: Array[String] = ["menu", "battle", "tension"]

const POOL_3D: int = 28
const POOL_2D: int = 12
## Teto global de vozes simultâneas (3D + 2D).
const MAX_VOICES: int = POOL_3D + POOL_2D
## Distância (no plano XZ, a partir do foco da câmera) acima da qual sons do mundo são descartados.
const MAX_HEAR_DISTANCE: float = 120.0
const UNIT_SIZE_3D: float = 24.0
const MUSIC_BASE_DB: float = -3.0

## nome -> [volume_db, máx. simultâneos, intervalo mínimo (ms), prioridade (0/1), escala do pitch_var]
const CFG: Dictionary = {
	"shot_rifle": [-9.0, 6, 35, 0, 1.0], "shot_laser": [-10.0, 6, 35, 0, 1.0],
	"shot_plasma": [-9.0, 4, 50, 0, 1.0], "shot_rocket": [-6.0, 3, 90, 0, 1.0],
	"shot_cannon": [-4.0, 3, 100, 0, 1.0], "shot_artillery": [-3.0, 2, 200, 0, 1.0],
	"shot_flame": [-10.0, 3, 120, 0, 1.0], "hit_melee": [-8.0, 4, 60, 0, 1.0],
	"explosion_small": [-5.0, 5, 70, 0, 1.0], "explosion_big": [-1.0, 3, 150, 1, 1.0],
	"hit_shield": [-12.0, 4, 60, 0, 1.0], "hit_metal": [-12.0, 4, 60, 0, 1.0],
	"death_infantry": [-8.0, 4, 80, 0, 1.0], "death_vehicle": [-4.0, 3, 120, 0, 1.0],
	"death_building": [-1.0, 2, 300, 1, 1.0],
	"build_start": [-6.0, 2, 150, 0, 0.5], "build_complete": [-4.0, 2, 200, 0, 0.0],
	"unit_ready": [-4.0, 2, 200, 0, 0.0], "upgrade_complete": [-4.0, 1, 300, 0, 0.0],
	"research_complete": [-4.0, 1, 300, 0, 0.0],
	"select": [-9.0, 2, 40, 0, 0.6], "move_ack": [-9.0, 2, 60, 0, 0.6],
	"attack_ack": [-8.0, 2, 60, 0, 0.6], "ability": [-6.0, 3, 80, 0, 1.0],
	"power_ready": [-3.0, 1, 300, 1, 0.0], "power_strike": [-1.0, 2, 200, 1, 0.3],
	"power_beam": [-3.0, 1, 500, 1, 0.0], "power_heal": [-4.0, 2, 300, 0, 0.0],
	"power_emp": [-2.0, 2, 300, 1, 0.3], "power_spawn": [-3.0, 2, 300, 0, 0.3],
	"teleport": [-5.0, 3, 100, 0, 0.5], "reveal": [-5.0, 2, 200, 0, 0.0],
	"capture": [-4.0, 2, 300, 0, 0.0], "crate": [-4.0, 2, 200, 0, 0.0],
	"ui_click": [-8.0, 3, 30, 0, 0.0], "ui_hover": [-16.0, 2, 40, 0, 0.0],
	"ui_error": [-6.0, 1, 200, 0, 0.0], "ui_open": [-8.0, 2, 100, 0, 0.0],
	"alert_attack": [-3.0, 1, 4000, 1, 0.0], "alert_info": [-5.0, 1, 1500, 0, 0.0],
	"victory": [0.0, 1, 0, 1, 0.0], "defeat": [0.0, 1, 0, 1, 0.0],
	"wave_incoming": [-2.0, 1, 2000, 1, 0.0],
}
const DEFAULT_CFG: Array = [-6.0, 3, 50, 0, 1.0]

var _cache: Dictionary = {}
var _last_variant: Dictionary = {}
var _music_duck_fx: AudioEffectAmplify = null
var _duck_tween: Tween = null
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _listener: AudioListener3D = null
var _focus: Vector3 = Vector3.ZERO
var _last_ms: Dictionary = {}
var _counts: Dictionary = {}
var _counts_frame: int = -1
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _music_players: Array[AudioStreamPlayer] = []
var _music_cur: int = 0
var _music_name: String = ""
var _music_tween: Tween = null
var _voice_player: AudioStreamPlayer = null
var _last_voice_ms: int = -100000


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_ensure_buses()
	_listener = AudioListener3D.new()
	_listener.name = "Listener"
	add_child(_listener)
	_listener.make_current()
	for i in POOL_3D:
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.unit_size = UNIT_SIZE_3D
		p.max_distance = MAX_HEAR_DISTANCE * 1.3
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.max_polyphony = 1
		add_child(p)
		_pool3d.append(p)
	for i in POOL_2D:
		var p2 := AudioStreamPlayer.new()
		p2.bus = &"SFX"
		add_child(p2)
		_pool2d.append(p2)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = &"Music"
		m.volume_db = -80.0
		add_child(m)
		_music_players.append(m)
	_voice_player = AudioStreamPlayer.new()
	_voice_player.bus = &"SFX"
	_voice_player.volume_db = -3.0
	add_child(_voice_player)
	apply_volumes()


func _process(_delta: float) -> void:
	var g: Game = Game.current
	if g != null and is_instance_valid(g.camera_rig):
		_focus = g.camera_rig.get_focus()
		_listener.global_position = Vector3(_focus.x, 1.0, _focus.z)
		_listener.global_basis = Basis(Vector3.UP, g.camera_rig.global_rotation.y)


func _ensure_buses() -> void:
	for bus_name in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, &"Master")
	# limitador no Master contra clipping em batalhas grandes
	if AudioServer.get_bus_effect_count(0) == 0:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -1.0
		lim.threshold_db = -4.0
		AudioServer.add_bus_effect(0, lim)
	# efeitos de mixagem no barramento SFX (cola a batalha + ambiência sutil)
	var sfx_idx: int = AudioServer.get_bus_index("SFX")
	if sfx_idx != -1 and AudioServer.get_bus_effect_count(sfx_idx) == 0:
		var comp := AudioEffectCompressor.new()
		comp.threshold = -12.0
		comp.ratio = 3.0
		comp.attack_us = 200.0
		comp.release_ms = 120.0
		AudioServer.add_bus_effect(sfx_idx, comp)
		var rev := AudioEffectReverb.new()
		rev.room_size = 0.25
		rev.damping = 0.72
		rev.wet = 0.07
		rev.dry = 1.0
		AudioServer.add_bus_effect(sfx_idx, rev)
	# efeito de ducking na música (para grandes explosões/poderes sem interferir no volume de Settings)
	var mus_idx: int = AudioServer.get_bus_index("Music")
	if mus_idx != -1 and AudioServer.get_bus_effect_count(mus_idx) == 0:
		_music_duck_fx = AudioEffectAmplify.new()
		_music_duck_fx.volume_db = 0.0
		AudioServer.add_bus_effect(mus_idx, _music_duck_fx)


func _duck_music(db: float = -3.5, recover_s: float = 0.65) -> void:
	if _music_duck_fx == null:
		return
	if _duck_tween != null and _duck_tween.is_valid():
		_duck_tween.kill()
	_music_duck_fx.volume_db = minf(_music_duck_fx.volume_db, db)
	_duck_tween = create_tween()
	_duck_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_duck_tween.tween_property(_music_duck_fx, "volume_db", 0.0, recover_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Reaplica volumes de Settings aos barramentos.
func apply_volumes() -> void:
	_set_bus("Master", Settings.master_volume)
	_set_bus("Music", Settings.music_volume)
	_set_bus("SFX", Settings.sfx_volume)


func _set_bus(bus_name: String, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	linear = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


# ---------------------------------------------------------------- carga
func _load_sfx_variants(sound_name: String) -> Array:
	var key: String = "var:" + sound_name
	if _cache.has(key):
		return _cache[key]
	var arr: Array = []
	var base_path: String = SFX_DIR + sound_name + ".wav"
	if ResourceLoader.exists(base_path):
		var st0: AudioStream = load(base_path) as AudioStream
		if st0 != null:
			arr.append(st0)
	for i in range(1, 5):
		var vpath: String = "%s%s_%d.wav" % [SFX_DIR, sound_name, i]
		if ResourceLoader.exists(vpath):
			var stv: AudioStream = load(vpath) as AudioStream
			if stv != null:
				arr.append(stv)
	_cache[key] = arr
	return arr


func _load_sfx(sound_name: String) -> AudioStream:
	var arr: Array = _load_sfx_variants(sound_name)
	if arr.is_empty():
		return null
	if arr.size() == 1:
		return arr[0]
	var prev: int = int(_last_variant.get(sound_name, -1))
	var idx: int = _rng.randi_range(0, arr.size() - 1)
	if idx == prev:
		idx = (idx + 1) % arr.size()
	_last_variant[sound_name] = idx
	return arr[idx]


func _load_music(track: String) -> AudioStream:
	var key: String = "music:" + track
	if _cache.has(key):
		return _cache[key]
	var st: AudioStream = null
	for ext in [".ogg", ".wav"]:
		var path: String = MUSIC_DIR + track + ext
		if ResourceLoader.exists(path):
			st = load(path) as AudioStream
			break
	if st is AudioStreamWAV:
		var w: AudioStreamWAV = st
		if w.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			var bytes_per_frame: int = (2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1) * (2 if w.stereo else 1)
			w.loop_begin = 0
			w.loop_end = w.data.size() / bytes_per_frame
			w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	elif st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	_cache[key] = st
	return st


## Carrega previamente (cache) todos os sons — opcional, evita engasgo no primeiro uso.
func preload_all() -> void:
	for n in CFG.keys():
		_load_sfx(n)


# ---------------------------------------------------------------- vozes
func _recount() -> void:
	var frame: int = Engine.get_process_frames()
	if frame == _counts_frame:
		return
	_counts_frame = frame
	_counts.clear()
	for p in _pool3d:
		if p.playing:
			var n: String = p.get_meta("snd", "")
			_counts[n] = int(_counts.get(n, 0)) + 1
	for p in _pool2d:
		if p.playing:
			var n2: String = p.get_meta("snd", "")
			_counts[n2] = int(_counts.get(n2, 0)) + 1


## Número de vozes de efeitos tocando agora (para testes/depuração).
func get_active_voices() -> int:
	var c: int = 0
	for p in _pool3d:
		if p.playing:
			c += 1
	for p in _pool2d:
		if p.playing:
			c += 1
	return c


func get_active_count(sound_name: String) -> int:
	_counts_frame = -1
	_recount()
	return int(_counts.get(sound_name, 0))


func _free_player(pool: Array, priority: int) -> Node:
	var oldest: Node = null
	var oldest_t: int = 1 << 60
	for p in pool:
		if not p.playing:
			return p
		if priority > 0:
			var t0: int = p.get_meta("t0", 0)
			if t0 < oldest_t and int(p.get_meta("prio", 0)) == 0:
				oldest_t = t0
				oldest = p
	if oldest != null:
		oldest.stop()
	return oldest


func _steal_same(sound_name: String) -> void:
	var oldest: Node = null
	var oldest_t: int = 1 << 60
	var all: Array = []
	all.append_array(_pool3d)
	all.append_array(_pool2d)
	for p in all:
		if p.playing and p.get_meta("snd", "") == sound_name:
			var t0: int = p.get_meta("t0", 0)
			if t0 < oldest_t:
				oldest_t = t0
				oldest = p
	if oldest != null:
		oldest.stop()
		_counts[sound_name] = maxi(0, int(_counts.get(sound_name, 1)) - 1)


## pos == Vector3.INF => som 2D (UI). Retorna o player usado (ou null).
func play(sound_name: String, pos: Vector3 = Vector3.INF, volume_db: float = 0.0, pitch_var: float = 0.08) -> Node:
	var stream: AudioStream = _load_sfx(sound_name)
	if stream == null:
		return null
	var cfg: Array = CFG.get(sound_name, DEFAULT_CFG)
	var is_3d: bool = pos != Vector3.INF
	var extra_db: float = 0.0
	if is_3d:
		var d: float = Vector2(pos.x - _focus.x, pos.z - _focus.z).length()
		if d > MAX_HEAR_DISTANCE:
			return null
		extra_db = -12.0 * clampf((d - 40.0) / 80.0, 0.0, 1.0)
	var now: int = Time.get_ticks_msec()
	var min_gap: int = cfg[2]
	if now - int(_last_ms.get(sound_name, -100000)) < min_gap:
		return null
	_recount()
	var prio: int = cfg[3]
	if int(_counts.get(sound_name, 0)) >= int(cfg[1]):
		if prio == 0:
			return null
		_steal_same(sound_name)
	var pool: Array = _pool3d if is_3d else _pool2d
	var pl: Node = _free_player(pool, prio)
	if pl == null:
		return null
	_last_ms[sound_name] = now
	_counts[sound_name] = int(_counts.get(sound_name, 0)) + 1
	pl.set_meta("snd", sound_name)
	pl.set_meta("t0", now)
	pl.set_meta("prio", prio)
	pl.stream = stream
	pl.volume_db = float(cfg[0]) + volume_db + extra_db
	var pv: float = pitch_var * float(cfg[4])
	pl.pitch_scale = _rng.randf_range(1.0 - pv, 1.0 + pv) if pv > 0.0 else 1.0
	if is_3d:
		(pl as AudioStreamPlayer3D).global_position = pos
	pl.play()
	if sound_name in ["explosion_big", "power_strike", "death_building", "power_emp"]:
		_duck_music(-3.5, 0.7)
	return pl


func play_ui(sound_name: String) -> void:
	play(sound_name, Vector3.INF, 0.0, 0.0)


# ---------------------------------------------------------------- vozes de unidades
func _voice_profile(unit: Entity) -> String:
	var fac: String = unit.faction_id
	if fac == "cx":
		return "cx"
	if fac == "vs":
		return "vs"
	if unit.is_air:
		return "cet_air"
	if unit.uclass == C.UClass.VEHICLE:
		return "cet_veh"
	return "cet_inf"


func _load_voice_variants(profile: String, action: String) -> Array:
	var key: String = "voice:%s_%s" % [profile, action]
	if _cache.has(key):
		return _cache[key]
	var arr: Array = []
	for i in range(0, 4):
		var path: String = "%s%s_%s_%d.wav" % [VOICE_DIR, profile, action, i]
		if ResourceLoader.exists(path):
			var st: AudioStream = load(path) as AudioStream
			if st != null:
				arr.append(st)
	_cache[key] = arr
	return arr


## Toca uma fala de resposta da unidade (action: "select", "move", "attack").
## Usa um canal dedicado com cooldown para unidades nunca falarem umas por cima das outras.
func play_unit_voice(unit: Entity, action: String) -> void:
	if unit == null or not is_instance_valid(unit) or _voice_player == null:
		return
	var now: int = Time.get_ticks_msec()
	if _voice_player.playing and now - _last_voice_ms < 750:
		return
	if now - _last_voice_ms < 450:
		return
	var prof: String = unit.def_id
	var arr: Array = _load_voice_variants(prof, action) if prof != "" else []
	if arr.is_empty():
		prof = _voice_profile(unit)
		arr = _load_voice_variants(prof, action)
	if arr.is_empty():
		return
	var vkey: String = "v:%s_%s" % [prof, action]
	var prev: int = int(_last_variant.get(vkey, -1))
	var idx: int = _rng.randi_range(0, arr.size() - 1)
	if arr.size() > 1 and idx == prev:
		idx = (idx + 1) % arr.size()
	_last_variant[vkey] = idx
	_last_voice_ms = now
	_voice_player.stream = arr[idx]
	_voice_player.pitch_scale = _rng.randf_range(0.98, 1.02)
	_voice_player.play()


# ---------------------------------------------------------------- música
func play_music(track: String, fade: float = 1.0) -> void:
	if track == _music_name and _music_players[_music_cur].playing:
		return
	var stream: AudioStream = _load_music(track)
	if stream == null:
		stop_music(fade)
		return
	var old: AudioStreamPlayer = _music_players[_music_cur]
	_music_cur = 1 - _music_cur
	var nw: AudioStreamPlayer = _music_players[_music_cur]
	_music_name = track
	nw.stream = stream
	nw.volume_db = -80.0 if fade > 0.0 else MUSIC_BASE_DB
	nw.play()
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if fade <= 0.0:
		old.stop()
		return
	_music_tween = create_tween()
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_tween.set_parallel(true)
	_music_tween.tween_property(nw, "volume_db", MUSIC_BASE_DB, fade)
	if old.playing:
		_music_tween.tween_property(old, "volume_db", -80.0, fade)
		_music_tween.chain().tween_callback(old.stop)


func stop_music(fade: float = 1.0) -> void:
	_music_name = ""
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	if fade <= 0.0:
		for m in _music_players:
			m.stop()
		return
	_music_tween = create_tween()
	_music_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_music_tween.set_parallel(true)
	for m in _music_players:
		if m.playing:
			_music_tween.tween_property(m, "volume_db", -80.0, fade)
	_music_tween.chain().tween_callback(_stop_all_music)


func _stop_all_music() -> void:
	for m in _music_players:
		m.stop()


## Nome da trilha atual ("" se nenhuma).
func current_music() -> String:
	return _music_name


## Para todos os efeitos e a música imediatamente.
func stop_all() -> void:
	for p in _pool3d:
		p.stop()
	for p2 in _pool2d:
		p2.stop()
	if _voice_player != null:
		_voice_player.stop()
	stop_music(0.0)
