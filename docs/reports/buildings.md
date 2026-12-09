# Relatório — buildings

> Status: PRONTO (implementação completa; testes headless passando). Agente: `buildings`.

## Arquivos entregues
- `scripts/entities/BaseHub.gd` — Base Central (principal/expansão): slots, níveis, renda, pop, escudos/reparo, construção de expansão.
- `scripts/entities/BuildSlot.gd` — plataforma de construção (visual bloqueado/livre/ocupado).
- `scripts/entities/TurretSlot.gd` — soquete de torreta.
- `scripts/entities/Building.gd` — prédios (economia/produção/tecnologia), filas, tier 2, + helpers estáticos compartilhados.
- `scripts/entities/Turret.gd` — torreta (construção, tier 2, mira/tiro).
- `tests/buildings_basic.{gd,tscn}` — teste de integração headless (77 verificações).
- `tests/buildings_shots.{gd,tscn}` — captura de tela da base (precisa de renderização, NÃO usar `--headless`).

## O que foi feito
### BaseHub
- `setup_hub` conforme o stub. Principal usa `hub_def`; expansão usa `hub_def.expansion` (hp, slots por nível, renda, `max_level`, `upgrade_cost`/`upgrade_time`). Vida × `get_mod("hp","building")`; escudo/regen × `get_mod("shield","building")`; CET (`mechanic.id == "field_repair"`) → `regen_out_of_combat = Balance.CET_FIELD_REPAIR × max_hp`.
- Cria BuildSlots para o MÁXIMO de slots (6 principal / máx. de `expansion.slots`, normalmente 4) em anel de 13 m (principal) / 11 m (expansão), com abertura frontal de ±68° (faixa de saída/reunião). Os slots são ordenados por proximidade da frente, alternando direita/esquerda (nível 1 = 4 slots simétricos; nível 2 adiciona o 5º atrás à direita; nível 3 o 6º). 2 TurretSlots nos flancos dianteiros (±38°, 10 m principal / 9 m expansão). Pior caso: 13 + 4 = 17 m < 28 m (área livre); expansão 11 + 4 = 15 m < 22 m.
- O nó da base NÃO é rotacionado; apenas o `model` gira (`rotation.y = facing`); os slots já são posicionados com o `facing` aplicado.
- `unlocked = index < get_unlocked_slot_count()`; em construção (expansão) = 0 slots.
- Ponto de reunião padrão 18 m à frente (inicializado de forma preguiçosa no 1º tick ou em `ensure_rally()`, pois a posição só existe após o spawn). Bloqueio do pathfinder da pegada (`set_blocked_circle`) também no 1º tick; desbloqueado na morte.
- Melhoria de nível (`start_upgrade`, custo já pago pelo Commands): progresso ÷ `get_mod("build_speed","building")`; ao concluir: `level++`, desbloqueia slots, `recompute_income/pop_cap`, `EventBus.building_upgraded`, notificação local "Base melhorada para o nível N", Sfx `upgrade_complete` (só dono local).
- Expansão em construção: progresso com `expansion.build_time`, vida cresce junto; ao terminar → `game.on_building_completed(self)`, `site.set_hub(self)`, notificação "Nova base operacional".
- `get_next_level_info()`: `{"level","cost","time","slots","pop","desc"}`; `desc` em pt-BR lista benefícios (slots, pop, renda, +1 LP, texto `desc` dos dados do nível). `{}` no nível máximo. Expansão: renda do nível 2 = `expansion.income_levels[1]` se existir, senão renda ×1.5.
- `_on_death`: mata prédios e torretas dos slots, desbloqueia a pegada, `site.set_hub(null)`, recalcula renda/pop.

### Building
- `setup_building` (stats com mods `hp_building`/`shield_building`, visual, `invested` = custo efetivo, vincula `slot.building`, gira o nó para `hub.facing`). Construção ÷ `build_speed`; vida cresce 10%→100% durante a obra; `Models.set_construction_look` (atualizado a cada +2%); Sfx `build_start` (dono local).
- Renda por tier (`income` / `income_t2`), 0 em construção.
- Tier 2 (`start_upgrade`): pausa produção e pesquisa; ao concluir `tier=2`, `+hp_bonus`, `Models.set_visual_tier`, `EventBus.building_upgraded(self, 2)`, notificação + Sfx `upgrade_complete`.
- Fila de produção (`enqueue_unit`) e de pesquisa (`start_research`) — velocidade × `build_speed`. Ao concluir unidade: `game.spawn_unit(...)` no `get_spawn_point()` (borda do prédio voltada ao ponto de reunião; se o rally estiver "atrás" do prédio em relação à base, sai pelo lado de fora), `u.set_meta("pop", item.pop)`, `order_move` ao rally da base com dispersão determinística, `EventBus.unit_produced`, notificação "Unidade pronta: <nome>" + Sfx `unit_ready` (dono local). Se `spawn_unit` retornar null, o custo e a pop do item são devolvidos. Pesquisa concluída → `player.apply_upgrade(id, def)`, limpa `player.researching`, Sfx `research_complete` + notificação.
- Atordoado (`is_stunned`) não produz/pesquisa.
- `_on_death`: pop de TODOS os itens da fila é liberado; itens NÃO iniciados (índice ≥ 1) têm o custo devolvido (o item em andamento perde o custo, exceto se `meta "recycled"`, aí devolve tudo); `player.researching` limpo; desbloqueia pegada; libera o slot.
- Feedback: flash (`Models.flash`) ao receber dano (≤ 1 a cada 0.18 s) e fumaça (vida < 50%) / fogo (< 25%) com `CPUParticles3D` criados sob demanda (não existem em headless).

### Turret
- Construção/tier 2 como prédios (`def.upgrade`: `name`, `weapon`, `hp_bonus`, `cost`, `time`). Varredura de alvo a cada ~0.25–0.3 s (escalonada por `entity_id`) via `game.find_nearest_enemy(owner, pos, range, hits_air, hits_ground)`; alvo mantido enquanto válido e no alcance (respeita `min_range` e `CombatRules.can_weapon_hit`). Nó `Head` gira suavemente (5 rad/s), varre devagar quando ocioso e só atira alinhado; recuo visual. Dano = `weapon.damage × get_mod("damage","turret") × status damage`; cooldown × `get_mod("cooldown","turret")` ÷ status `attack_speed`; alcance × `get_mod("range","turret")`; vida × `hp_turret`. Dispara com `game.effects.fire(self, target, weapon, damage, muzzle)`.

### BuildSlot / TurretSlot
- `Models.create_slot_pad_visual(faction)`; desbloqueado e livre → anel + disco de brilho suave na cor do jogador (pulsa); bloqueado → pad escurecido (`material_overlay`) + cadeado holográfico flutuante com o nível exigido ("Nível 2"); ocupado → pad achatado (y ×0.25) e brilho oculto. Detecta mudança de ocupação sozinho em `_process` (não depende de quem seta `slot.building`). Decorações só fora de headless.

## API extra (pública)
- `BaseHub`: `get_turrets()`, `get_forward()`, `get_slot_local_pos(i)`, `get_turret_slot_local_pos(i)`, `get_slot_required_level(i)`, `get_slot_near(world_pos, max_dist)`, `ensure_rally()`, `set_rally_point(pos)`; constantes de layout (`FRONT_GAP`, `MAIN_RING`...).
- `Building`: `get_progress()`, `get_spawn_dir()`, `facing_yaw()`, `get_queue_count()`, `cancel_research_item(index)` (devolve o item; Commands reembolsa), helpers estáticos `is_local_owner(ent)`, `notify_local(ent, text, kind)`, `damage_fx_update(ent, size)`.
- `Turret`: `get_range()`.
- `BuildSlot`/`TurretSlot`: `refresh_visual()`, `set_highlight(bool)`, `get_required_level()` (só BuildSlot), `TurretSlot.unlocked`/`set_unlocked`.

## Premissas sobre outros módulos
- `Game.create_*` posiciona e gira (`rotation.y = hub.facing`) prédios e torretas; por isso o `model` de Building/Turret NÃO é girado de novo. Para o BaseHub o `Game` só posiciona; o `facing` é aplicado no modelo/slots por mim.
- O LP de subir a base principal é concedido pelo Game via `EventBus.building_upgraded` (`grant_hub_level_lp`) — BaseHub NÃO duplica. O som `build_complete` é tocado pelo `Game.on_building_completed` — não duplico.
- `instant=true` em `setup_*` NÃO chama `game.on_building_completed` (o `Game.create_*` já recalcula renda/pop).
- `PlayerState.get_mod/get_cost/refund/release_pop/recompute_*` conforme contrato; `GameDB.get_unit/get_upgrade`.

## Pedidos para outros módulos
- **core-game (Commands.recycle):** `Building._on_death` já devolve a fila (custo + pop) quando `meta "recycled"`; o `recycle` deve reembolsar apenas `invested × RECYCLE_REFUND` (sem somar a fila) para não duplicar.
- **core-game (Commands.cancel_train):** usa `Building.cancel_queue_item(index)` e reembolsa o dict retornado (`cost`, `pop`); para pesquisa existe `cancel_research_item(index)`.
- **core-game (Commands.upgrade_hub):** usar `hub.get_next_level_info()` (cost/time) e `hub.start_upgrade()`; `hub.can_upgrade()` já exclui "em construção/melhorando/nível máximo".
- **models-lib:** hoje `FallbackBuildings.gd` ainda devolve `Node3D` vazio (hub, prédios, torreta e pad ficam invisíveis; confirmado em captura). O nó `Head` da torreta é procurado com `find_child("Head")`.
- **world-nav:** `ExpansionSite.set_hub(null)` precisa tornar o local livre de novo (usado ao destruir a expansão).

## Problemas conhecidos / limitações
- Sem os visuais finais de `Models` não foi possível validar o enquadramento dos prédios sobre os pads (apenas brilho, cadeado e fumaça foram vistos em captura).
- `AutoMatch` não pôde ser executado (mapas de conteúdo ainda vazios); o teste usa um mapa sintético injetado em `GameDB._maps` quando `cratera_kepler` está vazio.
- Renda da expansão no nível 2 é uma extrapolação (×1.5) enquanto os dados não trouxerem `income_levels`.

## Como testei
- `bash tools/check.sh --no-import`: sem falhas nos meus arquivos.
- `godot --headless --path . --quit-after 3000 res://tests/buildings_basic.tscn` → "77 verificações, 0 falhas": layout/slots (6, 4 desbloqueados, dentro de 28 m, abertura frontal), rally, bloqueio no pathfinder, construção, renda, tier 2, produção + pop + `unit_produced`, cancelamento, pesquisa, nível 2 da base (5 slots, pop cap, +LP), torreta (alvo, tiros, alcance, tier 2), expansão (construção, slots, liberar site, morte), destruição da base (prédios/torretas morrem, pop da fila liberado). Usa `Commands.build/train` quando implementados; senão cai para `Game.create_building`/`enqueue_unit`.
- `godot --path . res://tests/buildings_shots.tscn -- --faction=cet --out=<png>` (com renderização) para ver brilho dos slots, cadeados e fumaça/fogo.
