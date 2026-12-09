# Pendências de integração (pedidos entre módulos e problemas conhecidos)

Gerado a partir dos relatórios finais de cada agente das ondas 1 e 2. Cada item diz quem pediu; o dono do
arquivo afetado deve resolver ou justificar.

## ai
Pedidos a outros módulos:
- PlayerController.gd (~linha 371): quando uma SupplyCrate morre, o Array.has() recebe uma instância inválida em array tipado e gera 'Attempted to use has an object into a TypedArray'. O erro se repete nas partidas e não é da IA; sugestão: checar is_instance_valid antes do has, ou guardar ids.
Problemas conhecidos (do próprio módulo):
- Partidas IA x IA nas dificuldades altas terminam em ~5-10 min, abaixo do alvo de 10-25. O ajuste é em wave_first/wave_base em ai_config.gd.
- A IA normal costuma ficar com 1 quartel e 1 garagem, porque o slot extra da base nível 2 vai para o suprimento. Armaria e pesquisas aparecem sobretudo em dificil/brutal ou depois do nível 3.
- Em Sobrevivência, com a população no teto, o exército fica reunido em casa e só defende.
- Aliados da mesma equipe só são defendidos em Sobrevivência ou quando atacados perto de estruturas próprias.
- O erro 'has ... TypedArray' do PlayerController aparece nos logs das partidas (fora do escopo da IA).
- A saída das partidas de teste mostra 'resources still in use at exit', que vem do encerramento do Godot.

## audio
Problemas conhecidos (do próprio módulo):
- Sem teste de escuta real; os volumes em Sfx.CFG podem precisar de ajuste fino depois de jogar.
- MAX_HEAR_DISTANCE=120 m assume o zoom típico da câmera.
- Na última execução do CompileAll, hud_topbar.gd e ai_builder.gd (de outros donos) falhavam ao compilar.

## buildings
Pedidos a outros módulos:
- core-game (Commands.recycle): Building._on_death já devolve a fila inteira (custo + pop) quando meta 'recycled' é true; recycle deve reembolsar só invested × RECYCLE_REFUND, sem somar a fila.
- core-game (Commands.cancel_train / Commands.research): usar Building.cancel_queue_item(index) e Building.cancel_research_item(index) e reembolsar o dict retornado (cost, pop).
- core-game (Commands.upgrade_hub): usar hub.get_next_level_info() (cost/time) e hub.start_upgrade(); can_upgrade() já exclui em construção, melhorando e nível máximo.
- models-lib: FallbackBuildings.gd ainda devolve Node3D vazio para hub, prédios, torreta e pad, então esses visuais não aparecem. O nó 'Head' da torreta é achado com find_child('Head').
- world-nav: ExpansionSite.set_hub(null) deve tornar o local livre de novo (usado ao destruir a expansão).
- content: os mapas ainda estão vazios, então AutoMatch e testes com mapa real não rodam. Os dados do hub poderiam trazer expansion.income_levels para a renda da expansão no nível 2 (hoje extrapolo ×1.5).
Problemas conhecidos (do próprio módulo):
- Os visuais de base, prédios e torretas ainda não aparecem porque FallbackBuildings.gd devolve Node3D vazio; o enquadramento dos prédios sobre os pads não foi validado.
- AutoMatch não foi executado (mapas de conteúdo vazios); o teste usa mapa sintético injetado em GameDB._maps.
- Renda da expansão no nível 2 é extrapolada (×1.5) enquanto os dados não trouxerem income_levels.
- Game.on_building_completed toca 'build_complete' e o LP de nível da base vem do Game via building_upgraded; assumi isso e não duplico. Mantenho as notificações de conclusão ('<nome> concluído'), que o Game não envia.

## content
Pedidos a outros módulos:
- ai: AIDirector ainda é stub; validar o ritmo (base nível 2 aos 5–7 min, partidas de 12–20 min) com tools/automatch.sh quando existir e devolver ajustes de renda/custo para o conteúdo
- modes: usar start_sites[1] de campo_treino como posto avançado inimigo (IA passiva) e os nós de recurso do mapa para o passo 'capturar' do tutorial
- input/arquiteto: tests/input_probe.gd falhava ao compilar (Input.get_mouse_position); arquivo que não é meu
Problemas conhecidos (do próprio módulo):
- Balanceamento validado só analiticamente (poder = DPS×vida efetiva/custo², matriz de confronto); falta teste IA×IA
- Aeronaves pesadas (Devastador, Arca, Condor) com velocidade 9, no limite inferior da faixa pedida
- selva_kaeli tem corredor mínimo de ~16 m (vegetação densa de propósito)
- tests/input_probe.gd (de outro dono) falhava ao compilar; a última rodada de check.sh já mostrou 0 falhas

## core-game
Pedidos a outros módulos:
- tests/input_probe.gd (outro agente): usa Input.get_mouse_position, que não existe, e quebra o CompileAll
- Conteúdo: scripts/data/maps/map_campo_treino.gd ainda é inválido (GameDB: mapa inválido ou ausente)
- AIDirector, ModeController, FogOfWar, PowersSystem, PlayerController e HUD ainda são stubs: reexecutar tools/automatch.sh na fase de integração
Problemas conhecidos (do próprio módulo):
- Game.tscn foi escrita à mão em formato texto; carrega sem erros
- O automatch termina em timeout até a IA e o ModeController serem implementados
- get_alive_teams() inclui a equipe da horda no modo Resistência; o ModeController deve tratar isso

## effects
Pedidos a outros módulos:
- Investigar o tempo de física alto (80-450 ms/tick com 20 entidades) no automatch; não vem do Effects (headless não cria visuais).
- Quando a IA estiver implementada, rodar automatch completo para validar Effects em combate real.
Problemas conhecidos (do próprio módulo):
- Integração com partida completa não exercitada (IA ainda stub); testes usam Game falso.
- Qualidade visual validada só por ausência de erros com janela; sem captura de quadros para revisão artística.

## fog-minimap
Pedidos a outros módulos:
- HUD: criar Minimap.new(), definir tamanho e chamar setup(game) após setup_match; incluir o minimapa em hud.is_mouse_over_ui() para o PlayerController não tratar cliques nele como cliques no mundo
Problemas conhecidos (do próprio módulo):
- Sem linha de visão por obstáculos (visão circular)
- Estrutura inimiga destruída fora da visão continua lembrada até o nó ser liberado
- Pings do minimapa não são cortados pela névoa

## input
Pedidos a outros módulos:
- HUD: use controller.active_unit_id / get_subgroup_ids() to highlight the active subgroup, and show controller.get_mode_hint().
- WorldOverlay: read optional preview keys line_from/line_to and range_from/range_radius.
- HUD: if it also handles Esc/P itself without consuming the event, the pause menu can toggle twice. The controller consumes Esc/P, so the HUD should listen only through _unhandled_input or not handle those keys.
- HUD/RadialMenu: the menu opened by open_context_menu must not close from the same click that opened it, because the controller opens it on left-button release.
Problemas conhecidos (do próprio módulo):
- Cursor shape, real-mouse edge scroll and box drag were not tested with a real mouse, only with simulated events in headless.
- Edge scroll also triggers when the mouse is over HUD panels touching the window border (intentional).
- check.sh currently fails on files owned by other modules (hud_topbar.gd, audio_basic.gd, menu_codex.gd); none are mine.

## models-lib
Pedidos a outros módulos:
- tests/input_probe.gd não compila (get_mouse_position estático) — corrigir (arquiteto/input)
- world-nav: cliff_a tem 30 m no eixo X local; escalar só nesse eixo ou girar pela rot do mapa
Problemas conhecidos (do próprio módulo):
- GLBs de facção (art-cet/cx/vs) ainda não existiam; fallbacks procedurais cobrem tudo
- Anéis TeamGlow neutros aparecem brancos até o dono ser definido (esperado)
- CompileAll falha apenas em tests/input_probe.gd (arquivo de outro agente)

## modes
Pedidos a outros módulos:
- FogOfWar: is_entity_visible_to_team(C.HORDE_TEAM, e) deve retornar true
- HUD: usar get_hud_info() com .get; chaves específicas de modo só aparecem no respectivo modo; tutorial_text tem 2-3 linhas separadas por \n
- AIDirector: dificuldade 'passivo' não deve atacar nem construir
- PlayerController/RTSCamera: tutorial lê controller.selected, EventBus.selection_changed e camera_rig.get_focus()/rotation.y
- menu_codex.gd (outro agente): erro de parse MenuModelView em check.sh --no-import
Problemas conhecidos (do próprio módulo):
- Passos de câmera, seleção e construção do tutorial só foram testados via advance_tutorial(), porque PlayerController, RTSCamera, FogOfWar e AIDirector ainda são stubs.
- O automatch de dominação deu timeout porque a IA ainda é stub. Não houve vitória por placar nesse teste.
- O equilíbrio das ondas de Resistência não foi ajustado contra jogadores reais.

## powers
Pedidos a outros módulos:
- PlayerController: chamar game.powers.set_beam_target(pid, pos) a cada frame enquanto is_beam_active(pid) para o jogador local, e passar context.units (seleção) ao usar poderes de teleporte
- PlayerController.gd:371 (_on_entity_died): selected.has(entity) em Array tipado gera ERROR quando morre um SupplyCrate; usar is_instance_valid/cast ou Array não tipado
- HUD/AI: usar get_power_state(...)["use_reason"] como texto de botão desabilitado
Problemas conhecidos (do próprio módulo):
- AIDirector ainda é stub, então o uso de poderes pela IA em partida completa não foi exercitado
- impact_damage dos poderes spawn é interpretado como dano total aproximado no centro, dividido entre as cápsulas (x1,5 / n)
- Teste de FogOfWar.reveal conta com a implementação real da névoa; a recarga e o feixe são independentes dela

## ui-hud
Pedidos a outros módulos:
- RadialMenu: desenhar o campo badge das opções (hoje ignorado) e mapear a dica de ícone 'back' (o tile Voltar cai em 'building', ícone de casa)
- Game/PlayerController: chamar hud.toggle_pause_menu() no Esc quando não houver mira ou menu aberto (o HUD só trata Esc com a pausa já aberta)
Problemas conhecidos (do próprio módulo):
- A grade de ações do Arsenal (muitas pesquisas) é maior que o painel e rola verticalmente
- Ícone do botão Voltar no radial é uma casa (limitação do RadialMenu)
- Layouts de tutorial e espectador validados só por teste headless, sem captura de tela
- Uma execução do teste mostrou o aviso 'ERROR: 2 resources still in use at exit'; não reproduziu com --verbose

## ui-menus
Pedidos a outros módulos:
- ui-hud: o menu de pausa pode instanciar SettingsPanel (close_text = 'Voltar ao jogo') e voltar ao menu com change_scene_to_file('res://scenes/core/Main.tscn'). Nenhum pedido bloqueante.
Problemas conhecidos (do próprio módulo):
- Ao sair do teste headless o Godot avisa 'ObjectDB instances leaked' (autoloads/modelos ainda vivos); sem impacto.
- Rótulos do diagrama pedra-papel-tesoura no Codex podem encostar levemente nas setas.
- CompileAll mostra 3 falhas em arquivos de outros agentes em andamento (ai_builder.gd, hud_toasts.gd, hud_topbar.gd); nenhuma nos meus arquivos.

## ui-world
Pedidos a outros módulos:
- ui-hud: use RadialMenu.is_open() em vez de `visible`; close_menu() emite menu_closed na hora, mas o nó fica visível por ~0,1 s para a animação de fechar.
- ui-hud: is_mouse_over_ui() deve retornar true quando radial.is_open() (o menu cobre a tela e bloqueia cliques no mundo).
- ui-hud: criar WorldOverlay como primeiro filho do HUD e chamar setup(game).
- units: o overlay lê Unit._goal para desenhar o destino da ordem atual. Manter o campo ou expor get_goal().
- input: o overlay lê controller.selected, drag_active, drag_rect e get_targeting_preview(), além de game.camera_rig.camera.
Problemas conhecidos (do próprio módulo):
- Rótulos de opção longos são truncados com reticências no tile; o tooltip mostra o texto completo.
- Nenhuma validação visual por screenshot (testes só headless). O HUD, o controller e a câmera reais ainda são stubs, então a integração visual fica para a fase de integração.
- No teste do overlay a câmera de teste é criada por mim quando RTSCamera.camera é null (stub).

## units
Pedidos a outros módulos:
- content: GameDB reporta 'mapa inválido ou ausente: res://scripts/data/maps/map_campo_treino.gd' no carregamento
- UI/input: tests/input_probe.gd não compila (Input.get_mouse_position não existe)
- ai: AIDirector.gd ainda é stub, então o automatch fica parado e não valida combate IA vs IA
Problemas conhecidos (do próprio módulo):
- Com 141 unidades em combate denso, o tick de unidades custa ~12 ms em headless debug com profiling ligado (mira ~3,5 ms, separação ~2,5 ms). Está abaixo do limite do teste (16 ms), mas com pouca folga em debug.
- Animações visuais (esquadrão, torreta, bank) só foram conferidas pelo código, não com renderização.
- Não foi possível rodar uma partida IA vs IA completa (AIDirector é stub).

## world-nav
Pedidos a outros módulos:
- effects: Effects.death_effect(e) deve ignorar entidades com kind == C.Kind.NEUTRAL (caixa coletada chama die() e tem meta no_death_fx=true), senão aparece efeito de morte ao coletar
- fog-minimap: textura da névoa com 1 texel por célula FOG_CELL alinhada a map_min, valores 0 / ~0.5 / 1; FogOfWar deve definir fog_enabled=true no map.get_ground_material() (o shader inicia com false)
- ui-world/hud: ler capture_progress (0..1), capturing_team e contested do CapturePoint para a barra de captura
- content: mapas vale_thule, selva_kaeli e campo_treino ainda vazios; manter 28 m livres nas bases e 22 m nas expansões (tests/world_nav_world.tscn valida cada mapa existente)
- models-lib: os props 'debris' e 'wreck' ficaram escuros e chamativos no deserto; revisar cor ou escala
Problemas conhecidos (do próprio módulo):
- O shader do terreno custa ~100 avaliações de ruído por pixel; em GPU integrada fraca pode custar alguns ms (reduzir oitavas do fbm se necessário)
- O caminho não tem folga para unidades maiores que uma célula (2 m); a Unit deve tratar a colisão fina junto a prédios
- border_props ficam sempre visíveis, mesmo em névoa inexplorada
- SpatialGrid usa e.position em vez de global_position: assume que as raízes de entidades do Game ficam na origem
- tests/input_probe.gd falha ao compilar por erro de outro agente (get_mouse_position), não relacionado aos meus arquivos
- Os mapas vale_thule, selva_kaeli e campo_treino não foram exercitados (ainda vazios ou sem checagem de decoração); só cratera_kepler e plato_ferrugem passaram no teste de construção
- Captura, caixas e expansões foram validadas só com um Game falso em teste, não em partida real (as IAs ainda não jogam)

