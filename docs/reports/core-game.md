# Relatório — agente core-game

Arquivos meus: `scripts/core/Game.gd`, `scripts/core/PlayerState.gd`, `scripts/core/Commands.gd`,
`scenes/core/Game.tscn`, `tests/core_game_*`.

## O que foi construído

### `scenes/core/Game.tscn`
Árvore exatamente como no cabeçalho de `Game.gd`: `WorldEnvironment` (Environment embutido) e `Sun`
(DirectionalLight3D com sombras) → `Map` (MapBuilder) → `Entities/{Neutral,Buildings,Units}` → `Effects` →
`RTSCamera` (instância de `RTSCamera.tscn`) → `FogOfWar` → `Players` → `Powers` → `Mode` → `PlayerController` →
`HUD` (CanvasLayer, `process_mode = ALWAYS`, layer 5). Nó raiz com `process_physics_priority = -10`.
`Game._ready` também **cria** qualquer nó faltante (cena incompleta não derruba a partida).

### `Game.gd`
- `_ready`: `Game.current`, campos de sistema a partir dos nós, `Pathfinder`/`SpatialGrid`, `reset_default()` se
  `MatchConfig.players` vazio, `call_deferred("setup_match")`. `_exit_tree`: limpa `current`, `time_scale = 1`, `paused = false`.
- `setup_match()` na ordem do §4.2: mapa (cai para o 1º mapa válido se o id for inválido) → seed → `effects.setup` →
  `pathfinder.setup` → `map.build` → jogadores → locais de partida → bases principais → unidades iniciais →
  `CapturePoint`s (recursos sempre; controle só em "domination") → `ExpansionSite`s → `fog.setup(...)`
  (`fog_enabled and not spectator`; `fog.local_team` = equipe do local ou -1) → `powers.setup` → `mode.setup` →
  `AIDirector` por IA → `controller.setup(local)` → `hud.setup` → câmera (limites do mapa + foco na base local; espectador
  foca o centro) → `map.apply_environment` → música (menos `is_test`) → `match_started`.
- **Locais de partida**: `start_index` válido e livre é respeitado. Se os índices são o padrão sequencial (0..n-1) em
  partida por equipes (≥3 jogadores, ≥1 equipe com 2+), as equipes são redistribuídas por força bruta (aliados o mais
  próximos possível, inimigos o mais distantes) — dá "aliados vizinhos" no 2v2. Índice -1/ocupado: perto de aliados / longe
  de inimigos. Mais jogadores que locais: posição sintética num anel (com `push_warning`).
- **Resistência ("survival")**: depois dos jogadores configurados cria o `PlayerState` "Horda" (próximo id,
  `MatchConfig.survival_horde_faction`, senão facção que nenhum humano usa, senão "cx"; 1º comandante; `team = C.HORDE_TEAM`;
  `is_ai`; cor `Color(0.9,0.15,0.12)`), SEM base e SEM `AIDirector`. `defeat_player` nunca derrota a horda.
  `get_alive_teams()` **inclui** a equipe da horda (nunca é derrotada) — o ModeController deve tratar isso.
- **Jogador local**: `local_player_id` se `has_human()` e não espectador (senão o primeiro humano). Espectador/teste:
  `get_local_player()` = jogador 0, ninguém `is_local`.
- `_physics_process`: ordem do cabeçalho (cópia da lista; pula mortos; IA de jogador derrotado não ticka). Poda a cada 2 s
  referências liberadas sem passar por `die()`.
- **Registro**: além de `entities`, mantém índices (`_units_by_pid`, `_structs_by_pid`, `_hubs_by_pid`, pontos, locais,
  caixas). Os getters (`get_units`, `get_structures`, `get_hubs`, `get_capture_points`...) devolvem **cópias** (seguro
  iterar enquanto algo morre). `query_radius` usa `SpatialGrid.query_into` + confirmação exata (borda); `find_nearest_enemy`
  reutiliza um buffer interno (sem alocação) e respeita névoa (`fog.is_entity_visible_to_team`), `targetable`, ar/solo.
- `spawn_unit`: def da facção do dono, senão `GameDB.find_unit_any`; `nearest_free` para terrestres; aeronaves em
  `fly_height`; `temporary > 0` → `temporary_left` + meta `"temporary"`; `count_stat` → `units_built`.
  `create_base/create_building/create_turret`: `X.new()` → `setup_*` → posição ANTES do `add_child` (para o `_ready`
  enxergar a posição) → `register_entity` → recalcula renda/pop. O vínculo `slot.building`/`tslot.turret` é feito pelo
  `setup_*` (confirmado em Building/Turret) e repetido aqui de forma idempotente. A base NÃO é rotacionada pelo Game
  (o `BaseHub` aplica `facing` ao modelo e aos slots).
- `on_entity_damaged`: `damage_dealt` do atacante (só contra inimigos/neutros), `EventBus.entity_damaged`, alerta "Sua base
  está sob ataque!" / "Suas tropas estão sob ataque!" com cooldown `Balance.UNDER_ATTACK_ALERT_COOLDOWN` por jogador e por
  categoria (estrutura/unidade), `notify` + `minimap_ping` + som `alert_attack` (só para o jogador exibido).
- `on_entity_died`: unregister, perdas (exceto temporárias e recicladas), abates (+LP por valor via `add_kill_value`,
  `Unit.add_xp(value)` e `killer.on_kill(e)` — o `Unit.on_kill` só conta `kills`, XP é nosso), libera pop (`meta "pop"`),
  Reciclagem VS (`VS_RECYCLE`, `count_as_gathered=false`, texto flutuante), `effects.death_effect`, "Estrutura perdida: <nome>",
  tremor de câmera ao perder base, `EventBus.entity_died`, recalcula renda/pop.
- `on_building_completed`: `buildings_built` (exceto a base principal inicial), renda/pop, som `build_complete` (dono local),
  `EventBus.building_completed`. **LP por nível de base**: o Game escuta `EventBus.building_upgraded` e dá
  `Balance.LP_HUB_LEVEL_BONUS` ao subir a base PRINCIPAL ao nível 2 e 3 (BaseHub confirmou que não duplica). Também recalcula
  renda/pop em qualquer melhoria. Desligável com `game.grant_hub_level_lp = false`.
- `defeat_player`: `alive=false`, destrói (com efeitos) unidades/prédios/torretas do jogador; pontos de captura dele voltam a
  ser neutros (`owner_id = -1`) em vez de destruídos; `EventBus.player_defeated`; "<nome> foi derrotado" para todos.
- `end_match`: formato de `stats` exato do doc do Game; `Engine.time_scale = 1`; `EventBus.match_ended` + `match_over`;
  som `victory`/`defeat` (não em teste). Se o HUD **não** estiver conectado a `match_ended`, o Game chama
  `hud.show_end_screen(won, team, stats)` (fora de `is_test`).
- `set_game_speed`: `Engine.time_scale` limitado a 0.5..3 (aplica `MatchConfig.game_speed` no início, exceto `is_test`).

### `PlayerState.gd`
Tudo conforme o stub: `setup` (recursos `Balance.START_RES`, LP inicial, passivo do comandante em `mods`: multiplicativo,
`armor_add*` aditivo), `can_afford/afford_reason` ("Suprimentos insuficientes", "Energia insuficiente", "População máxima
atingida"), `spend/refund/add_resources/release_pop`, `get_cost` (inteiros arredondados; `cost_all × cost_<classe>`),
`get_mod` (multiplicativo `<stat>_all × <stat>_<classe>`; **`armor_add` é aditivo e vale 0.0 se ausente**),
`get_tech_level` (base principal viva → senão maior nível entre bases prontas → 0), `apply_upgrade` (mult/add; notifica
"Pesquisa concluída: ..." e toca `research_complete` para o local), `recompute_income` (bases prontas + prédios prontos +
pontos capturados, × `income_sup_all`/`income_ene_all` × `income_mult`), `recompute_pop_cap` (soma de
`hub.get_pop_contribution()`, teto `POP_HARD_CAP`; horda = teto), LP (`add_leader_points` notifica "Ponto de Líder obtido!";
`add_kill_value`; +1 a cada `LP_TIME_INTERVAL`), `tick` (renda × delta; conta `*_gathered`).

### `Commands.gd`
Validação completa com motivos em pt-BR: partida encerrada, jogador morto/inválido, dono, base/slot/prédio em construção,
"Slot bloqueado — suba o nível da base", "Slot ocupado", "Requer base nível N" (via `get_tech_level()`), "Requer prédio tier N",
"Limite deste prédio atingido", "Fila cheia", "Fila de pesquisa cheia", "Já pesquisado", "Pesquisa em andamento",
"Inimigos próximos impedem a construção" (expansão), "Envie uma unidade ao local primeiro", etc.
`build`, `train` (gasta, reserva pop, `enqueue_unit`), `cancel_train`, `upgrade_building`, `upgrade_hub`, `research`,
`build_turret`, `upgrade_turret`, `build_expansion`, `recycle` (`RECYCLE_REFUND × invested`, meta `"recycled"`, nunca base),
`set_rally`, ordens de unidade (`move` em formação, `attack`, `stop`, `hold`, `capture`, `ability`), `unlock_power`, `use_power`.
Formação do `move`: fileiras perpendiculares à direção, espaçamento = 2 × maior raio + 0.8 (mín. 2.6), frente = unidades
mais avançadas, aeronaves em grupo separado, destinos limitados ao mapa e ajustados com `pathfinder.nearest_free`.
Para o jogador local: marcador de ordem (`effects.order_marker`) + sons `move_ack`/`attack_ack`.

## API extra (pública)
- `Game`: `world_env`, `sun`, `players_node`, `is_setup_done`, `grant_hub_level_lp`, `_scratch` (interno).
- `Commands.cancel_research(game, pid, building, index)` (reembolso total; usa `Building.cancel_research_item`).
- `Commands.EXPANSION_ENEMY_CLEARANCE = 15.0`.

## Premissas sobre outros módulos
- `BaseHub.setup_hub` aplica `facing` (modelo/slots) e faz `site.set_hub`; `ensure_rally()` existe (usado para ancorar as
  unidades iniciais). `Building.setup_building`/`Turret.setup_turret` ligam `slot.building`/`tslot.turret` e gravam `invested`
  com o custo efetivo pago (o Commands só preenche `invested` se vier zerado; em upgrades só soma se a entidade não somou).
- `Unit.add_xp` / `Unit.on_kill`: o Game chama os dois (XP é concedido pelo Game).
- `Building`/`Turret`/`BaseHub` tocam `build_start`/`upgrade_complete` e notificam o dono local; o Game só toca
  `build_complete` e `alert_attack`.
- `FogOfWar.is_entity_visible_to_team` / `is_visible_to_team` / `enabled`; `Effects.floating_text/order_marker/death_effect`.
- `ModeController` decide vitória/derrota e chama `defeat_player`/`end_match`.

## Pedidos para outros módulos
- (ver "Problemas conhecidos" — nada bloqueante até o momento)

## Problemas conhecidos / pendências
- A cena `Game.tscn` foi escrita à mão (formato texto) e carrega sem erros; o `uid` dos scripts não é referenciado.
- Ainda dependo de módulos que podem estar parciais (AIDirector, ModeController, FogOfWar, PowersSystem, PlayerController,
  HUD): os testes do Game cobrem apenas o que existe. Revalidar com `tools/automatch.sh` quando todos estiverem prontos.

## Como testei
- `tests/core_game_logic.tscn` — PlayerState (economia, custos, mods, melhorias, LP, renda/pop), registro/consultas do Game,
  mortes (pop, perdas, abates, temporárias), alertas com cooldown, `defeat_player`/`end_match` (formato de stats),
  velocidade de jogo e validações de `Commands` (reasons). Roda sem a cena do jogo.
- `tests/core_game_smoke.tscn` — instancia `Game.tscn`: 1v1 IA×IA (espectador), 2v2 Dominação (aliados vizinhos),
  Resistência (horda) e humano local (formação de movimento, hold/stop/attack/capture/ability, expansão). Injeta mapas de
  teste em `GameDB._maps` somente se o mapa real não existir / tiver locais insuficientes.
- `bash tools/check.sh --no-import` para compilação.

Comandos: `godot --headless --path . --quit-after 600 res://tests/core_game_logic.tscn` e
`godot --headless --path . --quit-after 4000 res://tests/core_game_smoke.tscn`.

## Revalidação (retomada)
- `bash tools/check.sh`: nenhuma falha nos meus arquivos. Único erro de compilação: `tests/input_probe.gd`
  (`Input.get_mouse_position` inexistente — arquivo de outro agente). `GameDB: mapa inválido ou ausente: map_campo_treino.gd`
  vem do módulo de conteúdo (mapa do tutorial ainda incompleto).
- Testes: `core_game_logic` (132 verificações, 0 falhas), `core_game_smoke` (155, 0 falhas), `core_game_stress` (0 falhas;
  ~16 ms/frame com ~157 entidades, pico de 133 ms só no primeiro frame de física).
- `tools/automatch.sh --players=cet,cx`: roda sem erros, mas `AIDirector`, `ModeController`, `FogOfWar`, `PowersSystem`,
  `PlayerController` e `HUD` ainda são stubs — a partida termina em "timeout" (sem IA/decisão de vitória). Reexecutar na
  fase de integração.
