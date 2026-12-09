# Relatório — agente ui-menus

## O que foi construído
- **Menu principal** (`scripts/core/Main.gd` + `scenes/core/Main.tscn`): título, slogan, 7 botões (Escaramuça, Resistência, Tutorial, Codex, Configurações, Créditos, Sair), versão, fade de entrada/saída, foco por teclado, Esc volta de qualquer subtela, `Sfx.play_music("menu")`, tema `UITheme.build_theme()`.
- **Fundo animado** (`menu_background.gd`): SubViewport 3D com planeta procedural (shader), atmosfera, anéis orbitais com satélites, ~900 estrelas (MultiMesh), carrossel giratório com as bases (`Models.create_hub_visual`) e unidades (`create_unit_visual`) das 3 facções, paralaxe leve pelo mouse. Seguro em headless.
- **Escaramuça / Resistência** (`menu_skirmish.gd`, `menu_player_row.gd`, `menu_map_preview.gd`): mapas de `GameDB` (sem `campo_treino`) com prévia esquemática (bases coloridas por slot, recursos, expansões, pontos de controle, obstáculos, caixas), modo, número de jogadores (padrão pelo `recommended`), linhas de jogador (nome, Humano/IA, dificuldade, facção + Aleatória, comandante com dica de passiva/poderes, equipe, cor sem repetição), recursos iniciais (valores lidos de `Balance.START_RES`), névoa, "Assistir IA vs IA". Resistência: aliados IA (até 3 jogadores), facção da horda, 8/12/16 ondas. Botão Iniciar desabilitado com mensagem de erro quando inválido.
- **Montagem/validação** (`menu_match.gd`, classe `MenuMatch`): `validate(cfg)`, `apply(cfg)` (faz `MatchConfig.reset_default()` e preenche tudo, `match_seed` aleatório), `tutorial_cfg()`.
- **Tutorial**: `campo_treino`, modo `tutorial`, P0 humano CET (1º comandante), P1 IA CX "passivo", recursos normais.
- **Codex** (`menu_codex.gd`, `menu_model_view.gd`): Facções (lore, mecânica, cores), Unidades (HP/escudo, dano, DPS, alcance, velocidade, custo, pop, classe, papel, bônus, habilidade, counters), Prédios (inclui base e torreta), Comandantes e poderes, "Como jogar" (controles do §7, diagrama pedra-papel-tesoura com multiplicadores de `CombatRules`). Modelo 3D giratório ao lado. Tudo vindo de `GameDB`.
- **Configurações** (`menu_settings.gd` = `SettingsPanel`): volumes, tela cheia, rolagem pelas bordas, velocidade da câmera, barras de vida, tremor; aplica ao vivo (`Settings.apply()`), salva ao fechar (`save_settings()`), emite `closed`; "Restaurar padrões".
- **Créditos** (`menu_credits.gd`).

## API extra pública
- `Main.build_match_config(kind, cfg := {}) -> Array[String]` (kind: skirmish|survival|tutorial; não troca de cena; retorna erros), `Main.show_screen(nome, instantaneo)`, `Main.start_match(cfg)`, `Main.start_tutorial()`, `Main.change_scene_enabled` (false = só preenche MatchConfig).
- `MenuMatch.validate/apply/tutorial_cfg/selectable_maps/skirmish_modes/default_player_count`.
- `SettingsPanel.close_text` (texto do botão de fechar), `request_back()`, `focus_first()`, `refresh_from_settings()`.
- `MenuPlayerRow.commander_tooltip(fid, cd)` (estático).

## Suposições sobre outros módulos
- `Game.tscn` lê `MatchConfig` em `setup_match()`; `MatchConfig.start_index` = índice do slot (slot i → `start_sites[i]`).
- `Settings` expõe as variáveis documentadas e `apply()/save_settings()`; `Sfx.play_ui` aceita `ui_click`, `ui_hover`, `ui_error`, `ui_open`.
- `UITheme.build_theme()` e `UITheme.panel_style()` estão implementados.

## Pedidos para outros módulos
- Nenhum bloqueante. Sugestão (ui-hud): o menu de pausa pode instanciar `SettingsPanel` (`close_text = "Voltar ao jogo"`) e voltar ao menu com `get_tree().change_scene_to_file("res://scenes/core/Main.tscn")`.

## Problemas conhecidos
- Ao encerrar o teste headless o Godot avisa "ObjectDB instances leaked" (modelos/shaders de autoload ainda vivos ao sair); sem impacto.
- Rótulos do diagrama pedra-papel-tesoura podem encostar levemente nas setas em resoluções pequenas.

## Como testei
- `bash tools/check.sh` (compilação + dados): 0 falhas.
- `godot --headless --path . --quit-after 900 res://tests/ui_menus_smoke.tscn`: 200 verificações, 0 falhas (abre todas as telas, monta/valida configs de Escaramuça para todos os mapas/modos, 4 jogadores, espectador, aleatório, Resistência, Tutorial, todas as páginas do Codex, SettingsPanel).
- `tests/ui_menus_shots.tscn` (janela real, `-- --out=<pasta>`) gera capturas de cada tela; conferidas visualmente (1600x900).
