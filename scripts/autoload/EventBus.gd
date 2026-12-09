extends Node
## Autoload "EventBus": sinais globais de jogo. OWNER: arquiteto.
## Quem EMITE cada sinal está indicado; qualquer sistema pode OUVIR.
## Conexões de nós destruídos são removidas automaticamente pelo Godot.

## Game.register_entity
signal entity_spawned(entity: Entity)
## Game.on_entity_died
signal entity_died(entity: Entity, killer: Entity)
## Game.on_entity_damaged (só quando dano > 0)
signal entity_damaged(entity: Entity, amount: float, attacker: Entity)
## Building/BaseHub/Turret ao terminar construção (via Game.on_building_completed)
signal building_completed(entity: Entity)
## Building ao terminar melhoria de tier / BaseHub ao subir de nível
signal building_upgraded(entity: Entity, new_level: int)
## Building ao concluir produção de unidade
signal unit_produced(building: Entity, unit: Entity)
## PlayerState.apply_upgrade
signal research_completed(player_id: int, upgrade_id: String)
## Game.notify — kind: "info" | "good" | "warn" | "alert". player_id -1 = todos.
signal notify(player_id: int, text: String, kind: String, world_pos: Vector3)
## PowersSystem
signal power_used(player_id: int, power_id: String, world_pos: Vector3)
signal power_unlocked(player_id: int, power_id: String)
## PlayerState quando recursos/pop/LP mudam de forma relevante (gasto, reembolso, nível)
signal resources_changed(player_id: int)
## PlayerController
signal selection_changed(selected: Array)
## CapturePoint
signal capture_changed(point: Entity, old_owner: int, new_owner: int)
## Game.defeat_player
signal player_defeated(player_id: int)
## Game.end_match — stats: { player_id: PlayerState.stats, ... }
signal match_ended(winning_team: int, stats: Dictionary)
## Qualquer sistema pode pedir para a câmera local focar uma posição
signal camera_focus_requested(world_pos: Vector3)
## Pings no minimapa (ataques, poderes inimigos, objetivos)
signal minimap_ping(world_pos: Vector3, color: Color)
## ModeController (Resistência: nova onda; Tutorial: novo passo; Dominação: placar)
signal mode_event(kind: String, data: Dictionary)
