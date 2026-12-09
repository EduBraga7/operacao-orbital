# Relatório — models-lib

Status: CONCLUÍDO.

## O que foi feito
- `scripts/autoload/Models.gd` (autoload, sem class_name): carga de GLB com cache de `PackedScene`
  (`res://assets/models/<facção>/<model_id>.glb`, props em `props/`), fallback procedural para tudo, cor de time
  (materiais `TeamPaint` = albedo, `TeamGlow` = emissão; duplicados e cacheados por (material, cor)), esquadrões de
  infantaria (`Member0..N-1` + meta `members`), `set_visual_tier` (`T2_*`/`T3_*`), `set_construction_look`
  (shader holográfico com varredura/corte por altura, tingido pelo time, materiais originais restaurados em 1.0),
  `flash` (overlay aditivo curto), `create_prop` (giro/escala determinísticos pela seed + tinta por bioma:
  desert, ice, volcanic com brasa, jungle teal/roxo, lunar).
- `scripts/visual/`: `ModelKit.gd` (malhas/materiais), `ModelBake.gd`, `FallbackUnits.gd`, `FallbackBuildings.gd`,
  `FallbackProps.gd`, `ModelAnimator.gd` (Spin_*/Bob_*; sufixos Fast/Slow/Rev/Big), `construction.gdshader`.
- `tools/blender/build_props.py`: gera os 18 props em `assets/models/props/*.glb` e a folha `docs/art/props_sheet.png`.
- Testes: `tests/models_basic.tscn` (headless, ~485 visuais, ~1600 verificações), `tests/models_preview.tscn`
  (render, NÃO usar --headless), `tests/models_roster.gd` (tabela de unidades).

## Como regenerar
- Props: `"/c/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup --python tools/blender/build_props.py`
  (opções após `--`: `--only a,b`, `--no-sheet`, `--sheet-only`). Depois `bash tools/check.sh`.
- Teste: `godot --headless --path . --quit-after 900 res://tests/models_basic.tscn` (saída: "0 falhas").
- Vitrine: `godot --path . res://tests/models_preview.tscn -- --set=props --biome=volcanic --out=docs/art/x.png`
  (sets: units_<f>, buildings_<f>, misc, props; `--glb=0` força fallbacks).

## Convenções
- Frente = +Z (Godot); origem no chão (aeronaves: centro do corpo); metros.
- Materiais dos props por nome: `Rock`, `RockTop`, `RockVein`, `Crystal`, `Plant`, `PlantGlow`, `Metal`, `MetalDark`,
  `Hazard`, `TeamGlow`/`TeamPaint` (capturas, caixa, expansão — a cor do dono entra via `apply_team_color`).
- Extras da API Models: `use_glb`, `animate` (desligado em headless), `model_source(root)`, `has_glb(path)`,
  `attach_animator(root, force)`, `faction_color(id)`.
- Fallbacks têm nó `Turret` nos tanques/artilharia/colosso/monólito e `Head` nas torretas; bases têm `T2_*`/`T3_*`.

## Problemas conhecidos
- `tests/input_probe.gd` não compila (`get_mouse_position` estático) — arquivo de outro agente.
- Os GLBs de facção (art-cet/cx/vs) ainda não existiam na última verificação; os fallbacks cobrem tudo.
- Em render, anéis `TeamGlow` neutros aparecem brancos até o dono ser definido (esperado).

## Pedidos para outros módulos
- input/arquiteto: corrigir `tests/input_probe.gd` (falha em CompileAll).
- world-nav: `cliff_a` tem 30 m no eixo X local; escalar só nesse eixo (comprimento) ou girar pela `rot` do mapa.
