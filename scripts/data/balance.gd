class_name Balance
extends RefCounted
## Constantes globais de balanceamento. OWNER: agente de conteúdo (pode ajustar VALORES; não renomeie/remova chaves).

## Recursos iniciais por opção do menu.
const START_RES := {
	"low": {"sup": 300, "ene": 60},
	"normal": {"sup": 600, "ene": 150},
	"high": {"sup": 1500, "ene": 500},
}

## Pontos de Líder (LP)
const LP_START := 1
## +1 LP a cada X segundos de partida.
const LP_TIME_INTERVAL := 90.0
## +1 LP a cada X de "valor" (sup+ene) de inimigos abatidos.
const LP_PER_KILL_VALUE := 700.0
## +LP ao subir o nível da base principal (nível 2 e 3).
const LP_HUB_LEVEL_BONUS := 1

## Veterania (XP = valor dos inimigos abatidos pela unidade).
const VET_XP: Array[float] = [0.0, 150.0, 400.0, 900.0]
const VET_DAMAGE: Array[float] = [1.0, 1.1, 1.2, 1.3]
const VET_HP: Array[float] = [1.0, 1.1, 1.2, 1.3]

## Produção
const QUEUE_MAX := 5
const RESEARCH_QUEUE_MAX := 3
const RECYCLE_REFUND := 0.5

## Captura de pontos (segundos para capturar com 1 esquadrão; mais unidades = mais rápido até 3x).
const CAPTURE_TIME := 8.0
const CAPTURE_RADIUS := 9.0
## Renda de pontos de recurso capturados (por segundo).
const NODE_INCOME := {
	"supply": {"sup": 3.0, "ene": 0.0},
	"energy": {"sup": 0.0, "ene": 2.0},
	"control": {"sup": 1.0, "ene": 0.5},
}

## Caixas de suprimento
const CRATE_VALUE := {"sup": 100, "ene": 25}
const CRATE_INTERVAL := 30.0
const CRATE_MAX := 6
const CRATE_PICKUP_RADIUS := 3.0

## População
const POP_PER_EXPANSION := 10
const POP_HARD_CAP := 120

## Expansões: exige alguma unidade própria a até X m do local.
const EXPANSION_CONTROL_RADIUS := 30.0

## Dominação
const DOMINATION_SCORE := 600.0
const DOMINATION_PER_POINT := 1.0

## Resistência (ondas)
const SURVIVAL_WAVES := 12
const SURVIVAL_FIRST_WAVE := 90.0
const SURVIVAL_WAVE_INTERVAL := 70.0
## Orçamento (sup+ene) da onda n = BASE + PER_WAVE * n * (1 + GROWTH * n)
const SURVIVAL_BUDGET_BASE := 200.0
const SURVIVAL_BUDGET_PER_WAVE := 170.0
const SURVIVAL_BUDGET_GROWTH := 0.09
const SURVIVAL_BONUS_PER_WAVE := {"sup": 200, "ene": 60}

## Mecânicas de facção
## CET "Reparo de Campo": % da vida máxima por segundo fora de combate (veículos e estruturas).
const CET_FIELD_REPAIR := 0.012
## VS "Reciclagem": fração do custo devolvida quando uma unidade VS morre.
const VS_RECYCLE := 0.25
## VS "Rede Sináptica": +dano por aliado VS próximo, raio e teto.
const VS_SYNERGY_PER_ALLY := 0.05
const VS_SYNERGY_RADIUS := 12.0
const VS_SYNERGY_MAX := 0.25

## Alertas
const UNDER_ATTACK_ALERT_COOLDOWN := 12.0

## --- Chaves adicionais (conteúdo) ---
## Atraso (s) sem dano para a regeneração fora de combate começar (informativo; a lógica fica em Entity/Unit).
const REGEN_DELAY := 6.0
## Dificuldade da IA: multiplicador de renda por nível (usado pela IA/PlayerState quando quiser).
const AI_INCOME_MULT := {"facil": 0.8, "normal": 1.0, "dificil": 1.15, "brutal": 1.35, "passivo": 0.0}
## Recompensa de destruição de prédios/torretas para LP: fração do custo contada como "valor abatido".
const BUILDING_KILL_VALUE_MULT := 0.5
## Dano em estruturas do modo Resistência: horda ganha +X% de vida por onda (informativo para o modo).
const SURVIVAL_HP_GROWTH := 0.02
