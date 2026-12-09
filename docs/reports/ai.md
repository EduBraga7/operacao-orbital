# Relatório — módulo IA (agente `ai`)

## O que foi construído

`AIDirector` (um por jogador de IA, criado pelo `Game`) usa **somente a API pública**: `Commands.*`, consultas do `Game`
(`get_units`, `get_structures`, `enemies_in_radius`, `find_nearest_enemy`, `fog.is_entity_visible_to_team`), `PlayerState`
e `game.powers.get_power_state/get_player_powers`. Respeita a névoa (só mira/memoriza o que o time vê; estruturas
inimigas vistas ficam em memória). Não há acesso a dados escondidos.

O diretor delega a seis módulos `RefCounted` (sem `class_name`, carregados por `preload`):

| Arquivo | Responsabilidade |
|---|---|
| `scripts/ai/AIDirector.gd` | Ciclo (`setup`, `tick`, `get_debug_state`), escalonamento entre IAs, `income_mult`, métricas de desempenho |
| `scripts/ai/ai_config.gd` | Parâmetros por dificuldade (dados puros, tipados) |
| `scripts/ai/ai_intel.gd` | Sensores e memória: ameaças perto de estruturas/pontos, estruturas inimigas conhecidas, papéis das unidades (blackboard), poder do exército |
| `scripts/ai/ai_builder.gd` | Ordem de abertura, economia, produção, níveis da base, torretas, armaria/pesquisas, expansões, reconstrução |
| `scripts/ai/ai_production.gd` | Produção por pontuação de utilidade (pedra-papel-tesoura + `bonus_vs`), filas curtas, pop, reservas do construtor |
| `scripts/ai/ai_army.gd` | Reunião, captura de pontos, defesa, ondas de ataque, recuo, foco de fogo |
| `scripts/ai/ai_tactics.gd` | Habilidades de unidades por tipo e Poderes de Líder |

### Camadas

1. **Construção.** Abertura por dificuldade (ex.: suprimento, quartel, suprimento, garagem; dificil/brutal trocam
   o 2º suprimento pela garagem). Depois: nível 2 da base (por tempo ou quando a população trava), energia só quando
   falta, armaria/hangar, extras de economia, melhorias para tier 2, nível 3, produção extra quando há sobra,
   melhoria de bases de expansão. Reservas (`reserve_sup/ene`) só são feitas se dá para juntar no horizonte.
   Expansões: escolhe local, manda uma unidade (papel `expand`) até perto e usa `Commands.build_expansion`.
   Torretas por base e a partir de certo tempo (ou imediatamente se ameaçado; +1 em Sobrevivência).
2. **Produção.** Pontuação = eficácia contra a composição inimiga vista (`CombatRules.rps_mult`, `bonus_vs`,
   capacidade de acertar ar/solo) elevada a `counter_w*2` × qualidade (poder por custo) / diversidade. Suporte
   (`heal_pulse`) e artilharia (`deploy_mode`) têm limites de participação (~14% / ~17%) e só aparecem com exército
   mínimo. Espera um item melhor "quase pago" (≤ 8 s) em vez de gastar com algo pior; ignora reservas sob ameaça
   na base. Unidades de tier 2 entram quando a base/prédio permite e o ganho justifica a melhoria.
3. **Exército.** Máquina de estados `reunir → atacar` (onda), `defender`, `recuar`. Reúne a ~27 m em direção ao
   inimigo; capturas (pontos de controle primeiro em Dominação; energia ignorada quando sobra); defesa em
   duas escalas (destacamento em incursão pequena, exército inteiro em ameaça à base principal); onda quando o
   poder passa do limiar (`wave_base + wave_growth*n`, com gatilho por população); reagrupa antes de engajar;
   reforços seguem a onda; recuo de feridos (dificil+) e foco de fogo (brutal). Em Sobrevivência defende aliados
   e bases (alvos são ondas de IA do modo).
4. **Habilidades** (normal+): uma heurística por tipo (`aoe_damage`, `salvo`, `single_shot`, `dot_cone`,
   `self_buff`, `emp_pulse`, `aura_buff`, `heal_pulse`, `blink`, `deploy_mode`, `spawn_drones`, `beam_channel`),
   emitidas por `Commands.ability`.
5. **Poderes de Líder** (normal+): desbloqueia na ordem do comandante e usa por heurística (ataque no maior
   aglomerado inimigo, cura/buff sobre aliados feridos/em combate, reforços na base ameaçada, revelar/teletransportar
   quando há motivo).

### Dificuldades

| | think (s) | renda | counters | primeira onda (poder) | extras |
|---|---|---|---|---|---|
| facil | 2.5 | 0.85 | não | 540 s | sem expansão, habilidades/poderes tardios, "distrai-se" ocasionalmente |
| normal | 1.6 | 1.0 | básicos (0.6) | 330 s | expande depois |
| dificil | 1.0 | 1.1 | completos | 270 s | recuo de feridos, mais capturas |
| brutal | 0.7 | 1.35 | fortes | 240 s | foco de fogo, agressividade maior |
| passivo | 2.5 | 0.6 | — | nunca | 2 torretas/base, ≤ 4 unidades, sem poderes |

`player.income_mult` é definido no `setup` (seguido de `recompute_income()`). Os temporizadores de pensamento são
escalonados por id de jogador e têm jitter de ±10 %. `micro` (habilidades) roda em intervalo próprio (0.5–0.9 s).

## API pública adicional

- `AIDirector.difficulty`, `.cfg`, `.army`, `.builder`, `.prod`, `.intel`, `.tactics` (somente leitura para HUD/testes).
- `AIDirector.get_debug_state() -> String`: uma linha em pt-BR, ex.:
  `IA IA0 [normal] fase: Ofensiva | exército 7 (força 1253) | onda 1 (assalto, 4 un.) -> Quartel | alvo: Quartel | renda: 19.5 S/s 6.5 E/s | recursos: 135 S 526 E | pop 28/60 | LP 7 | construção: desenvolvimento`
- Contadores/profiling para testes: `prof_think_us`, `prof_micro_us`, `prof_thinks`, `prof_think_peak_us`.

## Premissas

- `Game` chama `ai.tick(delta)` a cada frame de física e `setup(game, player)` depois de criar o jogador;
  `player.ai_difficulty` traz a dificuldade (valor inválido vira `normal`).
- Estruturas de expansão exigem unidade por perto; a IA nunca "teletransporta" a construção.
- Em partidas de teste do modo espectador a névoa é desligada, então a IA enxerga tudo.
- Pontos de energia só são evitados quando a energia já é abundante (>350 e renda >2.5/s).
- Unidades marcadas com `temporary_left` (drones/convocações) são ignoradas na contagem de exército.

## Pedidos a outros módulos

1. **`PlayerController.gd` (~linha 371)**: quando uma `SupplyCrate` é destruída/liberada, o código faz `Array.has()`
   com instância inválida em um array tipado → `ERROR: Attempted to use 'has' an object into a TypedArray, that does
   not inherit from 'GDScript'`. Aparece repetidamente em partidas com a UI/Player controller ativa (inclusive nos
   testes automáticos da IA); não é da IA. Sugestão: checar `is_instance_valid` antes do `has`, ou guardar ids.
2. Nenhum outro pedido bloqueante.

## Problemas conhecidos / limitações

- Partidas IA x IA terminam em ~5–10 min de jogo nas dificuldades altas (alvo era 10–25). Facil x facil leva ~10 min.
  Basta aumentar `wave_first`/`wave_base` em `ai_config.gd` se for desejada duração maior.
- A IA `normal` costuma ter só 1 quartel/1 garagem: o 5º slot da base nível 2 vai para o suprimento extra; armaria/hangar
  e pesquisas aparecem após o nível 3 ou nas expansões (dificil/brutal pesquisam normalmente).
- Em Sobrevivência com muito excedente de suprimento e pop no teto, o exército fica reunido em casa (defende, não ataca).
- Em partidas 4 jogadores a IA escolhe o inimigo mais próximo/mais fraco; aliados da mesma equipe só são defendidos no
  modo Sobrevivência e quando atacados perto de suas estruturas.
- Custo de CPU: pensar médio ≈ 0.7–0.8 ms por avaliação (pico ≈ 7 ms), micro ≈ 1 s acumulado a cada 8 min de jogo.

## Como foi testado

- `bash tools/check.sh` (com import): `CompileAll: 122 scripts verificados, 0 falhas`, `DataCheck: 0 erros`.
- `tests/ai_basic.tscn` (automático, PASS/FAIL, ~200 s de jogo em headless):
  `godot --headless --path . --fixed-fps 30 res://tests/ai_basic.tscn`.
  Valida a ordem de parâmetros por dificuldade, `income_mult`, depuração em pt-BR, produção/construção da IA normal
  e que a IA passiva constrói torretas, mantém ≤ 4 unidades e não mata ninguém.
- `tests/ai_match.tscn` + `bash tests/ai_run.sh --players=cet,cx --diff=normal,dificil --map=... --mode=... --teams=... --max-time=... --report=60`:
  partida IA x IA com linhas `AIM t=...` (estado), `AIM comp` (unidades/prédios/pesquisas), `AIM pow` (poderes) e
  `AIM perf`, e `AIM_RESULT {json}` no fim.
- Partidas executadas sem erro de script: cet x cx normal (cratera, 7 min), cet x vs dificil (9 min), vs brutal x cx
  facil (5 min, brutal vence), cx x cet facil (10 min), domínio em platô ferrugem (6 min), 2v2 em selva_kaeli com
  dificuldades mistas (7 min), passivo x normal (6 min, passivo não ataca), sobrevivência em vale_thule 700 s
  (IAs aliadas defendem e usam poderes).
