# Game Design Document (GDD) v2 — Operação Orbital

> Documento de design do jogo final. As tabelas de unidades, prédios e poderes são geradas a partir dos dados reais
> (`scripts/data/`) por `tools/content_gdd.py`; em caso de divergência, **os dados vencem**.
> Contrato técnico: `docs/ARCHITECTURE.md`. Todo o conteúdo (nomes, facções, personagens, arte, textos) é 100% original.

## 1. Visão geral

**Operação Orbital** é um RTS tático de ficção científica pensado para jogar com mouse e teclado com a fluidez de um
RTS de console: sem micro-gerenciamento de trabalhadores, com **bases de slots fixos** controladas por um **menu radial**,
**contrapontos pedra-papel-tesoura** claros e **Poderes de Líder** que viram o jogo. Câmera alta (visão de cima), unidades
legíveis, partidas de **12 a 20 minutos** contra a IA.

O ano é 2187. A colônia de Kepler-IV parou de responder e três forças desceram ao mesmo tempo para reivindicá-la:
o **Comando Expedicionário Terrestre (CET)**, o **Coletivo Xenotécnico (CX)** e a **Vanguarda Sintética (VS)**.

### Pilares

1. **Decisão acima de cliques.** A economia é simples (dois recursos, prédios em slots); o jogador gasta atenção em
   composição de exército, posicionamento e uso de poderes.
2. **Contra-jogo legível.** Toda unidade tem um nicho e uma resposta, descritos no próprio cartão da unidade ("Forte
   contra… Fraco contra…").
3. **Facções assimétricas.** Cada facção joga de forma diferente (reparo, escudos, sinergia), mas o custo-benefício geral
   é equivalente (ver §10).
4. **Ritmo.** Primeiro contato aos 2–3 min, base nível 2 por volta dos 5–7 min, poder supremo no fim.
5. **Clareza e feedback.** Sons, efeitos, notificações e silhuetas legíveis de cima; nenhum texto ambíguo.

### Modos de jogo

| Modo | Objetivo |
|---|---|
| **Aniquilação** | Destrua todas as bases inimigas. A última equipe de pé vence. |
| **Dominação** | Controle os pontos de controle para somar pontos (meta de 600); vence a primeira equipe a atingir a meta, ou por aniquilação. |
| **Resistência** | Cooperativo contra ondas crescentes de invasores (12 ondas; a primeira aos 90 s, depois a cada 70 s). Recompensa de recursos entre ondas. |
| **Tutorial** | Operação guiada no Campo de Treinamento: câmera, seleção, construção, produção, captura, Poderes de Líder e destruição do posto inimigo (IA passiva). |

Partidas: 1v1, 2v2 e todos contra todos (até 4 jogadores) contra IA em quatro dificuldades (Fácil, Normal, Difícil, Brutal;
a Brutal recebe bônus de renda; "Passivo" é exclusiva do tutorial).

## 2. Direção visual

- Estilo *stylized hard-surface PBR*: chanfros, placas e frisos emissivos; silhuetas fortes para leitura de cima.
- Escala: 1 unidade Godot = 1 metro. Infantaria ~1,8 m, veículos leves ~3,5 m, pesados 5,5–7 m, aeronaves 5–9 m,
  prédio em plataforma de 8 m, base de ~14 m de diâmetro.
- **CET**: oliva e aço com detalhes âmbar. **CX**: violeta escuro, cerâmica perolada, cristais magenta.
  **VS**: cerâmica branca, grafite e luzes douradas/verdes. Materiais `TeamPaint`/`TeamGlow` recebem a cor do jogador.
- Biomas: deserto, gelo, vulcânico, selva alienígena e lunar, cada um com terreno procedural próprio.

## 3. Loop principal

1. **Abertura (0–2 min):** a base central gera renda passiva. Construa um Depósito e um Reator, depois um Quartel.
   Esquadrões iniciais capturam o ponto de recurso mais próximo.
2. **Expansão (2–6 min):** capture nós de recurso, construa Garagem/Hangar, tome uma expansão e escaramuce pelos pontos
   do meio. Primeiro Poder de Líder liberado desde o início.
3. **Tecnologia (5–10 min):** suba a base ao nível 2 (5º slot, unidades avançadas, poder de tier 3), melhore os
   prédios para o tier 2 e pesquise melhorias no Arsenal.
4. **Decisão (10–20 min):** base nível 3 (6º slot, **Poder Supremo**), composição final, ataque combinado e defesa
   com torretas e poderes.

## 4. Economia e bases

### 4.1 Recursos

- **Suprimentos (S)** e **Energia (E)**. Energia custa mais caro de produzir, mas libera tecnologia, unidades avançadas e
  **paga os Poderes de Líder**.
- **Renda passiva por segundo** = base (por nível) + prédios econômicos (tier 2 rende mais) + nós de recurso capturados
  (suprimento +3 S/s, energia +2 E/s, ponto de controle +1 S e +0,5 E/s) + caixas de suprimento (instantâneo: 100 S + 25 E,
  surgem a cada 30 s, até 6 no mapa).
- Recursos iniciais (menu de escaramuça): Baixo 300 S/60 E, **Normal 600 S/150 E**, Alto 1500 S/500 E.
- Dificuldades da IA alteram a renda: Fácil ×0,8, Normal ×1, Difícil ×1,15, Brutal ×1,35.

### 4.2 Base e slots (menu radial)

- A **Base Central** tem 4 slots de prédio no nível 1, 5 no nível 2 e 6 no nível 3, mais **2 slots de torreta**.
  Subir de nível custa recursos e tempo, aumenta população máxima e renda e dá **+1 Ponto de Líder**.
- Prédios: **Depósito** (suprimentos), **Reator** (energia), **Quartel** (infantaria), **Garagem** (veículos),
  **Hangar** (aeronaves, exige base nível 2) e **Arsenal** (pesquisa; um por jogador). Melhoria de **tier 2** em cada prédio:
  desbloqueia unidades T2 (produção) ou renda maior (economia).
- Reciclar um prédio devolve 50% do custo. Destruir a base destrói seus prédios.
- **Expansões:** bases menores em locais fixos do mapa (exigem uma unidade própria por perto). Custam 500 S (CET),
  dão 3 ou 4 slots (níveis 1–2), renda extra e +10 de população.
- **População:** 40/60/80 conforme o nível da base, +10 por expansão, teto absoluto 120.

### 4.3 Veterania e Pontos de Líder

- Unidades ganham XP pelo valor do que abatem: até 3 divisas (+10% de dano e vida por nível; marcos em 150/400/900).
- **Pontos de Líder (LP):** começa com 1, +1 a cada 90 s, +1 a cada 700 de valor abatido e +1 ao subir a base ao nível 2 e 3.
  LP desbloqueiam poderes; a energia e a recarga controlam o uso.

## 5. Combate

### 5.1 Pedra-papel-tesoura

```mermaid
flowchart LR
    INF["Infantaria"] -- "1,5x" --> AER["Aeronaves"]
    AER -- "1,5x" --> VEI["Veículos"]
    VEI -- "1,5x" --> INF
```

- Infantaria causa 1,5× em aeronaves e 0,7× em veículos; Veículos 1,5× em infantaria e 0,7× em aeronaves; Aeronaves 1,5× em
  veículos e 0,7× em infantaria. Veículos causam 1,25× em estruturas.
- **Especialistas** quebram a regra via `bonus_vs`: Lança-Mísseis, Caçadores de Plasma e Lanceiros Fotônicos (infantaria
  anti-blindado, ×4 contra veículos), artilharia (×1,2 em prédios), bombardeiros (×1,3 em prédios).
- **Escudos** absorvem dano antes da vida; plasma e habilidades de "sobrecarga" ignoram escudos. **Armadura** reduz dano percentual.
- Status: atordoamento, dano contínuo, cura contínua, lentidão, buffs e debuffs de dano/velocidade/cadência/alcance.

### 5.2 Mecânicas de facção

| Facção | Mecânica | Efeito |
|---|---|---|
| CET | **Reparo de Campo** | Veículos e estruturas regeneram 1,2% da vida máxima por segundo após 6 s sem dano. Engenheiros consertam mais rápido. |
| CX | **Escudos Regenerativos** | Unidades e estruturas têm escudo que se regenera sozinho fora de combate. |
| VS | **Rede Sináptica + Reciclagem** | +5% de dano por aliado VS a até 12 m (máx. +25%); 25% do custo volta ao caixa quando uma unidade VS morre. |

## 6. Facções

### 6.1 CET — Comando Expedicionário Terrestre

*Robusto e equilibrado.* Veículos e estruturas se reparam sozinhos; a artilharia domina o campo e o poder aéreo decide
batalhas. Fácil de aprender: unidades resistentes, composição previsível. Fraqueza: pouca mobilidade e custo alto de
energia nas unidades avançadas.

{{TABELAS_CET}}

**Melhorias (Arsenal):** Blindagem Composta, Placas Reativas, Munição Perfurante, Cadeia de Suprimentos (T1);
Carregamento Automático, Aviônica Avançada, Sistemas de Torreta, Nanoblindagem (T2).
**Torreta Sentinela** (metralhadora, ar e solo) com melhoria II.

**Comandantes**

- **Marechal Helena Duarte — Logística Orbital:** construções e melhorias de base 20% mais rápidas. Apoio e reforços.
- **Coronel Ícaro Vasquez — Supremacia Aérea:** aeronaves com 15% mais vida. Bombardeios e contramedidas.

### 6.2 CX — Coletivo Xenotécnico

*Elite, cara e veloz.* Poucas unidades, muito resistentes graças aos escudos regenerativos; enxames corpo a corpo rápidos,
plasma que atravessa escudos e poderes de teletransporte e atordoamento. Fraqueza: sem reparo (os escudos precisam de
trégua para voltar) e infantaria de corpo a corpo vulnerável a artilharia e fogo em área.

{{TABELAS_CX}}

**Melhorias (Câmara de Ascensão):** Matriz de Escudos, Lâminas Monomoleculares, Campos Antigravitacionais, Ressonância de
Energia (T1); Foco Plasmático, Síntese Acelerada, Blindagem Fásica, Sobrecarga de Cristais (T2).
**Pilar de Plasma** como torreta, com melhoria II.

**Comandantes**

- **Arconte Vael'Shira — Domínio Psiônico:** escudos de todas as unidades e estruturas 20% maiores. Teletransporte, barreiras, supressão e a Lança Estelar.
- **Progenitora Ixa — Enxame Biotecnológico:** infantaria 15% mais veloz. Esporos, ninhadas temporárias, frenesi coletivo e eclosão.

### 6.3 VS — Vanguarda Sintética

*Barata, frágil e coordenada.* Máquinas baratas que lutam em bando: quanto mais unidades juntas, mais forte cada uma, e cada
perda devolve parte do custo. Drones invocados, feixes de luz e engenharia autônoma. Fraqueza: unidades isoladas ou
dispersas perdem a sinergia e morrem rápido.

{{TABELAS_VS}}

Unidades invocadas (não produzidas): **Drone de Ataque** (aeronave temporária, liberada pelo Enxameador ou por poder) e
**Torre Fantasma** (estrutura holográfica temporária, 40 s, invocada por poder).

**Melhorias (Núcleo de Pesquisa):** Algoritmos de Mira, Placas Nanocerâmicas, Servomotores, Extratores Otimizados (T1);
Óptica Fotônica, Fundição Eficiente, Núcleos Superaquecidos, Estruturas Reforçadas (T2).
**Obelisco Defensor** como torreta, com melhoria II.

**Comandantes**

- **Núcleo PRIME-7 — Protocolos de Guerra:** todas as unidades causam 10% mais dano. Enxame de drones, sobrecarga de rede, contenção e o Pulso Ômega.
- **Arquiteta SOL-9 — Engenharia Autônoma:** estruturas e torretas com 25% mais vida. Torre Fantasma, nanoforja, reforços e o Desintegrador Orbital.

## 7. Poderes de Líder

Cada comandante tem **4 poderes**, em ordem de tier: **tier 1** (1 LP, base nível 1), **tier 2** (1 LP), **tier 3**
(2 LP, base nível 2) e **Supremo** (3 LP, exige base nível 3). Cada poder consome **Energia** e tem **recarga** própria;
uso por mira no mapa (atalhos F1–F4 ou painel). Efeitos disponíveis:

| Tipo | Exemplos |
|---|---|
| Revelação | Reconhecimento Orbital |
| Ataque em área | Passagem de Ataque, Bombardeio em Tapete, Tempestade de Mísseis, Enxame de Drones |
| Feixe controlável | Feixe Satelital, Lança Estelar, Desintegrador Orbital |
| Zona de cura | Nuvem de Nanorreparo, Nanoforja |
| Zona de reforço/enfraquecimento | Contramedidas, Barreira Psiônica, Frenesi Coletivo, Sobrecarga de Rede, Campo de Contenção |
| Zona de atordoamento | Supressão Mental, Pulso Ômega |
| Dano contínuo | Nuvem de Esporos |
| Invocação | Cápsulas de Reforço, Ninhada Voraz, Eclosão, Torre Fantasma, Reforços Autônomos |
| Teletransporte | Fenda Dimensional |

## 8. Mapas

Todos simétricos (justos), com áreas livres de 28 m nas bases e 22 m nas expansões, obstáculos que formam corredores,
gargalos e flancos sem bloquear o acesso, pontos de recurso perto da base e disputados no centro, pontos de controle,
caixas de suprimento e pontos de invasão para o modo Resistência. Validação automática (`tests/content_maps.tscn`):
folgas, simetria e alcançabilidade (flood fill).

| Mapa | Tamanho | Jogadores | Bioma | Característica |
|---|---|---|---|---|
| **Cratera Kepler** | 240×240 | 2 | Deserto | Anel de penhascos com quatro entradas em volta da cratera central; as bases ficam em cantos opostos. Equilibrado, ideal para 1v1. |
| **Platô Ferrugem** | 240×240 | 2 | Vulcânico | Platô aberto cortado por barreiras centrais; muitos nós de recurso e flancos largos que premiam mobilidade. |
| **Vale de Thule** | 320×320 | 4 | Gelo | Quatro bases nos cantos, passagens em cruz e um centro rico em recursos e cristais, fortemente disputado. |
| **Selva de Kaeli** | 320×320 | 4 | Selva alienígena | Bases nas bordas, vegetação densa formando trilhas e quatro expansões centrais em cruz. |
| **Campo de Treinamento** | 200×200 | 2 (tutorial) | Lunar | Terreno aberto: jogador a oeste, posto avançado inimigo passivo a leste, recursos pelo caminho. |

## 9. Controles e interface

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

A interface mostra recursos e população, painel de seleção com habilidades, menu radial de construção/produção,
minimapa com névoa de guerra, painel de Poderes de Líder e notificações com som ("Base sob ataque", "Pesquisa concluída").

## 10. Balanceamento

Ferramenta: `tests/content_balance.tscn` (`-- --matrix` imprime a matriz de confrontos). Métrica por unidade:
**poder = DPS × vida efetiva ÷ custo²** (lei quadrada de Lanchester), calculado contra cada classe alvo e com um orçamento
igual em cada confronto. Heurísticas: VS +15% de dano (sinergia média) e −10% de custo efetivo (reciclagem);
CET veículos +5% de vida efetiva (reparo de campo). As unidades de mesma função ficam dentro de ±15% entre facções;
os especialistas têm poder 2–3× maior contra seu alvo e muito menor contra o resto. Constantes globais em
`scripts/data/balance.gd`.

## 11. Estrutura técnica (resumo)

Godot 4.7 / GDScript. Simulação dirigida pelo `Game` (sem física própria nas entidades); dados 100% em
`scripts/data/` (facções, mapas, balanceamento) lidos pelo autoload `GameDB`; comandos (`Commands.*`) idênticos para humano e
IA; modos em `ModeController`; poderes em `PowersSystem`; IA em `AIDirector` (construção, composição por contra-jogo,
ataques em ondas, pesquisa e poderes). Modelos 3D gerados no Blender e exportados em GLB, com fallback procedural.
Detalhes e contratos em `docs/ARCHITECTURE.md`.
