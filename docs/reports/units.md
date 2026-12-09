# Relatório — agente `units`

Arquivos: `scripts/entities/Unit.gd`, `scripts/entities/UnitAbilities.gd`, `tests/units_test.gd/.tscn`.

## O que foi construído

**Unit.gd**
- `setup_unit` / `refresh_stats`: stats com mods do dono (hp, speed, range, vision, shield, armor_add, cooldown, damage), escudo CX, reparo de campo CET (`Balance.CET_FIELD_REPAIR`), aéreas (`is_air`, `fly_height`), arma copiada (deep copy) com mods de alcance, modelo via `Models.create_unit_visual` com `model_scale`. `refresh_stats` mantém a proporção de vida.
- Ordens IDLE, MOVE, ATTACK_MOVE, ATTACK, HOLD, CAPTURE e ABILITY, mais fila com Shift (`order_queue`, máx. 16).
- Terrestres: `pathfinder.find_path` com repath limitado (orçamento por frame), parada graciosa perto de destino inalcançável, aceleração e giro suaves, separação de aliados (empurrão leve de inimigos) por `game.query_radius`, desvio lateral quando travado.
- Aéreas: voo reto na altura `fly_height`, inclinação, oscilação de pairar, separação entre aéreas, órbita/strafe em volta do alvo.
- Mira automática a cada ~0,3 s, escalonada por `entity_id`. Prefere alvos que a unidade counteia (RPS), ameaças recentes e proximidade; prédios pesam mais. Coleira (leash) em volta de `guard_pos`, com retorno ao posto. HOLD nunca se move. ATTACK persegue o alvo explícito, inclusive estruturas lembradas sob névoa.
- Armas: alcance + raios, `min_range`, checagem de mira (corpo/torreta), `attack_cd` com mods e status, dano com `get_damage_mult` e fator de esquadrão (0,4 + 0,6 × fração viva), `effects.fire` com bocas plausíveis (peito do membro vivo, frente da torreta, nariz da aeronave).
- `get_damage_mult` (mods do dono, veterania, status, deploy, sinergia VS recalculada ~1/s), veterania via `add_xp` (`Balance.VET_XP`, `VET_HP`, texto flutuante), `get_dps_vs`, `get_power_rating`.
- Deploy (alterna; ordem de mover desfaz; imóvel, alcance × `range_mult`, dano × `damage_mult`), unidades temporárias (`temporary_left`), drones que seguem o portador.
- Animação visual (pula quando headless ou fora da visão local): esquadrões em formação com membros sumindo conforme a vida cai, balanço ao andar, giro para o alvo; veículos com corpo girando para o movimento, torreta para o alvo e recuo; aeronaves com bank/pitch e hover; atordoado balança.

**UnitAbilities.gd** (helper estático, `class_name UnitAbilities`) — os 12 tipos de habilidade do §6.6: `aoe_damage`, `single_shot`, `cone_damage`, `salvo`, `self_buff`, `emp_pulse`, `aura_buff`, `heal_pulse`, `blink`, `spawn_drones`, `beam_channel` e `deploy_mode` (tratado em Unit). Visuais e sons pela API de Effects (launch, explosion, shockwave, beam, cone, zone, teleport_flash, floating_text) e `Sfx.play("ability")`. Dano via `CombatRules.damage_area` / `Entity.take_damage` / `apply_status`. Habilidades nunca são lançadas automaticamente pela unidade.

`use_ability` retorna `{"ok","reason"}` com os motivos "Habilidade em recarga", "Fora de alcance" e "Alvo inválido". Habilidade com alvo fora de alcance faz a unidade andar até o alcance e lançar (Order.ABILITY). `beam_channel` canaliza até acabar, ser atordoado, o alvo passar de alcance × 1,2 ou chegar nova ordem.

## API pública extra
- `Unit.order_move/order_attack/order_stop/order_hold/order_capture`, `is_idle`, `is_moving`, `has_ability`, `can_use_ability`, `ability_target_type`, `get_ability_cooldown_ratio`, `end_channel`, `look_at_pos`, `teleport_to`, `toggle_deploy`, `can_attack`, `get_attack_range`, `get_squad_factor`, `get_squad_alive`, `get_attack_interval`, `get_muzzle`.
- Diagnóstico de desempenho (só testes): `Unit.prof_enabled`, `Unit.prof_usec`, `Unit.prof_parts`.
- `UnitAbilities.*` (estático): `resolve`, `cast`, `is_in_range`, `enemies_in`, `allies_in`, `tick`.

## Suposições sobre outros módulos
- `Game.spatial.query_into`, `game.query_radius`, `game.find_nearest_enemy`, `game.pathfinder.find_path`, `game.fog.is_entity_visible_to_team`, `game.is_visible_to`, `game.spawn_unit(owner, id, pos, facing, false, duration)` e `game.effects.*` conforme o contrato.
- Dano de habilidade não aplica RPS (`atk_class = -1`); os números do conteúdo valem como escritos.

## Pedidos para outros módulos
- content: `GameDB: mapa inválido ou ausente: res://scripts/data/maps/map_campo_treino.gd` aparece no carregamento (não é deste módulo).
- `tests/input_probe.gd` não compila (`Input.get_mouse_position` não existe). Pertence ao agente de UI/input.
- `AIDirector.gd` ainda é stub, então o `automatch` fica parado (sem construção nem ataque). Não foi possível validar uma partida IA vs IA completa.

## Problemas conhecidos
- Com 141 unidades vivas em combate denso, o tick de unidades custa ~12 ms em headless debug com profiling ligado. O maior custo é a mira (`_acquire`, ~3,5 ms) e a separação (~2,5 ms). Está dentro do limite do teste (< 16 ms), mas sem muita folga em debug; em release deve sobrar.
- As animações visuais (esquadrão, torreta, bank) não puderam ser conferidas em headless. Foram implementadas com cuidado, mas precisam de uma olhada com renderização.

## Como foi testado
- `tests/units_test.tscn`: 148 verificações, 0 falhas. Cobre atributos e mods, movimento, desvio de obstáculos, fila e HOLD, combate e RPS, perda de membros do esquadrão, aeronaves, as 12 habilidades de todas as facções (incluindo "fora de alcance → Order.ABILITY"), captura, temporárias, veterania e sinergia VS, e desempenho com 300 unidades.
  Comando: `godot --headless --path . --quit-after 3000 res://tests/units_test.tscn`
- `core_game_logic` (132), `core_game_stress` e `buildings_basic` (77) passam sem erros de Unit.
- `bash tools/check.sh --no-import`: nenhuma falha nos arquivos deste módulo.
