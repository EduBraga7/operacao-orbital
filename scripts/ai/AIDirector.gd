class_name AIDirector
extends Node
## IA de escaramuça de um jogador. Usa SOMENTE a API pública (Commands.*, game.get_*/query_*, PlayerState),
## com as mesmas regras do humano. OWNER: agente ai.
##
## Camadas (GDD §7.2, expandido):
##  1. Ordem de construção inicial por facção + expansão dinâmica (prédios, nível da base, torretas, expansões).
##  2. Produção por "utility scoring": contagem das classes inimigas vistas -> pesos para counters
##     (pedra-papel-tesoura), respeitando tiers/nível, custo, pop.
##  3. Exército: reunião, defesa da base (inimigos perto de estruturas próprias), captura de pontos de recurso
##     e de controle (Dominação), ataques em ondas quando força >= limiar (alvo: estrutura inimiga mais próxima /
##     pontos), recuo de unidades muito feridas (difícil+), uso de habilidades (normal+).
##  4. Pesquisa de melhorias e desbloqueio/uso de Poderes de Líder (alvo = maior aglomerado inimigo / cura em
##     aliados feridos / reforços).
## Dificuldades: "facil", "normal", "dificil", "brutal" (brutal com bônus de renda via player.income_mult),
## e "passivo" (tutorial: só defende com torretas e unidades paradas).
## Avaliação a cada ~1.0–2.5 s (conforme dificuldade), escalonada; tick() barato nos demais frames.
##
## Implementação em módulos (scripts/ai/ai_*.gd): ai_config (parâmetros por dificuldade), ai_intel (sensores,
## memória, ameaças), ai_builder (construção/pesquisa/expansão), ai_production (unidades), ai_army (exército,
## captura, ondas), ai_tactics (habilidades e Poderes de Líder).

const Cfg = preload("res://scripts/ai/ai_config.gd")
const Intel = preload("res://scripts/ai/ai_intel.gd")
const Builder = preload("res://scripts/ai/ai_builder.gd")
const Prod = preload("res://scripts/ai/ai_production.gd")
const Army = preload("res://scripts/ai/ai_army.gd")
const Tactics = preload("res://scripts/ai/ai_tactics.gd")

var game: Game = null
var player: PlayerState = null
var difficulty: String = "normal"

var cfg: Cfg = null
var intel: Intel = null
var builder: Builder = null
var prod: Prod = null
var army: Army = null
var tactics: Tactics = null

## Diagnóstico de desempenho (µs acumulados em _think/_micro; usado só em testes).
var prof_think_us: int = 0
var prof_micro_us: int = 0
var prof_thinks: int = 0
var prof_think_peak_us: int = 0

var _think_t: float = 0.0
var _micro_t: float = 0.0
var _ready_ok: bool = false


func setup(p_game: Game, p_player: PlayerState) -> void:
	game = p_game
	player = p_player
	difficulty = player.ai_difficulty
	if not (difficulty in ["facil", "normal", "dificil", "brutal", "passivo"]):
		difficulty = "normal"
	cfg = Cfg.new()
	cfg.configure(difficulty)
	player.income_mult = cfg.income_mult
	player.recompute_income()
	intel = Intel.new()
	intel.setup(game, player, cfg)
	prod = Prod.new()
	prod.setup(intel)
	builder = Builder.new()
	builder.setup(intel, prod)
	army = Army.new()
	army.setup(intel)
	tactics = Tactics.new()
	tactics.setup(intel, army)
	# escalonamento entre IAs: cada jogador começa em um instante diferente
	_think_t = 0.25 + float(player.id) * 0.37
	_micro_t = 1.0 + float(player.id) * 0.21
	_ready_ok = true


func _exit_tree() -> void:
	_ready_ok = false
	for m in [builder, prod, army, tactics, intel]:
		if m != null:
			m.release()


## Chamado pelo Game a cada frame de física.
func tick(delta: float) -> void:
	if not _ready_ok or game == null or player == null or not player.alive or game.is_over or not game.is_setup_done:
		return
	_think_t -= delta
	_micro_t -= delta
	if _think_t <= 0.0:
		_think_t = cfg.think * game.rng.randf_range(0.9, 1.1)
		var t0 := Time.get_ticks_usec()
		_think()
		var dt := Time.get_ticks_usec() - t0
		prof_think_us += dt
		prof_thinks += 1
		prof_think_peak_us = maxi(prof_think_peak_us, dt)
	if _micro_t <= 0.0:
		_micro_t = clampf(cfg.think * 0.5, 0.5, 0.9)
		var t1 := Time.get_ticks_usec()
		_micro()
		prof_micro_us += Time.get_ticks_usec() - t1


## Avaliação completa: sensores -> construção -> produção -> exército -> poderes.
func _think() -> void:
	var now := game.elapsed
	intel.refresh()
	if cfg.passive:
		builder.think()
		prod.think_passive()
		army.think()
		return
	var lazy := cfg.lazy > 0.0 and game.rng.randf() < cfg.lazy
	if not lazy:
		builder.think()
		prod.think()
	army.think()
	tactics.powers(now)


## Habilidades de unidade (mais frequente que o pensamento completo).
func _micro() -> void:
	intel.refresh_my_units()
	tactics.micro(game.elapsed)


## Texto curto de depuração (estado atual) — exibido no modo espectador.
func get_debug_state() -> String:
	if not _ready_ok or intel == null:
		return ""
	var t := game.elapsed
	var fase := "Abertura"
	if cfg.passive:
		fase = "Passiva"
	elif army.mode == "defender":
		fase = "Defesa"
	elif army.mode == "atacar":
		fase = "Ofensiva"
	elif army.mode == "recuar":
		fase = "Recuo"
	elif builder.status != "" and not builder.status.begins_with("abertura"):
		fase = "Desenvolvimento" if t < 420.0 else "Meio de jogo"
	var alvo := army.wave_target_desc if army.mode == "atacar" else "—"
	return "IA %s [%s] fase: %s | %s | alvo: %s | renda: %.1f S/s %.1f E/s | recursos: %d S %d E | pop %d/%d | LP %d | construção: %s" % [
		player.player_name, difficulty, fase, army.describe(), alvo, player.supply_rate, player.energy_rate,
		int(player.supplies), int(player.energy), player.pop, player.pop_cap, player.leader_points, builder.status]
