# Relatório — world-nav

> Status: implementação completa e testada (headless + capturas de tela com renderização). Atualizado ao final da sessão.

## O que foi construído

### `scripts/systems/Pathfinder.gd` (RefCounted)
- `AStarGrid2D` com células de `C.NAV_CELL` (2 m), heurística octile, diagonais só sem obstáculos adjacentes
  (`DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES`) e **Jump Point Search ligado** (~2,5x mais rápido em campo aberto).
- `find_path(from, to)`: destino bloqueado -> `nearest_free`; linha reta livre dispensa o A*; senão A* + **string pulling**
  (varredura com linha de visão em grade, DDA que confere as duas células vizinhas em cantos exatos). Retorna pontos em
  y=0, sem o ponto de partida, terminando no destino exato (se alcançável). Inalcançável -> caminho parcial até a célula
  alcançável mais próxima do destino. Partida dentro de célula sólida -> usa a célula livre mais próxima.
- Bloqueios com **contagem por célula** e registro de formas: `set_blocked_circle` / `set_blocked_rect` são
  idempotentes (mesma forma duas vezes = uma), formas sobrepostas (rocha + prédio) não se "desbloqueiam" entre si, e
  desbloquear com raio/tamanho diferente do original (mesmo centro) também libera a forma registrada naquele centro.
  Círculo: célula sólida se o círculo a sobrepõe (distância ao quadrado da célula). Retângulo rotacionado: convenção
  de `rotation.y` (eixo local +X vira `(cos yaw, -sin yaw)`).
- Desempenho (grade 160x160, 40 obstáculos, 1000 caminhos aleatórios cruzando o mapa): **~0,4 ms/caminho** (modo debug).

### `scripts/systems/SpatialGrid.gd`
- Hash uniforme (célula 12 m) em duas camadas: pequenas (raio < 3,2 m) e grandes (prédios/bases). A janela de
  células da consulta é alargada pelo maior raio da camada + folga, então o resultado é exato (conferido contra força
  bruta). Arrays de célula reaproveitados entre frames (`clear()` só esvazia).
- Usa `e.position` (as raízes de entidades do Game ficam na origem) — mais barato que `global_position`.
- `query(pos, r)` (aloca o resultado) e `query_into(pos, r, out)` (sem alocação). Filtra mortas/inválidas.

### `scripts/core/MapBuilder.gd`
- Chão: `PlaneMesh` (mapa + 90 m de cada lado) com `ShaderMaterial` de `terrain.gdshader`; `StaticBody3D` de física
  (camada 1 "Ground") sob o chão para raios de física.
- Paleta/ambiente por bioma na constante `BIOMES` (fácil de ajustar); tabela de decoração em `DECOR_TABLE`.
- Obstáculos de `map_def.obstacles`: visual via `Models.create_prop`, medido (`_measure`) e escalado para casar com
  `radius` (círculo) ou `size`/`rot` (retângulo: comprimento x espessura, yaw), altura limitada para não tapar a câmera;
  bloqueio no Pathfinder (círculo ou retângulo rotacionado). Tudo vai para `props`.
- Borda: duas fileiras de penhascos/rochas altas **fora** da área jogável em `border_props` (sempre visíveis, não
  entram em `props` para o FogOfWar não escondê-los), mais a vinheta escura e a linha de energia no shader.
- Decoração determinística pela seed (`decor_density`, ~1 prop por 240 m²): plantas só na selva, cristais em
  gelo/lunar/selva, detritos/destroços esparsos. **Zonas proibidas**: 30 m das bases, 24 m das expansões, 10 m de
  pontos de recurso/controle/caixas, 8 m dos spawns de ondas, e fora de obstáculos. Rochas/detritos/plantas pequenos
  sem sombra (economia). Cada prop é um nó em `props`.
- `apply_environment`: `ProceduralSkyMaterial` por bioma, ambiente por cor, tonemap ACES, glow moderado, névoa de
  profundidade exponencial discreta, ajuste leve de saturação/contraste; sol com cor/ângulo/energia por bioma,
  sombras PSSM de 4 divisões (240 m), opacidade 0,85.
- Extras públicos: `border_props`, `obstacles` (lista de dicts `{"type","pos","radius"|"size","rot"}`), `get_ground_material()`.

### `assets/materials/terrain.gdshader` (+ `terrain_ring.gdshader`)
- Ruído fbm/Worley/crateras procedurais por bioma (`biome_id`): **deserto** (areia vermelha, ondulações, manchas
  ferrugem, placas rachadas), **gelo** (neve + gelo azul brilhante + rachaduras + cintilações), **vulcânico** (basalto
  escuro com rachaduras de lava incandescentes e pulsantes, em regiões), **selva** (musgo teal/roxo + pontos
  bioluminescentes agrupados que pulsam), **lunar** (regolito cinza + crateras em duas escalas).
- Normal procedural por diferenças finitas; vinheta escura fora dos limites + vinheta interna leve + linha de
  energia pulsante na borda do mapa.
- Névoa: uniforms obrigatórios `fog_texture` (R), `fog_enabled`, `map_min`, `map_size`. 0 -> quase preto com tom do
  bioma; ~0,5 -> escurecido/dessaturado (e brilho/especular reduzidos); 1 -> cor cheia; filtragem linear suave.
  `fog_enabled` padrão = **false** (cor cheia) até o FogOfWar ligar.
- `terrain_ring.gdshader`: anel/disco de área no chão com arco de progresso e pulso de disputa (capturas, expansões, caixas).

### `CapturePoint.gd` / `SupplyCrate.gd` / `ExpansionSite.gd`
- **CapturePoint**: varredura de presença a cada 0,2 s (staggered). Capturadores = `Unit` viva com `can_capture` de
  jogador real; qualquer outra unidade terrestre de outra equipe (inclui hordas) **disputa** (pausa). Aeronaves não
  disputam. Uma equipe só: progride (`1 + 0,5*(n-1)`, teto 3x); dono presente desfaz o progresso do atacante; ponto de
  outra equipe é neutralizado (0,6 x `CAPTURE_TIME`) e depois capturado (1 x). Sem ninguém: o progresso regride devagar.
  Dono = jogador da equipe vencedora com mais unidades no raio. Ao trocar de dono: recolor (`Models.apply_team_color`;
  neutro cinza claro), anel colorido, `EventBus.capture_changed`, `stats.points_captured`, notificação para a equipe
  toda ("Ponto capturado: X" / "Perdemos o ponto X"), `minimap_ping`, `Sfx.play("capture")`, `recompute_income` dos
  dois lados. `vision` = 20 m com dono, 0 neutro; `team`/`faction_id` seguem o dono (para o FogOfWar).
  Campos de leitura para HUD: `capture_progress`, `capturing_team`, `contested`, `present_count`.
  `get_income()` devolve `{"sup":0.0,"ene":0.0}` quando neutro (nunca `{}`), para chamadores que usam `[]`.
- **SupplyCrate**: flutua/gira (`_process`), coluna de luz dourada e anel pulsante no chão (legível de longe).
  Coleta (varredura 0,15 s) pela unidade mais próxima de jogador real no raio: `add_resources`, `stats.crates`,
  `effects.floating_text`, `Sfx "crate"`, notificação ao humano, `die()`. Antes do `die()` marca
  `set_meta("no_death_fx", true)`.
- **ExpansionSite**: pad + anel tracejado enquanto livre; ocupado = visual escondido e `selectable = false`;
  `set_hub(null)` (ou hub destruído, detectado no `tick`) libera. `get_pick_radius() = 7`.

## API extra (além dos stubs)
- `Pathfinder`: `is_cell_blocked(c)`, `is_cell_in_grid(c)`, `get_blocked_cell_count()`.
- `SpatialGrid`: `query_into(pos, r, out)`, `get_count()`.
- `MapBuilder`: `border_props`, `obstacles`, constantes `BIOMES` / `DECOR_TABLE`.
- `CapturePoint`: `present_count`, `NEUTRAL_COLOR`.

## Suposições sobre outros módulos
- `Models.create_prop` devolve um invólucro com o visual como filho (medido por AABB das malhas); se vier sem malhas
  (stub), o obstáculo fica com escala 1 e só o bloqueio de navegação vale.
- O `Game` chama `pathfinder.setup(size)` antes de `map.build`. Raízes de entidades (`units_root` etc.) na origem.
- `FogOfWar` define `fog_texture`/`fog_enabled` no `map.get_ground_material()` (textura com 1 texel por célula de
  `FOG_CELL`, canto mínimo = `map_min`).
- Pontos/caixas/locais criados com `Classe.new()` + `setup_*` ANTES de `add_child` (como o Game faz).

## Pedidos para outros módulos
- **effects**: `Effects.death_effect(e)` deve ignorar entidades com `e.kind == C.Kind.NEUTRAL` (caixas coletadas
  chamam `die()`; elas têm meta `no_death_fx = true`). Sem isso, coletar uma caixa mostraria um efeito de morte.
- **fog-minimap**: texturas da névoa devem ter filtro linear (o shader já pede `filter_linear`) e o valor ~128 para
  "explorado". O anel de captura/expansão é filho da entidade, então some junto com o nó quando a névoa esconde.
- **ui-world/hud**: para barras de progresso de captura ler `capture_progress` (0..1), `capturing_team`, `contested`.
- **content**: mapas ainda vazios (`vale_thule`, `selva_kaeli`, `campo_treino`) devem respeitar áreas livres
  (28 m das bases, 22 m das expansões) — o teste `world_nav_world` verifica início livre, conectividade e objetivos
  fora de obstáculos para cada mapa existente.

## Problemas conhecidos / observações
- Shader do terreno custa ~100 avaliações de ruído por pixel (aceitável em GPU dedicada; em integradas fracas o
  chão pode custar alguns ms). Se necessário, reduzir `fbm` de 5 para 4 oitavas.
- O caminho não inclui folga para unidades grandes (raio > 1 célula): `Unit` deve tratar colisão fina com prédios.
- Borda (`border_props`) é decorativa e fica sempre visível, mesmo em névoa inexplorada.

## Como testei
- `bash tools/check.sh` — sem erros nos meus arquivos.
- `tests/world_nav_nav.tscn` (headless): Pathfinder (contorno de parede, destino bloqueado, nearest_free, LOS,
  inalcançável -> parcial, partida em sólido, idempotência/sobreposição de bloqueios, validade de 400 caminhos
  aleatórios, desempenho de 1000 caminhos) + SpatialGrid (60 consultas contra força bruta, remoção, mortas, desempenho).
- `tests/world_nav_world.tscn` (headless): CapturePoint (captura, tempo, múltiplos capturadores, disputa, neutralizar
  e capturar, veículo disputa, aeronave não), SupplyCrate (coleta e recompensa), ExpansionSite (livre/ocupado),
  `_measure` e a construção de **todos os mapas existentes** (início livre, caminho entre bases, objetivos livres,
  zonas proibidas da decoração, ambiente).
- `tests/world_nav_view.tscn` (COM renderização): capturas por bioma/câmera em `docs/shots/wn_*.png`
  (`-- --biome=ice --cam=wide --fog=1` ou `-- --map=cratera_kepler --cam=full`).
- Partida IA x IA headless (`tools/automatch.sh`) sem erros dos meus módulos.
