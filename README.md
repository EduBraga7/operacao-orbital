<div align="center">

# OPERAÇÃO ORBITAL

**RTS tático de ficção científica, feito em Godot 4 — totalmente em português do Brasil.**

Três facções. Uma órbita. Nenhuma trégua.

![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?logo=godotengine&logoColor=white)
![GDScript](https://img.shields.io/badge/GDScript-estrito-355570)
![Plataforma](https://img.shields.io/badge/plataforma-Windows-0f1b2d)
![Idioma](https://img.shields.io/badge/idioma-pt--BR-2f6f4f)
![Status](https://img.shields.io/badge/status-acesso%20antecipado-c98a2b)

![Menu principal](docs/art/menu_v2/menu_principal.png)

</div>

---

## Sobre o jogo

O ano é **2187**. A colônia de Kepler-IV parou de responder e três forças desceram ao mesmo tempo para reivindicá-la.

**Operação Orbital** é um RTS pensado para a fluidez de um RTS de console, jogado com mouse e teclado:
sem micro-gerenciamento de trabalhadores, com **bases de slots fixos** controladas por um **menu radial**,
**contrapontos pedra-papel-tesoura** claros e **Poderes de Líder** capazes de virar a partida.
Partidas de **12 a 20 minutos** contra a IA.

### Pilares de design

| | |
|---|---|
| **Decisão acima de cliques** | Economia de dois recursos e prédios em slots; a atenção vai para composição, posicionamento e poderes. |
| **Contra-jogo legível** | Toda unidade tem um nicho e uma resposta, descritos no próprio cartão ("Forte contra… Fraco contra…"). |
| **Facções assimétricas** | Reparo, escudos e sinergia: estilos diferentes com custo-benefício equivalente. |
| **Ritmo** | Primeiro contato aos 2–3 min, base nível 2 aos 5–7 min, Poder Supremo no fim. |
| **Clareza** | Sons, efeitos, avisos e silhuetas legíveis de cima; nenhum texto ambíguo. |

## Destaques

- **3 facções jogáveis** com unidades, prédios, comandantes e mecânicas próprias
  - **CET** — Comando Expedicionário Terrestre: exército robusto e versátil, com *Reparo de Campo*, artilharia e poder aéreo.
  - **CX** — Coletivo Xenotécnico: elite cara e poderosa, com *Escudos Regenerativos*, enxames e plasma.
  - **VS** — Vanguarda Sintética: máquinas baratas que lutam em bando, com *Rede Sináptica e Reciclagem*.
- **4 modos**: Aniquilação, Dominação, Resistência (cooperativo contra ondas) e Tutorial guiado.
- **Até 4 jogadores** (1v1, 2v2, todos contra todos) contra IA em **4 dificuldades**, incluindo modo espectador IA × IA.
- **5 mapas** em biomas distintos — deserto, gelo, vulcânico, selva alienígena e campo de treinamento.
- **Poderes de Líder** por comandante, com Poder Supremo no nível máximo da base.
- **Codex** completo dentro do jogo: facções, unidades, prédios, comandantes e guia de controles.
- **Interface "sci-fi heroico limpo"**: menu principal com key art 3D renderizada em tempo real, tipografia
  Saira + Inter, HUD de cantos sobre degradês e ícones vetoriais.

## Capturas

| Configuração de partida | Codex |
|---|---|
| ![Escaramuça](docs/art/menu_v2/tela_skirmish.png) | ![Codex](docs/art/menu_v2/tela_codex_units.png) |
| **HUD em partida** | **Menu contextual da base** |
| ![HUD](docs/art/menu_v2/hud_2_unidades.png) | ![Menu radial](docs/art/menu_v2/hud_3_radial.png) |

## Como jogar

### Requisitos

- Windows 10/11 com GPU compatível com **Vulkan** (renderizador Forward+).
- [Godot Engine **4.7**](https://godotengine.org/download) (versão padrão, não a .NET).

### Executar

```powershell
git clone https://github.com/EduBraga7/operacao-orbital.git
cd operacao-orbital
.\Jogar.bat
```

O `Jogar.bat` procura o Godot no `PATH` ou na instalação do WinGet. Alternativa: abra o `project.godot` no editor e
pressione **F5**. Na primeira abertura o Godot importa os assets (leva alguns segundos).

### Controles

| Ação | Comando |
|---|---|
| Selecionar / adicionar à seleção | Clique esquerdo ou arrastar / Shift |
| Selecionar o mesmo tipo na tela | Duplo clique ou Ctrl + clique |
| Todo o exército | Ctrl + A |
| Mover / atacar / capturar | Clique direito |
| Ataque em marcha | F + clique esquerdo ou Ctrl + clique direito |
| Parar / manter posição | X / H |
| Habilidade da unidade | R |
| Grupos de controle | Ctrl + 1..9 salva · 1..9 seleciona (2× centraliza) |
| Poderes de Líder | F1..F4 |
| Câmera | WASD/setas, bordas da tela, botão do meio · roda = zoom · Q/E giram |
| Menu da base | Clique esquerdo na base, slot ou prédio |
| Ponto de reunião | Base selecionada + clique direito |
| Base principal / último alerta | Home ou Backspace / Espaço |
| Pausa | P / Esc |

## Estrutura do projeto

```
operacao-orbital/
├── assets/          # Modelos GLB, áudio, fontes, ícones, materiais e shaders
├── docs/            # GDD, arquitetura, direção de arte, relatórios e capturas
├── scenes/          # Cenas principais (Main, Game)
├── scripts/
│   ├── ai/          # IA dos oponentes (economia, exército, alvos)
│   ├── autoload/    # GameDB, MatchConfig, EventBus, Models, Sfx, Settings
│   ├── core/        # Game, regras de modo, construção de mapas, comandos
│   ├── data/        # Facções, mapas, balanceamento e modos (fonte da verdade do conteúdo)
│   ├── entities/    # Unidades, prédios, bases, pontos de captura
│   ├── systems/     # Combate, pathfinding, grade espacial, efeitos
│   └── ui/          # Menus (menu_*), HUD (hud_*), tema e componentes
├── tests/           # Testes automatizados e capturas de tela
└── tools/           # Verificação, partidas automáticas, pipeline Blender e de áudio
```

Documentação técnica:

- [`docs/GDD.md`](docs/GDD.md) — Game Design Document (tabelas geradas a partir dos dados reais).
- [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) — contrato técnico, esquemas de dados e regras de código.
- [`docs/art/DIRECAO_DE_ARTE.md`](docs/art/DIRECAO_DE_ARTE.md) — direção de arte e prompts de conceito.

## Desenvolvimento

O projeto usa **GDScript com tipagem estrita** (avisos de inferência tratados como erro) e roda **headless** para
testes. A partir do Git Bash:

```bash
# Importa assets, compila todos os scripts e valida os dados de conteúdo
bash tools/check.sh

# Só compila (mais rápido)
bash tools/check.sh --no-import

# Partida IA × IA headless para validar balanceamento
bash tools/automatch.sh --players=cet,cx --diff=normal --map=cratera_kepler --max-time=1500

# Testes de fumaça da interface
godot --headless --path . --quit-after 900 res://tests/ui_menus_smoke.tscn
godot --headless --path . res://tests/ui_hud_smoke.tscn
```

### Pipeline de arte

- Modelos gerados por script no **Blender 5** (`tools/blender/`) e exportados como GLB para `assets/models/`.
- Materiais `TeamPaint` / `TeamGlow` recebem a cor do jogador em tempo de execução.
- Ícones do HUD: SVG do Tabler convertidos em PNG por `tools/icons/bake_hud_icons.gd`.

## Créditos e licenças de terceiros

| Recurso | Autor | Licença |
|---|---|---|
| Motor | [Godot Engine](https://godotengine.org) | MIT |
| Fontes Saira e Inter | Omnibus-Type · Rasmus Andersson | SIL Open Font License 1.1 ([`assets/fonts`](assets/fonts)) |
| Ícones do HUD | [Tabler Icons](https://tabler.io/icons) | MIT ([`assets/icons/hud/LICENSE_tabler.txt`](assets/icons/hud/LICENSE_tabler.txt)) |

Todo o conteúdo do jogo — facções, personagens, mapas, nomes, textos e arte — é **original**.

---

<div align="center">
<sub>© 2026 Operação Orbital · Feito com carinho para quem ama estratégia em tempo real.</sub>
</div>
