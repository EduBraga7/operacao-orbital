# Relatório — fog-minimap (FogOfWar + Minimap)

## O que foi feito
**scripts/systems/FogOfWar.gd**
- Grade por equipe (`PackedByteArray`, célula `C.FOG_CELL`), origem = canto do mapa (`-size/2`). Visível (recalculado) + explorado (persistente).
- Recalcula a cada 0,2 s (ou na hora após `reveal()`/expiração) a partir de entidades vivas com `vision > 0` (unidades, hubs, prédios, torretas) e de `CapturePoint` com dono (equipe do dono; raio `CapturePoint.POINT_VISION`). Hubs em construção: visão limitada a 10 m.
- Carimbos circulares pré-calculados por raio (resolução de meia célula), com dedupe por (equipe, célula, raio) para exércitos agrupados.
- `reveal(team,pos,radius,duration)`: aplica já e reaplica a cada recálculo até expirar (tempo de jogo).
- Equipe local (`local_team`, definida pelo Game após `setup`; lida a cada tick): `Image` L8 (0/128/255) + `ImageTexture` atualizados in place só quando algo muda; uniforms do chão (`fog_texture`, `fog_enabled`, `map_min`, `map_size`).
- Entidades: aliados sempre visíveis; unidades inimigas só em célula visível; estruturas inimigas aparecem quando vistas e ficam lembradas; neutros (pontos, caixas, locais) visíveis se explorados. Define `visible_to_local`, `seen_by_local` e `e.visible`. Entidades recém-criadas são tratadas na hora (`EventBus.entity_spawned`). Estruturas grandes testam também 4 pontos da borda.
- `game.map.props` ocultos em células inexploradas (testa centro + 4 pontos conforme o tamanho do obstáculo), atualizado só quando o explorado muda.
- Desativada / `local_team < 0` (espectador, teste): tudo visível, uniforms desligados, imagem `null`; consultas retornam `true`.
- Consultas O(1): `is_visible_to_team`, `is_explored_by_team`, `is_entity_visible_to_team` (aliado true; estrutura/unidade pela célula atual; neutro pelo explorado).

**scripts/ui/Minimap.gd**
- Fundo assado uma vez (256 px): cor do bioma (`MapBuilder.BIOMES`) com ruído, obstáculos (círculos e retângulos rotacionados), moldura com UITheme.
- Névoa: `TextureRect` filho com shader próprio sobre a textura L8 local (inexplorado escuro, explorado escurecido).
- Camada dinâmica (snapshot a 10 Hz, redesenho por frame): pontos de captura (losangos na cor do dono, cinza neutro com contorno por tipo; pontos de controle maiores com a inicial do nome), locais de expansão livres (círculo oco), estruturas (quadrados; hub maior), unidades (pontos; aeronaves = triângulos), só o que é `visible_to_local`; polígono da câmera; pings (`EventBus.minimap_ping`) como anéis que expandem e piscam (2,4 s).
- Norte para cima. Entrada: esq. clica/arrasta → `camera_rig.focus_on`; dir. → `Commands.move(game, selecionadas, pos, ctrl=ataque em marcha, shift=enfileira)` se o jogador local é humano, vivo e a partida não acabou. `mouse_filter = STOP`.

## API extra
FogOfWar: `signal local_fog_changed`, `force_update()`, `stamp_vision(team,pos,radius)`, `get_grid_cell(pos)`, `is_cell_visible/explored(team,cx,cy)`, `get_visible_cell_count(team)`, `get_map_min()`, `get_map_size()`.
Minimap: `get_map_rect()` (retângulo do mapa dentro do controle; o mapa é ajustado ao aspecto com margem de 3 px).

## Suposições / pedidos para outros módulos
- Game define `fog.local_team` depois de `fog.setup` (como já faz); a névoa se adapta no tick seguinte.
- `map.props[i]` corresponde a `map.obstacles[i]` (verdade hoje).
- HUD: deve criar `Minimap.new()`, ajustar tamanho e chamar `setup(game)` depois de `game.fog.setup` (após o setup_match). Cliques no minimapa são consumidos pelo próprio controle (`accept_event`); o PlayerController não deve tratá-los como cliques no mundo (use `hud.is_mouse_over_ui()` incluindo o minimapa).
- Entidades que escondem o próprio nó por outras razões podem brigar com `e.visible` se forem inimigas/neutras.

## Problemas conhecidos
- Estrutura inimiga destruída fora da visão continua "lembrada" até ser removida do jogo (ela some quando o nó é liberado).
- Sem linha de visão por obstáculos (visão circular simples).
- Pings do minimapa não são cortados pela névoa.

## Testes
- `tests/fog_minimap_grid.tscn`: carimbos, bordas, persistência do explorado, expiração de reveal, desativada, conversões do minimapa (23 verificações).
- `tests/fog_minimap_match.tscn`: partida humano×IA: base/unidades inimigas ocultas, imagem/uniformes, props ocultos, aproximar revela, estrutura lembrada, reveal expira, minimapa (ping, entrada), névoa desligada (47 verificações).
- `bash tools/check.sh` sem falhas; automatch 120 s sem erros.
