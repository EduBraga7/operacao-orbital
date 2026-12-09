# Relatório — agente input

## O que foi feito
- `scripts/core/RTSCamera.gd` + `scenes/core/RTSCamera.tscn` (RTSCamera > PitchPivot > Camera3D; a cena agora é mínima, tudo é calculado em código):
  - Pan WASD/setas suavizado (velocidade × `Settings.camera_speed` × altura), bordas (`Settings.edge_scroll`, só com a janela em foco e mouse dentro; desligado em headless), arrastar com botão do meio (1:1 com o chão), zoom suave pela roda (altura 18–80 m, inclinação 50°→65°, ao aproximar o foco desliza um pouco para o cursor), rotação Q/E suavizada, limites (`set_bounds`), `focus_on`, `screen_to_ground`, `get_ground_view_polygon` (TL, TR, BR, BL; cantos sem interseção são projetados ao longe e limitados ao mapa), `shake` (respeita `Settings.screen_shake`; usa h/v_offset da câmera), `get_focus`.
  - `process_mode = ALWAYS` (funciona pausado); o delta é compensado por `Engine.time_scale` (sensação igual a 0.5×/2×). Ctrl segurado desativa o pan por teclado (Ctrl+A não move a câmera). Ouve `EventBus.camera_focus_requested`.
- `scripts/core/PlayerController.gd`: tudo do cabeçalho — seleção (clique, caixa, Shift toggle/adiciona, duplo clique/Ctrl+clique = mesmo tipo na tela, Ctrl+A, Tab), picking por projeção (próprias > outras unidades > estruturas; raio mínimo de 15 px; estruturas também por distância no chão; respeita névoa), menu contextual (base/prédio/torreta próprios; slots/torreta vazios e locais de expansão livres por distância no chão vs `get_pick_radius`), ordens (mover em formação, atacar, capturar, Shift enfileira, ponto de reunião, F+clique / Ctrl+dir ataque em marcha, X, H, R), poderes F1..F4 (desbloqueio, uso direto, mira), habilidades com mira, grupos de controle, Espaço/Home/Backspace, Esc/P, +/-, cursor, prévia de mira e dica de modo.

## API extra (pública)
RTSCamera: `pivot`, `get_height()`, `set_zoom(t, instant)`, `get_zoom()`, `set_yaw(a, instant)`, `get_yaw()`, `get_forward_flat()`, `zoom_step(dir, mouse)`.
PlayerController: `can_order()`, `allow_in_test` (testes), `active_unit_id`, `get_own_selected_units()`, `get_active_units()`, `get_subgroup_ids()`, `cycle_subgroup()`, `pick_entity(screen)`, `pick_slot(ground)`, `click_at(pos, shift, ctrl, double)`, `box_select(rect, additive)`, `select_all_army()`, `order_at(pos, shift, ctrl)`, `order_stop()`, `order_hold()`, `begin_rally()` (modo RALLY), `press_power_key(idx)`, `assign_group(n)`, `select_group(n, additive)`, `go_to_last_alert()`, `go_to_main_base()`, `change_speed(dir)`, `handle_event(ev)` (equivale a `_unhandled_input`), `set_virtual_mouse(pos)`, `set_fake_time(t)`, `get_mouse_screen_pos()`.
`get_targeting_preview()` devolve as chaves do contrato + extras: `line_to` (poder em linha: a linha vai de `line_from` a `line_to` passando por `pos`, comprimento `effect.length` ao longo da frente da câmera) e `range_from`/`range_radius` (anel de alcance da habilidade). Ataque em marcha e reunião também retornam `active=true` (anel pequeno + rótulo).

## Premissas / observações
- `Commands.move/attack/capture` já tocam `effects.order_marker` e `Sfx move_ack/attack_ack` para unidades do jogador local; por isso o controller NÃO duplica marcador/som nessas ordens (só no ponto de reunião, que o Commands não anima).
- Ordens exigem jogador humano vivo, partida não encerrada e `MatchConfig.is_test`/`spectator` falsos (ou `allow_in_test = true`). Em pausa só Esc/P funcionam.
- Esc/P chamam `hud.toggle_pause_menu()`. Se o HUD também tratar Esc/P por conta própria e não consumir o evento, o menu pode alternar duas vezes (o controller consome o evento com `set_input_as_handled`, mas o HUD precisa ouvir só via `_unhandled_input` ou não tratar essas teclas).
- Clique esquerdo age no soltar (necessário para caixa/duplo clique); o menu contextual abre no soltar. A soltura é tratada em `_input` (sem consumir) para não ficar presa se o mouse soltar sobre a GUI.
- `last_alert_pos` vem de `EventBus.notify` com kind "alert"/"warn" e posição válida para o jogador local (ou -1).
- Unidades em névoa não são clicáveis; estruturas inimigas só depois de vistas (`seen_by_local`).

## Pedidos para outros módulos
- HUD: usar `controller.active_unit_id`/`get_subgroup_ids()` para destacar o subgrupo ativo (a seleção reemite `selection_changed` ao trocar com Tab); exibir `controller.get_mode_hint()`.
- WorldOverlay: ler `line_from`/`line_to`, `range_from`/`range_radius` da prévia (opcionais).
- HUD/RadialMenu: o menu aberto por `open_context_menu` não deve fechar-se por conta do mesmo clique que o abriu (o controller abre no soltar do botão esquerdo).

## Problemas conhecidos
- Edge scroll também dispara com o mouse sobre painéis do HUD encostados na borda (intencional: bordas funcionam em toda a janela).
- Não foi possível testar cursor/edge scroll/arrasto com o mouse real (apenas eventos simulados em headless).

## Testes
`tests/input_test.tscn` (71 verificações, 0 falhas): câmera (foco, zoom, bounds, polígono, WASD, rotação, suavização), seleção (clique, vazio, caixa por evento, Shift toggle, Ctrl+A, base própria, inimiga/névoa), ordens (formação, X/H, F+clique, Ctrl+dir, atacar estrutura, bloqueio em modo teste, reunião), grupos (salvar/selecionar/toque duplo, Espaço, Home, Tab), modos de mira (poder/habilidade/cancelamentos, prévia/dica), morte removendo da seleção, velocidade.
Rodar: `godot --headless --path . --quit-after 2400 res://tests/input_test.tscn`.
