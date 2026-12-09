# Relatório — ui-world

## O que foi feito
- **RadialMenu** (`scripts/ui/RadialMenu.gd`, `scenes/ui/RadialMenu.tscn`): menu radial totalmente desenhado em `_draw` (sem nós filhos). Opções em anel (dois anéis se > 8; raio cresce automaticamente até não haver sobreposição), tiles chanfrados com ícone vetorial por dica (`infantry|vehicle|aircraft|building|upgrade|power|turret|recycle|rally|hub|supply|barracks|garage|hangar|armory`, ids `fac_barracks` etc. usam o último token; desconhecido = prédio), rótulo, linha de custo (S/E com cores `UITheme.SUPPLY/ENERGY`), aparência desabilitada com motivo, anel + barra de progresso, insígnia de hotkey, hover suave, tremor ao clicar em desabilitada, tooltip ao lado do menu (título, custo, descrição quebrada, motivo em vermelho). Animação abrir (0,12 s, escala+fade) / fechar (0,09 s). Sons: `ui_open`, `ui_hover` (limitado a 55 ms), `ui_click`, `ui_error`. Teclas 1–9 (e `hotkey` da opção) escolhem. Esc / botão direito / clique fora fecham; o nó cobre a tela enquanto aberto (`MOUSE_FILTER_PASS`, aceita só clique esq./dir.; roda e botão do meio passam para a câmera). `process_mode = ALWAYS`, preso à tela.
- **WorldOverlay** (`scripts/ui/WorldOverlay.gd`): barras de vida/escudo (cor por relação, moldura sutil, pisca em vida baixa própria), divisas de veterania, ícone de atordoado, progresso de construção/melhoria/produção/pesquisa (com pips de fila) em Building/BaseHub/Turret, caixa de seleção, linhas de ponto de reunião (base/prédio selecionado), linhas de ordens enfileiradas com Shift, prévia de mira (polígono + polilinha 3D projetada, pulso, ondulação convergente, mira central, linha tracejada `line_from`, rótulo), pontos de captura (círculo, arco de progresso na cor da equipe, "Contestado", nome) e locais de expansão livres (marcador discreto, rótulo ao passar o mouse). Só entidades vivas, `visible_to_local`, na tela e a < 420 m (exceto selecionadas); largura da barra escala com raio × zoom (px/m calculado da profundidade); arrays de polilinha reutilizados.

## API extra
- `RadialMenu.is_open()`, `get_menu_rect()` (rect em tela, sem tooltip), `option_index_at(pos)`, `set_hover_at(pos)`, `activate_option(i)`.
- `WorldOverlay.draw_count` (diagnóstico).

## Comportamento a observar (HUD)
- `close_menu()` emite `menu_closed` imediatamente, mas o nó fica `visible` ~0,1 s para a animação; use `is_open()` (não `visible`) para saber se está aberto.
- Reabrir com o mesmo título enquanto aberto = refresh sem re-animar (reposiciona só se a posição mudar > 24 px).
- Para o HUD bloquear cliques no mundo: `is_mouse_over_ui()` deve retornar true se `radial.is_open()`.
- O HUD deve adicionar o RadialMenu a um pai Control/CanvasLayer; o nó se dimensiona para a viewport sozinho.

## Suposições / pedidos
- Overlay lê `game.controller.selected`, `drag_active/drag_rect`, `get_targeting_preview()`, `game.camera_rig.camera`, `Unit._goal` (destino atual de ordem de movimento, acesso a campo "privado" da Unit — pedido ao agente units: manter `_goal` ou expor `get_goal()`), `BaseHub.rally_point` (ignorado se for `Vector3.ZERO`).
- HUD (ui-hud): criar o WorldOverlay como primeiro filho do HUD e chamar `setup(game)`.

## Problemas conhecidos
- Rótulos de opção longos são truncados com "…" (o tooltip mostra o texto completo).
- Validação visual real (screenshots) não feita aqui; testes são headless.

## Testes
- `tests/ui_world_radial.tscn` (abrir com 1/2/4/6/8/11 opções, limites da tela, hover, seleção, desabilitada, refresh, hotkey, Esc, clique fora/direito, árvore pausada): 31 verificações, 0 falhas.
- `tests/ui_world_overlay.tscn` (partida de teste IA×IA em Dominação, 400 frames com overlay, caixa, linhas de ordens, mira simulada via controlador falso, barras sempre visíveis ligadas/desligadas): sem erros.
