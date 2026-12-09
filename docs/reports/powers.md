# Relatório — agente powers

Arquivos meus: `scripts/systems/PowersSystem.gd`, `tests/powers_all.gd` + `tests/powers_all.tscn`.

## O que foi construído
`PowersSystem` completo (todos os 9 tipos de efeito, todos os parâmetros documentados no §6.10):
- **Regras**: `get_player_powers`, `get_power_state` (chaves exatas do contrato), `unlock` (gasta LP, `unlocked_powers`,
  `EventBus.power_unlocked`, `Sfx power_ready` + notificação), `use` (valida vivo/partida/desbloqueio/requisitos/recarga/custo/alvo,
  cobra via `player.spend`, inicia recarga em `player.power_cooldowns`, `stats.powers_used`, `EventBus.power_used`, executa).
  Motivos em pt-BR: "Pontos de Líder insuficientes", "Requer base nível N", "Requer pesquisa X", "Em recarga (12 s)",
  "Energia insuficiente", "Poder bloqueado", "Nenhuma unidade para teleportar"...
- **reveal**: `fog.reveal` + zona ciano + onda + `Sfx reveal`.
- **strike**: telegrafia (zonas vermelhas), padrões `random`/`line` (`context.dir`, senão base principal -> alvo; `length`, `spread` lateral),
  `count/interval/delay`, visuais `orbital` (`effects.orbital_strike`), `missile` (rocket), `bomb`, `plasma`, `drone` (`effects.launch` do céu);
  dano `CombatRules.damage_area` com `{"no_rps": true}` só em inimigos; `stun`. Supremos têm onda de choque e tremor por impacto.
- **beam**: instância persistente que se move a `speed`, dano contínuo a cada 0,2 s (queda leve até a borda), feixe duplo do céu +
  zona móvel + explosões/tremor/som periódicos. `controllable` segue `set_beam_target`; sem chamadas por 1,5 s (ou IA) o feixe
  se guia sozinho ao aglomerado de inimigos visíveis mais denso (a cada 1 s; sem alvos visíveis, rumo à base inimiga mais próxima).
- **heal_zone** (hps, shield_hps, `affects_buildings`), **buff_zone** (aliados/inimigos, status `power_<id>` renovado a cada 0,25 s;
  `global=true` = todas as unidades próprias, renovado a cada 0,5 s), **stun_zone** (stun + dano nas classes listadas, eco de onda),
  **dot_zone** (dano a cada 0,5 s).
- **spawn**: cápsulas (`effects.drop_pod`) escalonadas em anéis, `game.spawn_unit(pid, id, pos, facing, false, temporary)` ao pousar
  + `impact_damage`/`impact_radius` aos inimigos; sem cápsulas: `teleport_flash` + spawn imediato.
- **teleport**: `context.units` ou, se vazio, o exército (as `max_units` mais distantes do alvo); formação em espiral com
  `pathfinder.nearest_free`, flashes na origem (agrupados) e no destino, `order_stop()`.
- **tick**: recargas de TODOS os jogadores, ações agendadas e instâncias, em tempo de jogo (seguro com pausa/time_scale/fps fixo).
  Instâncias de jogador derrotado são limpas.
- **Justiça/feedback**: poder inimigo ofensivo perto de unidades/estruturas do jogador local em área visível -> notificação
  de alerta ("Ataque orbital inimigo!", "Feixe orbital inimigo!"...), `minimap_ping` e `alert_attack`. Efeitos de inimigos
  só são mostrados/sonorizados em áreas visíveis ao jogador local.
- Dano creditado à base principal do jogador (`_source`): estatísticas `damage_dealt`, abates e LP por abate funcionam.

## API extra pública
`get_cooldown(pid, power_id) -> float`, `get_active_powers(pid) -> Array[Dictionary]` ({power_id, kind, time_left, pos}),
`get_beam_position(pid) -> Vector3` (INF se inativo), `get_beam_time_left(pid) -> float`.

## Premissas sobre outros módulos
- `Effects` (zone/beam/launch/drop_pod/orbital_strike/shockwave/explosion/teleport_flash/floating_text), `FogOfWar.reveal`,
  `Game.spawn_unit/query_radius/get_main_hub/is_visible_to`, `Unit.teleport_to/order_stop`, `Pathfinder.nearest_free`, `RTSCamera.shake`.
- `PlayerController` deve chamar `game.powers.set_beam_target(pid, pos)` a cada frame enquanto o feixe do jogador local estiver ativo
  (`is_beam_active(pid)`), e passar `context.units` (seleção) ao usar poderes de teleporte.
- `impact_damage` dos poderes `spawn` é interpretado como dano aproximado total no centro: é dividido entre as cápsulas (x1,5 / n).

## Pedidos para outros módulos
- `PlayerController.gd:371` (`_on_entity_died`): `selected.has(entity)` com Array tipado dá ERROR "Attempted to use 'has' an object
  into a TypedArray" quando a entidade que morre é um `SupplyCrate` (visto em partida de teste). Não é meu arquivo.
- HUD/AI: usar `get_power_state(...)["use_reason"]` para o texto de botão desabilitado.

## Problemas conhecidos
- Nenhum no meu módulo. Com `AIDirector` ainda stub, o uso de poderes pela IA não foi exercitado em partida completa.

## Como testei
`godot --headless --path . --fixed-fps 60 --quit-after 60000 res://tests/powers_all.tscn` — 6 partidas (um por comandante, 24 poderes):
regras de desbloqueio/LP/nível, custo exato, recarga (bloqueio, estado, decremento), efeito de cada tipo (dano via `damage_dealt`,
ausência de fogo amigo, curas, status de buff/stun, spawn + temporários, teleporte com seleção e do exército, feixe se movendo
e terminando, névoa revelada) e ausência de instâncias residuais. Resultado: 401 verificações, 0 falhas.
