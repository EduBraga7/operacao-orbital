# Relatório — ui-hud (interface em partida)

## O que foi construído

Interface completa da partida, toda montada por código (sem cenas novas), com texto em pt-BR e atualização de texto a ~10 Hz. Funciona em modo headless, em espectador e em `is_test`.

### Arquivos (todos em `scripts/ui/`)
- `UITheme.gd` — `build_theme()` completo (Label, RichTextLabel, Panel/PanelContainer, Button, OptionButton, MenuButton, PopupMenu, CheckBox/CheckButton, HSlider/VSlider, ProgressBar, LineEdit/TextEdit, Tooltip, scrollbars, TabContainer, ItemList, separadores) e variações de tipo (`LabelTitle/Sub/Dim/Warn/Good/Danger/Cost`, `PanelDark/Flat/Accent`, `ButtonPrimary/Danger/Flat`). Constantes de cor originais mantidas, mais `BG_DARK`, `BG_HOVER`, `BG_PRESSED`, `BORDER_BRIGHT`, `BORDER_DIM`, `FONT_SIZE`. Helpers: `panel_style`, `box`, `make_label`, `passthrough`, `fmt_int` (milhar pt-BR "1.234"), `fmt_cost_long`, `hp_color`.
- `HUD.gd` — `HUD.setup(game)`; `WorldOverlay` é o PRIMEIRO filho; barra superior, painel de poderes (ou painel de espectador), minimapa, painel de seleção central inferior, coluna direita (tutorial + alertas), toasts, dica de modo, menu radial e camada modal (pausa + fim de partida).
- `hud_topbar.gd` — Suprimentos/Energia com taxa por segundo, População (vermelha e pulsante no limite), Pontos de Líder, cronômetro, velocidade (quando diferente de 1x), info do modo (placar de Dominação, onda de Resistência, Tutorial, objetivo), botão Menu.
- `hud_powers.gd` — painel esquerdo de Poderes de Líder (4 botões, F1–F4), desbloqueio, uso imediato ou mira via `PlayerController.begin_power_targeting`, varredura de recarga.
- `hud_selection.gd` — painel de seleção: modo unidades (cartões agrupados por tipo, subgrupo ativo, habilidade, Parar/Manter/Ataque em marcha), modo estrutura (vida/escudo, nível, produção, filas de produção e pesquisa clicáveis para cancelar, grade de ações) e modo "outros" (pontos de captura, locais de expansão).
- `hud_context.gd` — `HudContext` (estático): monta opções e executa ações dos menus radial e do painel (BuildSlot, TurretSlot, Building, BaseHub, Turret, ExpansionSite). Submenu "Pesquisas" no Arsenal, confirmação ao reciclar.
- `hud_alerts.gd`, `hud_toasts.gd`, `hud_tutorial.gd`, `hud_spectator.gd`, `hud_pause.gd`, `hud_endscreen.gd` — feed de alertas, avisos, painel de tutorial, painel de espectador, menu de pausa (Continuar, Configurações via `SettingsPanel`, Reiniciar, Sair) e tela de fim (VITÓRIA/DERROTA + tabela de estatísticas).
- `hud_icon.gd`, `hud_bar.gd`, `hud_action_button.gd` — ícones vetoriais, barra de vida/progresso e botão de ação compartilhado (mesmo formato de opção do radial).

### Testes
- `tests/ui_hud_smoke.gd/.tscn` — teste headless (73 verificações).
- `tests/ui_hud_shots.gd/.tscn` — ferramenta de capturas de tela (precisa de renderização).

## API pública extra
- `HUD.refresh_now()`, `HUD.get_local_id()`, `HUD.is_spectator()`.
- `HudContext.build_options(game, pid, target, page := "")` e `HudContext.execute(game, pid, option_id, payload)` -> `{ok, reason, keep_open, action, page}`; páginas `"research"`, `"confirm_recycle"`, `"panel"`; também `unit_tooltip`, `title_for`, `owner_of`.
- `UITheme`: constantes e helpers listados acima.
- Formato de opção (`Dictionary`) comum ao radial e aos botões: `id, label, sublabel, enabled, payload, tooltip, reason, icon, cost, accent, badge, progress, hotkey, sweep, sweep_text, pulse, tier, sub_color`.

## Premissas
- O som de vitória/derrota é tocado por `Game.end_match`; o HUD só o toca quando `show_end_screen` é chamado diretamente.
- Botões "indisponíveis" continuam clicáveis e esmaecidos: o clique mostra o motivo como toast e toca `ui_error`.
- Se `PowersSystem.get_power_state` devolver `{}`, o painel de poderes calcula o estado a partir de `PlayerState` e `GameDB`.
- O tema é aplicado em `_root` e `_modal`, pois `CanvasLayer` não propaga tema.
- Reiniciar recarrega `Game.tscn` e Sair vai para `Main.tscn`, via `change_scene_to_file`.
- `Esc` fecha o menu de pausa quando ele está aberto; abrir é responsabilidade de quem chama `toggle_pause_menu()`.

## Pedidos para outros módulos
- RadialMenu: desenhar o campo `badge` das opções (hoje ignorado) e mapear a dica de ícone `"back"` (o tile "Voltar" aparece com ícone de casa, pois `_icon_key` cai em `"building"`).
- Game/PlayerController: chamar `hud.toggle_pause_menu()` no `Esc` quando não houver mira ou menu aberto (o HUD só trata o `Esc` quando a pausa já está aberta).

## Problemas conhecidos
- A grade de ações do Arsenal (muitas pesquisas) é maior que o painel e rola verticalmente.
- O ícone do botão "Voltar" no radial (ver acima).
- Os layouts de tutorial e espectador foram validados só pelo teste headless, sem captura de tela.
- Em uma execução do teste apareceu o aviso "2 resources still in use at exit"; não reproduziu com `--verbose` e não vem de cache estático do HUD.

## Como foi testado
- `bash tools/check.sh --no-import`: CompileAll 121 scripts, 0 falhas; DataCheck 0 erros.
- `res://tests/ui_hud_smoke.tscn` (headless): "ui_hud_smoke: 73 verificações, 0 falhas". Cobre tema, widgets, cenário humano (menus radiais, construir/treinar/pesquisar/reciclar, painéis, poderes, alertas, pausa, fim), espectador e modos dominação/resistência/tutorial.
- `ui_hud_shots.tscn` em janela (1600x900): revisão visual de barra superior, poderes, painel de seleção (estrutura, unidades, Arsenal), menus radiais (incl. Pesquisas), pausa e tela de fim.
