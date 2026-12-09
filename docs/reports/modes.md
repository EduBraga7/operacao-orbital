# Relatório — agente modes

Arquivos: `scripts/core/ModeController.gd`, helpers `scripts/core/mode_survival.gd` e `scripts/core/mode_tutorial.gd`
(RefCounted sem `class_name`, carregados por `preload`), testes `tests/modes_logic.{gd,tscn}`.

## O que foi construído
- **Todos os modos**: a cada 0,5 s, jogador não-horde vivo sem `BaseHub` vivo -> `game.defeat_player`. Aniquilação/Dominação/Tutorial:
  restando 1 equipe -> `end_match(equipe)` (só se a partida começou com 2+ equipes; 0 equipes -> `end_match(-1)`). Nunca encerra duas vezes
  (flag `ended` + `game.is_over`). Carência de 1 s no início.
- **Caixas**: primeira após 20 s, depois a cada `Balance.CRATE_INTERVAL`, em ponto livre de `crate_spawns` (sem caixa a 4 m), até `CRATE_MAX`.
  Notifica "Caixa de suprimentos disponível" + ping dourado no minimapa.
- **Dominação**: +`DOMINATION_PER_POINT`/s por ponto "control" da equipe dona; marcos 50/75/90% (`notify` + `mode_event("domination_milestone")`
  + som `alert_info`); vitória ao atingir `DOMINATION_SCORE`.
- **Resistência** (`mode_survival.gd`): ondas da horda (`horde_pid`), aviso 10 s antes (notify "warn" + `Sfx.play("wave_incoming")` +
  `mode_event("wave_incoming")`), orçamento `SURVIVAL_BUDGET_BASE + PER_WAVE*w*(1+GROWTH*w)` (onda 1-2 x0,85; chefe a cada 4ª x1,15; final x1,3).
  Composição ponderada por progresso: ondas 1-3 só infantaria/veículos leves, depois T2/pesadas; aeronaves a partir da onda 4; chefes reservam 55%
  do orçamento a unidades pesadas. Exclui temporárias, `vs_ghost_tower`, `vs_drone` e unidades sem dano. Máx. 48 unidades/onda. Vida +`SURVIVAL_HP_GROWTH`
  por onda. Facção: `survival_horde_faction`; se "" sorteia uma facção por onda (usa `spawn_unit` com defs de qualquer facção).
  Surgem em `wave_spawns` (fallback: start_sites livres, depois bordas), `count_stat=false`, ataque em marcha à estrutura mais próxima;
  a cada 4 s unidades ociosas são reordenadas (atacam diretamente alvo a <30 m, mesmo sem visão/névoa). Onda limpa -> bônus
  `SURVIVAL_BONUS_PER_WAVE` para cada jogador vivo ("Onda N repelida! +200 S +60 E"), próxima onda adiantada para <=30 s, música `tension` <-> `battle`.
  Última onda limpa -> vitória da equipe dos jogadores. Todos derrotados -> `end_match(C.HORDE_TEAM)`.
- **Tutorial** (`mode_tutorial.gd`, 10 passos): câmera, seleção, mover, construir Quartel, treinar, capturar, economia, counters, Poder de Líder
  (texto muda após desbloquear), destruir posto inimigo. Verificação por estado + `EventBus` (flags cumulativas: fazer antes também vale).
  Concede recursos/LP/reforços para nunca travar. "Objetivo concluído!" + som `upgrade_complete` + `mode_event("tutorial_step")`.
  Vitória pela regra geral quando a base inimiga cai.

## API extra
- `ModeController.advance_tutorial()` (pular passo; testes/HUD), `finish_match(team)`, `team_label(team)`, `ended`.
- Eventos extras em `EventBus.mode_event`: `"wave_started"` {wave,total,boss,units}, `"wave_cleared"` {wave,total,final,bonus}.

## `get_hud_info()`
Sempre `mode`, `title`, `objective`. Chaves específicas só no respectivo modo: dominação (`scores`, `score_target`), resistência
(`wave`, `waves_total`, `next_wave_in`), tutorial (`tutorial_title`, `tutorial_text`, `tutorial_step` (1-based), `tutorial_steps`). O HUD deve usar `.get`.

## Pedidos para outros módulos
- **FogOfWar**: `is_entity_visible_to_team(C.HORDE_TEAM, e)` deve retornar true (a horda enxerga tudo), senão a auto-aquisição de alvos da horda
  depende só das ordens de 4 s do ModeController.
- **HUD**: mostrar `tutorial_text` com 2-3 linhas (usa `\n`); usar `get_hud_info()` por modo.
- **AIDirector**: dificuldade "passivo" não deve atacar nem construir (tutorial).
- **PlayerController/RTSCamera**: o tutorial lê `controller.selected`, `EventBus.selection_changed` e `camera_rig.get_focus()` / `rotation.y`.

## Problemas conhecidos
- Com `PlayerController`/`RTSCamera`/`FogOfWar`/IA ainda stubs, os passos de câmera/seleção/construção só foram testados via `advance_tutorial()`.
- `bash tools/check.sh --no-import` mostrou erro em `menu_codex.gd` (MenuModelView) — arquivo de outro agente.

## Testes
`tests/modes_logic.tscn` (470 verificações, 0 falhas): aniquilação, dominação (placar, marcos, vitória), resistência (aviso, ondas, ordens,
bônus, vitória final, derrota), composição de ondas das 3 facções (orçamento, sem temporárias), tutorial (passos, HUD, vitória), caixas indiretamente.
Automatch: survival (horda venceu bases passivas em ~284 s, sem erros) e dominação (sem erros; timeout sem IA real).
Rodar: `godot --headless --path . --quit-after 14000 res://tests/modes_logic.tscn`.
