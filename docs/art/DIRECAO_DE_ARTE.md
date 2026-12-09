# Direção de Arte — Operação Orbital (v2)

> Problema da v1: parece brinquedo. Cores chapadas e saturadas, materiais todos iguais (plástico liso),
> blocos inteiros na cor do time, chanfros arredondados demais, proporções "gordinhas" e iluminação sem sombra
> de contato (sem SSAO, ambiente de cor única, saturação +8%).

## Pilares
1. **Militar sci-fi com peso.** Máquinas de guerra pesadas, usadas, mantidas em campo. Referência de *tom*: concept art
   industrial/"used future" — chapas soldadas, rebites, blindagem reativa, poeira. Nada de "liso e novo".
2. **Silhueta primeiro, detalhe depois.** A câmera RTS fica a ~40 m: cada unidade precisa ser reconhecível só pela
   silhueta preta. Detalhe pequeno vem de textura/normal map, não de geometria.
3. **Cor do time é sinal, não pintura.** No máximo ~15% da superfície: faixas, insígnias, luzes, painéis de ombreira.
   O resto é a cor da facção (dessaturada).
4. **Materiais contam história.** Três níveis de rugosidade/metal por modelo no mínimo: chapa pintada fosca, metal
   exposto nas bordas (desgaste), borracha/compósito. Sujeira acumulada embaixo e nas reentrâncias.
5. **Valores, não matizes.** Contraste vem de claro/escuro e luz; saturação alta só em luzes emissivas e cor do time.

## Facções
| Facção | Forma | Materiais | Paleta (dessaturada) | Emissivo |
|---|---|---|---|---|
| **CET** — humanos, exército terrestre | Angular, caixas inclinadas, blindagem espaçada, lagartas, antenas | Chapa pintada fosca, aço gasto, lona, borracha | Oliva-acinzentado, cáqui, aço escuro; âmbar de alerta em detalhes | Âmbar quente (faróis), ciano frio (sensores) |
| **CX** — alienígena xenotécnico | Orgânico-cristalino, carapaças, curvas assimétricas, sem rodas (flutua/anda) | Quitina laqueada, cerâmica perolada, cristal translúcido | Violeta-negro, osso, nácar | Magenta/teal pulsante dentro de fendas |
| **VS** — sintéticos | Limpo, modular, painéis flutuantes, juntas expostas, simetria rigorosa | Cerâmica branca acetinada, grafite, ouro escovado | Branco-gelo, grafite, dourado discreto | Verde/dourado em linhas finas |

## Proporções (anti-brinquedo)
- Veículos **mais baixos e largos**: altura do casco ≈ 0,35 × largura. Torres menores e mais achatadas (≈ 45% da largura do casco).
- Canhões finos e longos, não grossos.
- Rodas/lagartas pequenas em relação ao casco, parcialmente cobertas por saias.
- Infantaria com proporção realista (7,5 cabeças), equipamento volumoso, não cabeçudos.
- Chanfros pequenos e duros (2–4 cm), não arredondados.

## Iluminação no Godot (fazer junto com os modelos)
- Ligar SSAO (contato) e, se o desempenho permitir, SSIL leve.
- Luz ambiente vinda do céu (não cor única), saturação 0,95–1,0, contraste 1,1.
- Sol mais baixo e quente, sombras mais nítidas; névoa de altura leve para profundidade.

## Pipeline por modelo
1. **Conceito 2D** (3/4 de cima, fundo neutro, iluminação de estúdio) → aprovação do usuário.
2. **Vista limpa para 3D**: mesma unidade, fundo branco, sem sombra projetada → Hunyuan3D-2mini (forma) ou TripoSR.
3. **Blender**: decimar/retopologizar para o orçamento, separar `Turret`, aplicar materiais `TeamPaint`/`TeamGlow`,
   assar textura (cor + desgaste) e exportar GLB.

## Prompts de conceito (Tanque Titã — CET)
Base comum (anexar a todos):
`game concept art, isometric three-quarter top-down view, single vehicle centered, neutral grey studio background,
soft studio lighting, realistic hard-surface military sci-fi, weathered painted steel, dust and chipped edges,
grounded and heavy, not toy-like, not cartoon, high detail, orthographic feel`

- **A — Pesado clássico:** `heavy main battle tank of a future terrestrial expeditionary army, low wide hull,
  sloped glacis, spaced armor skirts covering tracks, compact flat angular turret, long slim cannon with muzzle brake,
  olive-grey matte paint, khaki tarps and stowage on rear, small amber warning stripes, blue team-color insignia bands`
- **B — Assalto modular:** `heavy assault tank, boxy modular armor blocks bolted on, reactive armor tiles, twin
  exhausts, remote weapon station on turret, sensor mast, olive drab and dark steel, mud on lower hull,
  thin blue team-color stripes`
- **C — Fortaleza de 6 lagartas:** `super-heavy siege tank with two track units per side, tall rear engine block,
  hexagonal turret with thick mantlet, long railgun-like barrel, industrial olive and gunmetal, heavy weathering,
  amber hazard markings, blue team-color panel on turret side`

Vista limpa para 3D (depois de escolher): `same tank, plain white background, three-quarter front view from slightly
above, full vehicle in frame, no shadow, no text, even lighting`

## v3 — Estilo B (decisão 2026-12)
- Estilo RTS estilizado **"chunky"** (referência de tom: *StarCraft 2* / *Dawn of War*).
- Formas grandes e exageradas, placas grossas, poucos detalhes pequenos, silhueta legível a ~40 m.
- Continua valendo: materiais foscos (nada de plástico brilhante), cor do time ≤ 15%, emissivos só em luzes, paletas por facção.
- Proporções: veículos ainda baixos e largos, mas lagartas e canhão podem ser levemente superdimensionados.

Prompt base CET (estilo B):
`stylized sci-fi RTS game unit concept, heavy main battle tank, chunky exaggerated proportions, thick simple armor plates, big readable shapes, low wide hull, oversized chunky tracks partly covered by thick side skirts, compact flat angular turret, long thick cannon with simple muzzle brake, very few small details, hand-painted game art look similar to StarCraft 2 and Warhammer Dawn of War, matte olive-grey paint with worn lighter edges, clean strong silhouette, single vehicle centered, three-quarter front view from slightly above, full vehicle in frame, plain white background, no shadow, no text, even lighting`
