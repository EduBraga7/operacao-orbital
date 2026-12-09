# Operação Orbital — Arquitetura Técnica (CONTRATO)

> Documento-contrato para todos os desenvolvedores/agentes. Os **stubs** em `scripts/` definem as APIs públicas;
> este documento define comportamento, esquemas de dados e regras. **Não altere assinaturas públicas de arquivos
> que não são seus.** Precisa de algo novo de outro módulo? Implemente do seu lado com o que existe, ou registre o
> pedido no seu relatório `docs/reports/<agente>.md`.

## 1. Visão geral

RTS tático sci-fi em **Godot 4.7.2 (GDScript)**, inspirado no gênero de RTS de console (bases com slots fixos,
pedra-papel-tesoura, Poderes de Líder) — **conteúdo 100% original** (nomes, facções, personagens, arte).
Três facções jogáveis: **CET** (Comando Expedicionário Terrestre), **CX** (Coletivo Xenotécnico),
**VS** (Vanguarda Sintética). Modos: Aniquilação, Dominação, Resistência (ondas), Tutorial. Até 4 jogadores
(1v1, 2v2, todos contra todos) contra IA em 4 dificuldades. Toda a UI em **português do Brasil**.

## 2. Ambiente e regras de código

- Godot: `C:/Users/du-xb/Documents/Godot/Godot_v4.7.2-stable_win64_console.exe` (Git Bash: `/c/Users/du-xb/...`).
- Blender 5.2: `C:/Program Files/Blender Foundation/Blender 5.2/blender.exe` (use em modo `--background`; **não** use o
  Blender aberto via MCP para geração em lote).
- Ferramentas:
  - `bash tools/check.sh` → reimporta (atualiza cache de `class_name` e assets) + compila **todos** os scripts + valida dados.
    Rode após criar/alterar scripts. `--no-import` pula o import (mais rápido, mas classes NOVAS exigem import).
  - `bash tools/automatch.sh --players=cet,cx --diff=normal --map=cratera_kepler --max-time=1500` → partida IA×IA headless.
  - `godot --headless --path . --quit-after 300 res://tests/GlbProbe.tscn -- --glb=res://assets/models/...glb` → inspeciona GLB.
  - Processos Godot headless que travarem: `powershell "Get-CimInstance Win32_Process -Filter \"Name like 'Godot%'\" | ? { \$_.CommandLine -match '--headless' } | % { Stop-Process -Id \$_.ProcessId -Force }"`.
- **GDScript estrito**:
  - Avisos de inferência viram ERRO: **nunca** use `:=` quando o lado direito é `Variant` (acesso a Dictionary/Array não
    tipado, `.get()`, funções que retornam Variant). Escreva `var x: float = d.get("k", 0.0)` ou `var x = d["k"]`.
  - Tipagem estática sempre que possível; indentação com **TAB**; `snake_case` para funções/variáveis.
  - Autoloads (`GameDB`, `MatchConfig`, `EventBus`, `Models`, `Sfx`, `Settings`) **não** têm `class_name`.
  - Nada de `_physics_process` em entidades: o `Game` dirige a simulação (`tick`). Visual pode usar `_process`.
  - Tudo deve rodar **headless** sem erros (testes automáticos). Não dependa de renderização para lógica.
  - Use `is_instance_valid(x)` e `x.alive` antes de usar referências a entidades guardadas.
  - Sem `print` ruidoso em produção (use `print` só em testes ou atrás de uma flag de debug).
- Textos de UI em pt-BR com acentos (arquivos UTF-8).

## 3. Estrutura de pastas e dono de cada arquivo

| Agente | Arquivos (exclusivos) |
|---|---|
| arquiteto (pronto) | `scripts/core/C.gd`, `scripts/entities/Entity.gd`, `scripts/systems/CombatRules.gd`, `scripts/autoload/{GameDB,MatchConfig,EventBus}.gd`, `scripts/data/modes.gd`, `tests/*` (exceto os criados por outros), `tools/check.sh`, `tools/automatch.sh`, `tools/blender/common.py`, `project.godot` |
| core-game | `scripts/core/{Game,PlayerState,Commands}.gd`, `scenes/core/Game.tscn` |
| modes | `scripts/core/ModeController.gd` (+ `scripts/core/mode_*.gd`) — vitória/derrota, Dominação, Resistência, Tutorial, caixas |
| world-nav | `scripts/core/MapBuilder.gd`, `scripts/systems/{Pathfinder,SpatialGrid}.gd`, `scripts/entities/{CapturePoint,SupplyCrate,ExpansionSite}.gd`, `assets/materials/terrain.gdshader` (+ outros shaders de terreno) |
| buildings | `scripts/entities/{BaseHub,BuildSlot,TurretSlot,Building,Turret}.gd` |
| units | `scripts/entities/Unit.gd` (+ `scripts/entities/UnitAbilities.gd` se quiser separar) |
| effects | `scripts/systems/Effects.gd` (+ `assets/materials/fx_*.gdshader`) |
| content | `scripts/data/balance.gd`, `scripts/data/factions/*.gd`, `scripts/data/maps/*.gd`, `docs/GDD.md` |
| ui-hud | `scripts/ui/HUD.gd` (+ `scripts/ui/hud_*.gd`, incl. a lógica das opções do menu contextual), `scripts/ui/UITheme.gd` |
| ui-world | `scripts/ui/{RadialMenu,WorldOverlay}.gd`, `scenes/ui/RadialMenu.tscn` (+ `scripts/ui/world_*.gd`) |
| ui-menus | `scripts/core/Main.gd`, `scenes/core/Main.tscn`, `scripts/ui/menu_*.gd` (menu principal, escaramuça, codex, configurações, créditos) |
| input | `scripts/core/{PlayerController,RTSCamera}.gd`, `scenes/core/RTSCamera.tscn` |
| fog-minimap | `scripts/systems/FogOfWar.gd`, `scripts/ui/Minimap.gd` |
| ai | `scripts/ai/AIDirector.gd` (+ `scripts/ai/ai_*.gd`) |
| powers | `scripts/systems/PowersSystem.gd` |
| models-lib | `scripts/autoload/Models.gd`, `scripts/visual/*`, `tools/blender/build_props.py`, `assets/models/props/*` |
| art-cet / art-cx / art-vs | `tools/blender/build_<f>.py`, `assets/models/<f>/*` |
| audio | `scripts/autoload/{Sfx,Settings}.gd`, `tools/audio/*`, `assets/audio/*` |

Cada agente escreve um relatório em `docs/reports/<agente>.md` (o que fez, APIs extras, pendências, como testou).

## 4. Arquitetura de execução

### 4.1 Cenas
- `res://scenes/core/Main.tscn` — menu principal (ponto de entrada). Inicia partida preenchendo `MatchConfig` e
  `get_tree().change_scene_to_file("res://scenes/core/Game.tscn")`.
- `res://scenes/core/Game.tscn` — partida (árvore em `Game.gd`). Voltar ao menu: `change_scene_to_file(Main.tscn)`.
- `res://tests/AutoMatch.tscn` — instancia `Game.tscn` como filho com `MatchConfig.is_test = true`.

### 4.2 Game (orquestrador)
- `Game.current` (static) aponta para a partida ativa (definido em `_ready`, limpo em `_exit_tree`).
- `setup_match()` ordem: `map_def` → `rng.seed` → `pathfinder.setup(size)` + `spatial` → `map.build()` →
  jogadores (`PlayerState.setup`) → bases iniciais (`create_base(..., is_main=true)` em `start_sites[start_index]`,
  `facing` = direção ao centro do mapa) → unidades iniciais (`faction.start_units`, perto do ponto de reunião) →
  `CapturePoint`s (`map.resource_nodes` sempre; `map.control_points` apenas no modo "domination") → `ExpansionSite`s → `fog.setup` → `powers.setup` → `mode.setup`
  → `AIDirector` para cada IA → `controller.setup(local)` → `hud.setup` → câmera na base local → `Sfx.play_music("battle")`
  (exceto `is_test`) → `match_started`.
- Frame de física (prioridade -10): ver comentário no topo de `Game.gd`.
- Pausa: `get_tree().paused`; HUD/menus com `process_mode = ALWAYS`. Velocidade: `Engine.time_scale`.
- `is_test`/`spectator`: sem jogador humano; `get_local_player()` retorna o jogador 0 (para HUD) mas o
  `PlayerController` não emite ordens; névoa não é desenhada (`fog.local_team = -1` → tudo visível).

### 4.3 Ciclo de vida de entidades
1. `X.new()` → `setup_*(game, pid, ...)` (chama `init_entity`, cria `model` via `Models`, define stats) →
   `parent.add_child(x)` → posicionar → `game.register_entity(x)`.
2. `game.register_entity` atribui `entity_id`, insere em `entities` e na `SpatialGrid`, emite `EventBus.entity_spawned`.
3. Todo frame: `x.tick(delta)` (subclasses chamam `super.tick(delta)`).
4. Morte: `Entity.die()` → `game.on_entity_died()` (unregister, stats, LP, pop, efeitos, eventos) → `_on_death()` → `queue_free()`.
- Pais: unidades em `game.units_root`, estruturas em `game.buildings_root`, neutros em `game.neutral_root`.
- Entidades ficam no chão (`y = 0`); aeronaves em `y = fly_height`.

### 4.4 Consultas e combate
- `game.query_radius(pos, r)` (grade espacial, distância 2D até a borda). `game.find_nearest_enemy(pid, pos, dist, hits_air, hits_ground)`
  respeita névoa da equipe de `pid` (inimigos não visíveis não são alvos automáticos; ordens explícitas de ataque a
  estruturas lembradas são permitidas).
- Dano: atacante calcula `damage = weapon.damage * attacker.get_damage_mult()` → `game.effects.fire(...)` →
  no impacto `CombatRules.apply_hit(...)` → `Entity.take_damage()` aplica pedra-papel-tesoura (`CombatRules.rps_mult`),
  status `damage_taken`, armadura, escudo, morte.
- Status genéricos (`Entity.apply_status`): `mult` (damage, attack_speed, speed, damage_taken, range), `stun`, `dot`, `hot`.
  `attack_speed` divide o cooldown da arma; `speed` multiplica a velocidade.

### 4.5 Comandos
Toda ação de jogo passa por `Commands.*` (humano e IA). Retorno `{"ok", "reason"}` com motivo em pt-BR.

### 4.6 Eventos
`EventBus` (ver arquivo) — HUD, áudio, IA e modo escutam. Notificações ao jogador: `game.notify(pid, texto, kind, pos)`.

## 5. Regras de jogo

- **Recursos**: Suprimentos (S) e Energia (E). Renda passiva por segundo: base (por nível) + prédios econômicos
  (`supply`, `power`, tier 2 rende mais) + pontos de recurso capturados + caixas no mapa (instantâneo).
- **População**: reservada ao enfileirar; liberada ao morrer/cancelar. Limite = `hub.levels[nível].pop` da base principal
  + `Balance.POP_PER_EXPANSION` por expansão pronta (teto `Balance.POP_HARD_CAP`).
- **Base**: slots fixos (nível 1: 4, nível 2: 5, nível 3: 6) + 2 slots de torreta. Subir de nível custa e leva tempo,
  aumenta pop e renda, +1 LP. Expansões: bases menores em locais fixos (máx. nível 2).
- **Prédios**: construção com tempo; tier 2 por melhoria (libera unidades T2 e aumenta renda dos econômicos).
  Reciclar devolve 50%. Destruir a base destrói seus prédios.
- **Unidades**: tier exigido do prédio (`unit.tier`), às vezes nível da base (`unit.hub_level`).
  Veterania por XP (valor abatido): até 3 divisas (+10% dano/vida por nível).
- **Pedra-papel-tesoura**: Infantaria 1.5× vs Aeronaves, 0.7× vs Veículos; Veículos 1.5× vs Infantaria, 0.7× vs Aeronaves;
  Aeronaves 1.5× vs Veículos, 0.7× vs Infantaria; Veículos 1.25× vs Estruturas. Unidades anti-tanque usam `bonus_vs`.
- **Captura**: só unidades com `can_capture` (infantaria). Pontos de recurso dão renda; pontos de controle pontuam (Dominação).
- **Poderes de Líder**: o comandante escolhido define 4 poderes (ordem = tier 1, 2, 3, supremo). Desbloqueio com LP
  (`lp_cost`), uso com custo + recarga. LP: inicial `Balance.LP_START`, +1 a cada `LP_TIME_INTERVAL` s, +1 por
  `LP_PER_KILL_VALUE` de valor abatido, +1 ao subir a base principal ao nível 2 e 3.
- **Mecânicas de facção**:
  - CET "Reparo de Campo": veículos e estruturas regeneram `Balance.CET_FIELD_REPAIR × max_hp`/s após 6 s sem dano
    (`regen_out_of_combat`). Engenheiros reparam.
  - CX "Escudos Regenerativos": unidades/estruturas têm `shield` + `shield_regen` (dados); escudo absorve antes da vida.
  - VS "Rede Sináptica": +`VS_SYNERGY_PER_ALLY` de dano por aliado VS a até `VS_SYNERGY_RADIUS` m (máx. `VS_SYNERGY_MAX`);
    "Reciclagem": `VS_RECYCLE` do custo volta quando uma unidade VS morre.
- **Vitória**: ver `ModeController.gd`.

## 6. Esquemas de dados (scripts/data)

Todos os scripts de dados: `extends RefCounted` + `static func data() -> Dictionary` (modos: `-> Array`).
Custos `{"sup": int, "ene": int}`. Tempos em segundos. Distâncias em metros. Velocidades em m/s.

### 6.1 Facção (`faction_<id>.gd`)
```gdscript
{
  "id": "cet", "name": "Comando Expedicionário Terrestre", "short": "CET",
  "desc": "...", "lore": "...", "style": "militar",
  "mechanic": {"id": "field_repair", "name": "Reparo de Campo", "desc": "..."},   # ids: field_repair | shields | synergy
  "colors": {"primary": Color(...), "secondary": Color(...), "glow": Color(...)},  # paleta para UI/fallbacks
  "start_units": ["cet_riflemen", "cet_riflemen", "cet_falcon"],
  "hub": { ... 6.2 ... },
  "buildings": { "supply": {...}, "power": {...}, "barracks": {...}, "garage": {...}, "hangar": {...}, "armory": {...} },
  "units": { "<unit_id>": {...}, ... },
  "turrets": { "turret": {...} },
  "upgrades": { "<upgrade_id>": {...} },
  "commanders": { "<commander_id>": {...}, ... },     # exatamente 2 por facção
  "powers": { "<power_id>": {...}, ... },             # 8 por facção (4 por comandante)
}
```

### 6.2 Base (`hub`)
```gdscript
{
  "name": "Base Central", "hp": 4000, "shield": 0, "shield_regen": 0, "vision": 32, "radius": 7.0, "model": "cet_hub",
  "levels": [
    {"level": 1, "slots": 4, "pop": 40, "income": {"sup": 8, "ene": 3}},
    {"level": 2, "slots": 5, "pop": 60, "income": {"sup": 10, "ene": 5}, "cost": {"sup": 350, "ene": 150}, "time": 45},
    {"level": 3, "slots": 6, "pop": 80, "income": {"sup": 12, "ene": 7}, "cost": {"sup": 600, "ene": 300}, "time": 60},
  ],
  "expansion": {"cost": {"sup": 700, "ene": 0}, "build_time": 50, "hp": 2500, "max_level": 2,
                "slots": [3, 4], "income": {"sup": 5, "ene": 2}, "upgrade_cost": {"sup": 400, "ene": 150}, "upgrade_time": 40},
  "turret_slots": 2,
}
```

### 6.3 Prédio (`buildings.<id>`) — ids fixos: supply, power, barracks, garage, hangar, armory
```gdscript
{
  "id": "barracks", "name": "Quartel", "full_name": "Quartel de Infantaria", "desc": "...",
  "role": "production",            # "economy" | "production" | "tech"
  "cost": {"sup": 150, "ene": 0}, "build_time": 20, "hp": 1400, "shield": 0, "radius": 3.8, "vision": 20,
  "hub_level": 1,                  # nível mínimo da base
  "max_per_player": 0,             # 0 = ilimitado
  "income": {"sup": 0, "ene": 0}, "income_t2": {"sup": 0, "ene": 0},
  "produces": ["cet_riflemen", "cet_engineers", "cet_rocketeers"],
  "research": [],                  # ids de upgrades (normalmente só no armory)
  "upgrade": {"cost": {"sup": 200, "ene": 100}, "time": 30, "desc": "Libera Lança-Mísseis", "hp_bonus": 400},
  "model": "cet_barracks",
}
```

### 6.4 Unidade (`units.<id>`)
```gdscript
{
  "id": "cet_riflemen", "name": "Esquadrão Fuzileiros", "short": "Fuzileiros", "desc": "...",
  "class": "infantry",             # infantry | vehicle | aircraft
  "role": "linha",                 # texto livre p/ UI ("anti-tanque", "suporte", "artilharia"...)
  "building": "barracks", "tier": 1, "hub_level": 1,
  "cost": {"sup": 100, "ene": 0}, "pop": 3, "build_time": 6.0,
  "hp": 320, "shield": 0, "shield_regen": 0, "armor": 0.0,
  "speed": 6.5, "turn_rate": 8.0, "radius": 1.6, "height": 1.9, "vision": 24,
  "squad_size": 4,                 # >1 só para infantaria
  "fly_height": 0.0,               # aeronaves: 7..11
  "can_capture": true,
  "temporary": 0.0,                # >0: unidade invocada que expira (drones)
  "weapon": { ... 6.5 ... },
  "ability": { ... 6.6 ... },      # opcional ({} = sem habilidade)
  "counters": "Forte contra aeronaves. Fraco contra veículos.",
  "model": "cet_riflemen", "model_scale": 1.0,
}
```

### 6.5 Arma (`weapon`)
```gdscript
{
  "damage": 14.0, "range": 14.0, "cooldown": 1.0,
  "projectile": "bullet",          # bullet | laser | beam | flame | melee | plasma | rocket | missile | shell | artillery
  "proj_speed": 45.0,              # projéteis
  "splash": 0.0,                   # raio de dano em área
  "hits_air": true, "hits_ground": true,
  "min_range": 0.0,                # artilharia
  "bonus_vs": {"vehicle": 1.6},    # multiplicador extra por classe do alvo (infantry/vehicle/aircraft/building)
  "ignore_shield": false, "stun": 0.0, "dot": {}, "slow": {},
}
```

### 6.6 Habilidades de unidade (`ability`) — tipos (implementados em `Unit`)
Campos comuns: `id`, `name`, `desc`, `type`, `cooldown`, `target` ("point" | "enemy" | "self"), `range`.

| type | target | parâmetros | efeito |
|---|---|---|---|
| `aoe_damage` | point (ou self se range 0) | damage, radius, delay(0.6) | projétil em arco (`effects.launch` "grenade") → `CombatRules.damage_area` |
| `single_shot` | enemy | damage, ignore_shield, ignore_armor, stun | disparo pesado único (`effects.launch` "shell"/"rocket") |
| `dot_cone` | point/enemy | dps, duration, range, angle(50) | cone de fogo/ácido à frente por `duration` s |
| `salvo` | point/enemy | count, damage, radius, duration | `count` projéteis espalhados no raio ao longo de `duration` |
| `self_buff` | self | mult{damage, attack_speed, speed, damage_taken}, duration | status em si mesmo |
| `emp_pulse` | point (range>0) ou self | radius, stun, affects["vehicle","aircraft"], shield_drain | atordoa e drena escudos |
| `aura_buff` | self | radius, mult, duration | status em aliados próximos (inclui si) |
| `heal_pulse` | self | radius, heal, shield, affects["vehicle","building",...] | cura vida/escudo de aliados no raio |
| `blink` | point | distance | teleporta (terrestre: célula livre mais próxima) |
| `deploy_mode` | self | range_mult, damage_mult | alterna modo cerco: imóvel, alcance/dano maiores |
| `spawn_drones` | self | unit_id, count, duration | invoca unidades temporárias aliadas |
| `beam_channel` | enemy | dps, duration | feixe contínuo no alvo (canaliza; para se o alvo sair de alcance×1.2) |

A IA usa habilidades automaticamente; o humano usa `R` (com mira para "point"/"enemy").

### 6.7 Torreta (`turrets.turret`)
```gdscript
{"id": "turret", "name": "Torreta Sentinela", "cost": {"sup": 150, "ene": 0}, "build_time": 15, "hp": 1200,
 "shield": 0, "radius": 1.8, "vision": 28, "weapon": {...},
 "upgrade": {"name": "Torreta Sentinela II", "cost": {"sup": 150, "ene": 75}, "time": 20, "hp_bonus": 600, "weapon": {...}},
 "model": "cet_turret"}
```

### 6.8 Melhoria (`upgrades.<id>`, pesquisadas no `armory`)
```gdscript
{"id": "cet_up_inf_armor", "name": "Blindagem Composta", "desc": "+20% de vida para infantaria",
 "cost": {"sup": 200, "ene": 150}, "time": 40, "tier": 1,
 "effects": [{"stat": "hp", "class": "infantry", "mult": 1.2}]}
```
stats: `hp`, `damage`, `speed`, `range`, `vision`, `cooldown` (mult < 1 = mais rápido), `shield`, `armor_add` (usa
"add"), `build_speed`, `income_sup`, `income_ene`, `cost`. classes: infantry, vehicle, aircraft, building, turret, all.
Chave em `PlayerState.mods` = `"<stat>_<classe>"`.

### 6.9 Comandante (`commanders.<id>`)
```gdscript
{"id": "cet_duarte", "name": "Marechal Helena Duarte", "title": "Logística Orbital", "desc": "...",
 "passive": {"desc": "Construções 20% mais rápidas", "mods": {"build_speed_all": 1.2}},
 "powers": ["cet_recon", "cet_droppods", "cet_nanorepair", "cet_sat_beam"]}
```

### 6.10 Poder de Líder (`powers.<id>`)
```gdscript
{"id": "cet_recon", "name": "Reconhecimento Orbital", "desc": "...", "tier": 1, "lp_cost": 1,
 "requires": {"hub_level": 1}, "cost": {"sup": 0, "ene": 75}, "cooldown": 45, "target": "point",   # "point" | "none"
 "radius": 25,                                     # prévia da área na mira
 "effect": {"type": "reveal", "radius": 25, "duration": 15}}
```
Tipos de efeito (PowersSystem):

| type | parâmetros |
|---|---|
| `reveal` | radius, duration |
| `strike` | damage, radius, delay, count(1), spread, interval, pattern ("random" \| "line"), length (line), visual ("orbital" \| "missile" \| "bomb" \| "plasma" \| "drone"), stun |
| `beam` | dps, radius, duration, speed (m/s), controllable (bool) |
| `heal_zone` | radius, duration, hps, shield_hps, affects_buildings |
| `buff_zone` | radius, duration, mult{...}, affects ("allies" \| "enemies"), global (bool: todas as unidades próprias) |
| `stun_zone` | radius, stun, damage, affects (classes) |
| `dot_zone` | radius, duration, dps |
| `spawn` | units [{"id", "count"}], pods (bool), impact_damage, impact_radius, temporary (s; 0 = permanente) |
| `teleport` | radius (unidades selecionadas/exército vão ao alvo), max_units |

### 6.11 Mapa (`maps/map_<id>.gd`)
```gdscript
{
  "id": "cratera_kepler", "name": "Cratera Kepler", "desc": "...", "biome": "desert",  # desert|ice|volcanic|jungle|lunar
  "size": Vector2(240, 240), "max_players": 2, "recommended": "1v1",
  "start_sites": [{"pos": Vector2(-85, 70)}, {"pos": Vector2(85, -70)}],   # área livre de raio 28 m em volta!
  "expansion_sites": [{"pos": Vector2(...)}],                               # área livre de raio 22 m
  "resource_nodes": [{"pos": Vector2(...), "type": "supply"}, {"pos": ..., "type": "energy"}],
  "control_points": [{"pos": Vector2(0, 0), "name": "Alfa"}],               # Dominação (3 a 5)
  "crate_spawns": [Vector2(...), ...],
  "wave_spawns": [Vector2(...), ...],                                       # Resistência (bordas)
  "obstacles": [{"type": "rock_large", "pos": Vector2(...), "radius": 6.0},
                {"type": "cliff", "pos": Vector2(...), "size": Vector2(30, 8), "rot": 0.5}],
  "decor_density": 1.0, "seed": 1234,
}
```
Posições são XZ (Vector2.x = X, Vector2.y = Z), mapa centrado na origem. Mapas simétricos (justiça).

## 7. Controles
| Ação | Entrada |
|---|---|
| Selecionar / adicionar | Clique esq. ou arrastar / Shift |
| Mesmo tipo na tela | Duplo clique ou Ctrl+clique |
| Todo o exército | Ctrl+A |
| Mover / atacar / capturar | Clique dir. |
| Ataque em marcha | F + clique esq. ou Ctrl + clique dir. |
| Parar / Manter posição | X / H |
| Habilidade da unidade | R (mira com clique se necessário) |
| Grupos de controle | Ctrl+1..9 salvar, 1..9 selecionar (2× centraliza) |
| Poderes de Líder | F1..F4 ou clique no painel |
| Câmera | WASD/setas, bordas, botão do meio arrastando, roda = zoom, Q/E girar |
| Base principal / último alerta | Home ou Backspace / Espaço |
| Pausa / menu | P / Esc |
| Menu da base | Clique esq. na base/slot/prédio (menu radial) |
| Ponto de reunião | Base selecionada + clique dir. |

## 8. Arte (Blender → Godot)
- Biblioteca `tools/blender/common.py` (paletas, materiais, primitivas chanfradas, `build()` exporta GLB).
  Exemplo: `tools/blender/_selftest.py`. Rodar: `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python tools/blender/build_cet.py`.
- Saída: `assets/models/<cet|cx|vs|props>/<model_id>.glb`. Depois: `bash tools/check.sh` (import).
- Convenções: frente = **-Y no Blender** (= +Z no Godot); origem no chão; metros; materiais `TeamPaint`/`TeamGlow`
  recebem a cor do jogador; nós `Turret` (veículos), `Head` (torretas), `T2_*`/`T3_*` (peças de upgrade/nível).
- Tamanhos: infantaria 1.8 m (um soldado por GLB); veículo leve ~3.5 m; pesado 5.5–7 m; aeronave 5–9 m de envergadura;
  prédio cabe em plataforma de **8 m** de diâmetro (~6.5 m de pegada, 4–9 m de altura); base ~14 m de diâmetro;
  torreta ~3 m. Estética "stylized hard-surface PBR": chanfros, placas, frisos emissivos, silhuetas legíveis de cima.
- `model_id`s: unidades = id da unidade; prédios = `<f>_<building_id>` (ex.: `cet_barracks`); base `<f>_hub`
  (com `T2_*`, `T3_*`); torreta `<f>_turret`; plataforma de slot `<f>_pad`. Props: `rock_small_a`, `rock_small_b`,
  `rock_large_a`, `rock_large_b`, `cliff_a`, `crystal_a`, `crystal_b`, `wreck_a`, `wreck_b`, `plant_a`, `plant_b`,
  `spire_a`, `debris_a`, `supply_crate`, `capture_supply`, `capture_energy`, `capture_control`, `expansion_pad`.
- Animação por convenção de nome (aplicada pelo `Models`): nós `Spin_*` giram continuamente em torno do eixo vertical
  local (radares, rotores, anéis); nós `Bob_*` flutuam suavemente para cima/baixo (cristais, núcleos). Infantaria/veículos
  são animados proceduralmente pela `Unit` (balanço ao andar, torre `Turret` mira, recuo).
- `Models` sempre tem fallback procedural se o GLB faltar.

## 9. Áudio
Nomes de sons: ver `scripts/autoload/Sfx.gd`. Arquivos gerados por `tools/audio/generate_audio.py` (síntese em Python
puro, WAV 44.1 kHz/16-bit mono para SFX; música em loop). `Sfx.play(nome, pos)`.

## 10. Conteúdo (rosters — nomes e papéis; números ficam com o agente de conteúdo)

### CET — Comando Expedicionário Terrestre (oliva/aço, detalhes âmbar) — "Reparo de Campo"
Prédios: Depósito de Suprimentos, Reator de Energia, Quartel de Infantaria, Garagem de Veículos, Hangar Aéreo, Arsenal Tecnológico.
Base: Base Central CET. Torreta: Torreta Sentinela.
| id | nome | classe | prédio/tier | habilidade (tipo) |
|---|---|---|---|---|
| cet_riflemen | Esquadrão Fuzileiros (4) | inf | barracks T1 | Granada de Fragmentação (aoe_damage) |
| cet_engineers | Engenheiros de Campo (2) | inf suporte | barracks T1 | Kit de Reparo (heal_pulse: veículos/estruturas) |
| cet_rocketeers | Esquadrão Lança-Mísseis (3) | inf anti-tanque/AA | barracks T2 | Disparo Guiado (single_shot) |
| cet_falcon | VTR Falcão | veículo leve | garage T1 | Rajada Incendiária (dot_cone) |
| cet_titan | Tanque Titã | veículo pesado | garage T2 | Canhão Pesado (single_shot + stun) |
| cet_bastion | Artilharia Bastião | veículo artilharia | garage T2, base nv 2 | Modo Cerco (deploy_mode) |
| cet_wasp | Interceptor Vespa | aeronave | hangar T1 | Salva de Foguetes (salvo) |
| cet_condor | Bombardeiro Condor | aeronave pesada | hangar T2 | Bombardeio em Tapete (salvo) |
Comandantes: **cet_duarte** Marechal Helena Duarte — "Logística Orbital" (construção +20%): cet_recon (reveal),
cet_droppods (spawn c/ cápsulas), cet_nanorepair (heal_zone), cet_sat_beam (beam controlável).
**cet_vasquez** Coronel Ícaro Vasquez — "Supremacia Aérea" (aeronaves +15% vida): cet_strafe (strike line),
cet_countermeasures (buff_zone aliados damage_taken), cet_carpet (strike line, muitas bombas), cet_missile_storm (strike random, supremo).

### CX — Coletivo Xenotécnico (violeta escuro, cerâmica perolada, cristais magenta) — "Escudos Regenerativos"
Prédios: Coletor de Matéria, Pilar de Energia Zero, Santuário de Guerreiros, Forja Gravitacional, Ninho Orbital, Câmara de Ascensão.
Base: Núcleo Coletivo. Torreta: Pilar de Plasma.
| id | nome | classe | prédio/tier | habilidade |
|---|---|---|---|---|
| cx_stingers | Enxame Ferrão (5) | inf rápida corpo a corpo | barracks T1 | Frenesi (self_buff) |
| cx_weavers | Tecelãs de Escudo (2) | inf suporte | barracks T1 | Recarga de Escudos (heal_pulse com shield) |
| cx_plasma_hunters | Caçadores de Plasma (3) | inf anti-tanque/AA | barracks T2 | Sobrecarga (single_shot ignore_shield/armor) |
| cx_specter | Deslizador Espectro | veículo leve (flutuante) | garage T1 | Pulso PEM (emp_pulse) |
| cx_colossus | Colosso Bélico (mecha quadrúpede) | veículo pesado | garage T2 | Raio Térmico Contínuo (beam_channel) |
| cx_phase_blade | Lâmina Fásica | veículo de assalto | garage T2 | Salto Fásico (blink) |
| cx_manta | Arraia Orbital | aeronave bombardeiro | hangar T1 | Campo de Distorção (aura_buff) |
| cx_devastator | Devastador Celeste | aeronave pesada | hangar T2 | Chuva de Plasma (salvo) |
Comandantes: **cx_vaelshira** Arconte Vael'Shira — "Domínio Psiônico" (escudos +20%): cx_rift (teleport),
cx_barrier (buff_zone damage_taken), cx_suppress (stun_zone), cx_star_lance (beam controlável, supremo).
**cx_ixa** Progenitora Ixa — "Enxame Biotecnológico" (infantaria +15% velocidade): cx_spores (dot_zone),
cx_brood (spawn temporário de cx_stingers), cx_frenzy (buff_zone global), cx_hatching (spawn com impacto, supremo).

### VS — Vanguarda Sintética (cerâmica branca, grafite, luzes douradas/verdes) — "Rede Sináptica" + "Reciclagem"
Prédios: Extrator Autônomo, Célula de Fusão, Matriz de Montagem, Fundição Robótica, Plataforma de Lançamento, Núcleo de Pesquisa.
Base: Nexo Sintético. Torreta: Obelisco Defensor.
| id | nome | classe | prédio/tier | habilidade |
|---|---|---|---|---|
| vs_sentinels | Drones Sentinela (3) | inf (robôs) | barracks T1 | Sobrecarga de Mira (self_buff) |
| vs_menders | Reparadores Nano (2) | inf suporte | barracks T1 | Nuvem de Nanites (heal_pulse) |
| vs_lancers | Lanceiros Fotônicos (2) | inf anti-tanque/AA | barracks T2 | Lança Concentrada (single_shot) |
| vs_strider | Aracnídeo Saltador | veículo leve (aranha) | garage T1 | Salto Sináptico (blink) |
| vs_monolith | Monólito de Cerco | veículo pesado | garage T2 | Pulso Desintegrador (aoe_damage) |
| vs_swarmer | Enxameador | veículo porta-drones | garage T2 | Liberar Drones (spawn_drones → vs_drone) |
| vs_prism | Vigia Prisma | aeronave | hangar T1 | Feixe Prisma (beam_channel) |
| vs_ark | Arca Ômega | aeronave pesada | hangar T2 | Bombardeio Gravitacional (aoe_damage) |
| vs_drone | Drone de Ataque | aeronave temporária | (invocado) | — |
| vs_ghost_tower | Torre Fantasma | estrutura temporária (unidade speed 0, class vehicle) | (invocada) | — |
Comandantes: **vs_prime7** Núcleo PRIME-7 — "Protocolos de Guerra" (+10% dano): vs_drone_swarm (strike random "drone"),
vs_overclock (buff_zone), vs_containment (buff_zone em inimigos: lentidão), vs_omega (stun_zone com dano, supremo).
**vs_sol9** Arquiteta SOL-9 — "Engenharia Autônoma" (estruturas e torretas +25% vida): vs_ghost_tower (spawn temporário),
vs_nanoforge (heal_zone forte), vs_reinforce (spawn de vs_sentinels/vs_strider), vs_disintegrator (beam controlável, supremo).

### Mapas
| id | nome | bioma | jogadores |
|---|---|---|---|
| cratera_kepler | Cratera Kepler | desert (rochas avermelhadas) | 2 |
| vale_thule | Vale de Thule | ice | 4 |
| plato_ferrugem | Platô Ferrugem | volcanic | 2 |
| selva_kaeli | Selva de Kaeli | jungle (alienígena, teal/roxo) | 4 |
| campo_treino | Campo de Treinamento | lunar | 2 (tutorial) |

## 11. Definição de pronto (todo agente)
1. `bash tools/check.sh` sem erros nos SEUS arquivos (e sem quebrar os dos outros).
2. Sem avisos-erro de inferência Variant; sem `TODO` deixados em caminhos críticos.
3. Testes do seu módulo (cena/script em `tests/` com prefixo do agente, ex.: `tests/nav_test.gd`) quando fizer sentido.
4. Relatório `docs/reports/<agente>.md`.
