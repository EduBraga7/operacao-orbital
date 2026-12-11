extends RefCounted
## Parâmetros da IA por dificuldade (dados puros, tipados). OWNER: agente ai.
## Valores de "força" (wave_*) são em unidades de Unit.get_power_rating().

var diff: String = "normal"
## Intervalo entre avaliações completas (s).
var think: float = 1.6
var income_mult: float = 1.0
## Habilidades de unidade / Poderes de Líder: só a partir de X segundos de partida.
var ability_after: float = 120.0
var power_after: float = 240.0
## Expoente do pontuador de counters (0 = sem counters; 2+ = counters fortes).
var counter_w: float = 1.0
var expand: bool = true
var expand_after: float = 400.0
var max_expansions: int = 1
## Profundidade das filas de produção.
var queue_depth: int = 1
var opening: Array[String] = ["supply", "barracks", "supply", "garage"]
var hub2_after: float = 240.0
var hub3_after: float = 600.0
var research: bool = true
var research_after: float = 300.0
var tier2_after: float = 200.0
## Torretas desejadas por base e a partir de quando.
var turrets_per_hub: int = 1
var turret_after: float = 300.0
## Ataques em ondas.
var wave_first: float = 330.0
var wave_base: float = 560.0
var wave_growth: float = 45.0
var wave_pop_trigger: float = 0.88
var wave_cooldown: float = 45.0
var min_wave_units: int = 5
## Táticas.
var retreat: bool = false
var focus_fire: bool = false
var stage_regroup: bool = true
var smart_defense: bool = true
var capture_tasks: int = 2
var capture_control_squads: int = 2
## Fração mínima de itens de economia/produção etc.
var max_builds_per_think: int = 2
var passive: bool = false
## Máximo de unidades no modo passivo (tutorial).
var passive_units: int = 4
## Teto de poder do exército a produzir (0 = ilimitado) — evita excesso de gastos na dificuldade fácil.
var floor_power_per_min: float = 60.0
## Chance de erro de atenção: fração dos "thinks" ignorados pelo planejamento de produção (facil).
var lazy: float = 0.0
## Bônus de agressividade (reduz o limiar de ondas quando o inimigo está fraco).
var aggression: float = 1.0


func configure(difficulty: String) -> void:
	var p := self
	p.diff = difficulty
	match difficulty:
		"facil":
			p.think = 2.5
			p.income_mult = 0.85
			p.ability_after = 720.0
			p.power_after = 720.0
			p.counter_w = 0.0
			p.expand = false
			p.max_expansions = 0
			p.queue_depth = 1
			p.hub2_after = 420.0
			p.hub3_after = 960.0
			p.research = false
			p.research_after = 700.0
			p.tier2_after = 420.0
			p.turrets_per_hub = 1
			p.turret_after = 420.0
			p.wave_first = 540.0
			p.wave_base = 820.0
			p.wave_growth = 35.0
			p.wave_pop_trigger = 0.95
			p.wave_cooldown = 90.0
			p.min_wave_units = 7
			p.retreat = false
			p.focus_fire = false
			p.stage_regroup = false
			p.smart_defense = false
			p.capture_tasks = 1
			p.capture_control_squads = 1
			p.max_builds_per_think = 1
			p.floor_power_per_min = 30.0
			p.lazy = 0.35
			p.aggression = 0.8
		"normal":
			p.think = 1.6
			p.income_mult = 1.0
			p.ability_after = 150.0
			p.power_after = 300.0
			p.counter_w = 0.6
			p.expand = true
			p.expand_after = 420.0
			p.max_expansions = 1
			p.queue_depth = 1
			p.hub2_after = 240.0
			p.hub3_after = 620.0
			p.research = true
			p.research_after = 330.0
			p.tier2_after = 220.0
			p.turrets_per_hub = 1
			p.turret_after = 300.0
			p.wave_first = 330.0
			p.wave_base = 560.0
			p.wave_growth = 45.0
			p.wave_pop_trigger = 0.9
			p.wave_cooldown = 60.0
			p.min_wave_units = 6
			p.retreat = false
			p.focus_fire = false
			p.stage_regroup = true
			p.smart_defense = true
			p.capture_tasks = 2
			p.capture_control_squads = 2
			p.max_builds_per_think = 2
			p.lazy = 0.1
			p.aggression = 1.0
		"dificil":
			p.think = 1.0
			p.income_mult = 1.1
			p.ability_after = 60.0
			p.power_after = 120.0
			p.counter_w = 1.0
			p.expand = true
			p.expand_after = 200.0
			p.max_expansions = 2
			p.queue_depth = 2
			p.hub2_after = 150.0
			p.hub3_after = 420.0
			p.research = true
			p.research_after = 170.0
			p.tier2_after = 120.0
			p.turrets_per_hub = 1
			p.turret_after = 260.0
			p.opening = ["supply", "barracks", "garage", "supply"]
			p.wave_first = 270.0
			p.wave_base = 460.0
			p.wave_growth = 45.0
			p.wave_pop_trigger = 0.85
			p.wave_cooldown = 40.0
			p.min_wave_units = 6
			p.retreat = true
			p.focus_fire = false
			p.stage_regroup = true
			p.smart_defense = true
			p.capture_tasks = 3
			p.capture_control_squads = 2
			p.max_builds_per_think = 3
			p.lazy = 0.0
			p.aggression = 1.1
		"brutal":
			p.think = 0.7
			p.income_mult = 1.35
			p.ability_after = 30.0
			p.power_after = 60.0
			p.counter_w = 1.4
			p.expand = true
			p.expand_after = 150.0
			p.max_expansions = 2
			p.queue_depth = 2
			p.hub2_after = 120.0
			p.hub3_after = 330.0
			p.research = true
			p.research_after = 130.0
			p.tier2_after = 90.0
			p.turrets_per_hub = 1
			p.turret_after = 240.0
			p.opening = ["supply", "barracks", "garage", "supply"]
			p.wave_first = 240.0
			p.wave_base = 400.0
			p.wave_growth = 50.0
			p.wave_pop_trigger = 0.8
			p.wave_cooldown = 30.0
			p.min_wave_units = 5
			p.retreat = true
			p.focus_fire = true
			p.stage_regroup = true
			p.smart_defense = true
			p.capture_tasks = 4
			p.capture_control_squads = 3
			p.max_builds_per_think = 4
			p.lazy = 0.0
			p.aggression = 1.25
		"passivo":
			p.think = 2.5
			p.income_mult = 0.6
			p.ability_after = 99999.0
			p.power_after = 99999.0
			p.counter_w = 0.0
			p.expand = false
			p.max_expansions = 0
			p.research = false
			p.passive = true
			p.passive_units = 4
			p.turrets_per_hub = 2
			p.turret_after = 0.0
			p.retreat = false
			p.capture_tasks = 0
			p.max_builds_per_think = 1
		_:
			configure("normal")
			return
	# Ritmo lento (Balance.PACE_AI): adia níveis, expansões, pesquisas e ondas na mesma proporção da economia.
	var k := Balance.pace_ai()
	if k != 1.0 and not p.passive:
		p.ability_after *= k
		p.power_after *= k
		p.expand_after *= k
		p.hub2_after *= k
		p.hub3_after *= k
		p.research_after *= k
		p.tier2_after *= k
		p.turret_after *= k
		p.wave_first *= k
		p.wave_base *= k
		p.wave_growth *= k
		p.wave_cooldown *= k
