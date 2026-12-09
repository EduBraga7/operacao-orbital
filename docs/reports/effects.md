# Relatório — módulo effects

Arquivos próprios: `scripts/systems/Effects.gd`, `scripts/systems/fx_particles.gd`, `assets/materials/fx_*.gdshader`
(`beam`, `body`, `glow`, `particle`, `ring`, `smoke`, `zone`), `tests/effects_logic.{gd,tscn}`.

## O que foi construído

- **fire()**: hitscan (`bullet`, `laser`, `beam`, `flame`, `melee`) aplica `CombatRules.apply_hit` na hora; projéteis
  (`plasma`, `rocket`, `missile` guiado, `shell`, `artillery` em arco alto) são simulados no `_physics_process` do próprio
  Effects (passo fixo, funciona headless) e aplicam o dano no impacto, exatamente uma vez. `atk_owner`/`atk_class` são
  capturados no disparo (atacante pode ser liberado depois); se o alvo morreu em voo, o impacto ocorre na última posição
  e o splash ainda é aplicado. Flash de cano, som mapeado, faísca/explosão proporcional ao splash, bolha de escudo +
  `hit_shield` quando o alvo tinha escudo, `hit_metal` para veículos/prédios.
- **API de poderes/habilidades**: `launch` (rocket, plasma, shell, artillery, grenade, bomb, pod), `explosion`,
  `shockwave`, `beam`, `tracer`, `muzzle_flash`, `hit_spark`, `zone` (anel + preenchimento animados; nó retornado pode
  ser movido/liberado), `orbital_strike` (telegrafia + feixe do céu + explosão grande), `drop_pod` (cápsula com rastro,
  `on_land` chamado exatamente uma vez), `death_effect` (infantaria, veículo com destroço que some, aeronave caindo e
  explodindo, estrutura com multi-explosão + destroços + fumaça + mancha de queimado; sons `death_*`; shake de câmera
  via `game.camera_rig.shake` respeitando `Settings.screen_shake` e distância), `floating_text` (Label3D billboard),
  `order_marker`, `teleport_flash`, `cone`.
- **Identidade de time**: lasers/plasma/feixes misturam a cor do jogador com o visual da facção (CET traçantes/foguetes
  balísticos quentes, CX plasma magenta, VS fótons dourado/verde).
- **Desempenho**: 2 MultiMesh de partículas (aditivo e fumaça) simulados na CPU (`fx_particles.gd`), malhas e materiais
  compartilhados, nós em pool, instance uniforms para cor (nenhum material por efeito), tetos (`MAX_FX`, `MAX_PROJ`,
  `MAX_NODES`, etc.) e LOD automático por ocupação. Visuais/sons são pulados em headless e em posições não visíveis
  ao jogador local (`game.is_visible_to`); o dano NUNCA é pulado.
- **Shaders** pequenos: feixe, anel, zona, brilho, partícula, fumaça, corpo (emissivo).

## API pública extra (além dos stubs)

- `setup(game)`, `reset()` (cancela tudo sem aplicar dano nem chamar callbacks), `debug_stats() -> Dictionary`.
- `launch_ex(origin, target_pos, kind, speed, on_impact, target, arc, color, impact_size)` — como `launch`, com
  controle do tamanho da explosão de impacto (`-1` automático, `0` sem explosão).
- `launch(..., "pod", ...)` converte `on_impact(pos)` em `on_land()` internamente (chamada com `target_pos`).

## Correções desta sessão

- `launch(kind="pod")` passava `on_impact(pos)` direto para `drop_pod` (que chama `on_land()` sem argumentos) -> erro
  "Expected 1 argument(s)". Agora há um adaptador.
- Zona liberada pelo chamador (`queue_free`) agora encerra o efeito interno no mesmo passo
  (`is_queued_for_deletion`), sem ficar pendente na lista.
- Teste ajustado: checagem de limpeza considera manchas de queimado (28 s) quando há janela, e `queue_free` pendente.

## Premissas sobre outros módulos

- `Game`: `get_local_player()`, `is_visible_to(pid, pos)`, `camera_rig` (`RTSCamera.get_focus()`/`shake()`),
  `query_radius`, `are_enemies`; `Entity.get_aim_point()`, `get_player()`, `model`.
- `Sfx.play(name, pos, vol)` com os nomes: `shot_rifle/laser/plasma/rocket/cannon/artillery/flame`, `hit_melee`,
  `hit_metal`, `hit_shield`, `explosion_small/big`, `death_infantry/vehicle/building`, `power_spawn`, `power_strike`,
  `teleport`. Nomes desconhecidos devem ser ignorados silenciosamente pelo Sfx.

## Pedidos para outros módulos

- Nenhum bloqueante. (Observação: na partida `automatch` atual a IA ainda é stub; o tempo de física por tick estava alto
  (80–450 ms) com apenas 20 entidades — não vem do Effects, que em headless não cria visuais; vale investigar no
  Pathfinder/Game.)

## Problemas conhecidos

- Integração real com combate de partida completa não pôde ser exercitada (IA ainda stub nesta rodada); os testes usam
  um `Game` falso mínimo.
- Qualidade visual só validada por ausência de erros de shader/execução com janela (RX 7600, Forward+); não houve
  captura de quadros para revisão artística.

## Como testar

- `bash tools/check.sh --no-import` -> 0 falhas de compilação, 0 erros de dados.
- Headless: `"$GODOT" --headless --path . --quit-after 900 res://tests/effects_logic.tscn` -> `75 verificações, 0 falhas`.
- Com janela (shaders/visuais): `"$GODOT" --path . --resolution 640x360 --quit-after 2000 res://tests/effects_logic.tscn`
  -> `75 verificações, 0 falhas`, sem erros de shader.
- O teste cobre: dano exatamente uma vez por tipo de arma, splash, alvo morto em voo, atacante liberado, callbacks de
  `launch`/`drop_pod`, limite de projéteis (500 disparos), zona, todos os efeitos públicos e `death_effect` por classe.
