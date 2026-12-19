# PursuitBehavior.gd

extends UnitBehavior

class_name PursuitBehavior

func execute_turn(unit: Unit, combat_manager: Node, grid_controller: TileMapLayer) -> void:
	await combat_manager.get_tree().create_timer(0.4).timeout

	if not is_instance_valid(unit):
		combat_manager.end_turn()
		return

	# 1. Look for a Melee Strike action on this unit
	var strike_action: MeleeStrike = null
	for act in unit.get_available_actions():
		if act is MeleeStrike:
			strike_action = act
			break

	# 2. Check if we can attack immediately before moving
	if strike_action and strike_action.can_pay_cost(unit):
		var targets = strike_action.get_valid_targets(unit, grid_controller)
		if not targets.is_empty():
			var target_unit = grid_controller.get_unit_at_cell(targets[0])
			strike_action.execute(unit, target_unit)
			await combat_manager.get_tree().create_timer(0.3).timeout

	# 3. If movement points remain, pursue closest player
	if not is_instance_valid(unit) or unit.is_dead:
		combat_manager.end_turn()
		return

	if unit.current_movement_points > 0:
		var enemy_grid = grid_controller.local_to_map(grid_controller.to_local(unit.global_position))
		var player_targets = combat_manager.get_tree().get_nodes_in_group("player_units")

		if not player_targets.is_empty():
			var closest_player: Unit = null
			var shortest_distance := INF

			for p in player_targets:
				var p_grid = grid_controller.local_to_map(grid_controller.to_local(p.global_position))
				var distance = Vector2(enemy_grid).distance_to(Vector2(p_grid))
				if distance < shortest_distance:
					shortest_distance = distance
					closest_player = p

			if closest_player != null:
				var target_grid = grid_controller.local_to_map(grid_controller.to_local(closest_player.global_position))
				var world_path = grid_controller.request_ai_path(unit, closest_player, enemy_grid, target_grid)

				if not world_path.is_empty():
					var path_ids: Array = []
					for pos in world_path:
						var map_pos = grid_controller.local_to_map(grid_controller.to_local(pos))
						path_ids.append(grid_controller.get_point_id(map_pos))

					var cost = grid_controller.calculate_path_cost_from_ids(path_ids)
					unit.move_along_path(world_path, cost)
					await unit.movement_complete

	# 4. Check if we can attack AFTER moving
	if strike_action and strike_action.can_pay_cost(unit):
		var targets = strike_action.get_valid_targets(unit, grid_controller)
		if not targets.is_empty():
			var target_unit = grid_controller.get_unit_at_cell(targets[0])
			strike_action.execute(unit, target_unit)
			await combat_manager.get_tree().create_timer(0.3).timeout

	combat_manager.end_turn()
