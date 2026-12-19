# GridController.gd

extends TileMapLayer



@onready var highlight: Line2D = $SelectionHighlight

@onready var range_highlight: Node2D = $RangeHighlight



var astar: AStar2D = AStar2D.new()
var _temporarily_disabled_points: Dictionary = {}

var selected_unit: Unit = null # Tracked strictly for input parsing & ranges now

var is_inspecting_tile: bool = false



#movement and combat control variables

enum InputMode { MOVE, TARGETING }

var current_mode: InputMode = InputMode.MOVE

var selected_action: UnitAction = null

var valid_action_targets: Array[Vector2i] = []

const PATH_PREVIEW_DELAY := 2.0
var _path_hover_cell := Vector2i(2147483647, 2147483647)
var _path_hover_time := 0.0
var _path_preview_line: Line2D
var _path_preview_visible := false



func _ready() -> void:
	initialize_navigation_grid()
	# Keep selection and movement-range visuals above the terrain transition layer.
	highlight.z_as_relative = false
	highlight.z_index = 3
	_path_preview_line = Line2D.new()
	_path_preview_line.name = "MovementPathPreview"
	_path_preview_line.width = 3.0
	_path_preview_line.default_color = Color(1.0, 0.85, 0.2, 0.95)
	_path_preview_line.antialiased = true
	_path_preview_line.z_as_relative = false
	_path_preview_line.z_index = 100
	_path_preview_line.top_level = true
	_path_preview_line.visible = false
	add_child(_path_preview_line)


func _process(delta: float) -> void:
	if not _can_preview_movement_path():
		_reset_path_preview()
		return

	var mouse_cell := local_to_map(to_local(get_global_mouse_position()))
	if mouse_cell != _path_hover_cell:
		_path_hover_cell = mouse_cell
		_path_hover_time = 0.0
		_hide_path_preview()
		return

	_path_hover_time += delta
	if _path_hover_time < PATH_PREVIEW_DELAY or _path_preview_visible:
		return

	var start_cell := local_to_map(to_local(selected_unit.global_position))
	var start_id := get_point_id(start_cell)
	var end_id := get_point_id(mouse_cell)
	if not astar.has_point(start_id) or not astar.has_point(end_id):
		return

	update_astar_occupancy(selected_unit)
	var path_ids := astar.get_id_path(start_id, end_id)
	var total_cost := calculate_path_cost_from_ids(path_ids)
	reset_astar_occupancy()

	if path_ids.is_empty() or total_cost > selected_unit.current_movement_points:
		return

	var points := PackedVector2Array()
	for pid in path_ids:
		var cell := Vector2i(astar.get_point_position(pid))
		points.append(to_global(map_to_local(cell)))
	if points.size() > 1:
		_path_preview_line.points = points
		_path_preview_line.visible = true
		_path_preview_visible = true


func _can_preview_movement_path() -> bool:
	if current_mode != InputMode.MOVE or highlight.points.is_empty() or is_inspecting_tile:
		return false
	if selected_unit == null or not is_instance_valid(selected_unit):
		return false
	return not selected_unit.is_dead \
		and selected_unit.faction == Unit.Faction.PLAYER \
		and not selected_unit.is_moving \
		and selected_unit.current_movement_points > 0


func _reset_path_preview() -> void:
	_path_hover_cell = Vector2i(2147483647, 2147483647)
	_path_hover_time = 0.0
	_hide_path_preview()


func _hide_path_preview() -> void:
	if is_instance_valid(_path_preview_line):
		_path_preview_line.clear_points()
		_path_preview_line.visible = false
	_path_preview_visible = false



func set_active_unit(unit: Unit) -> void:
	_reset_path_preview()
	selected_unit = unit



func initialize_navigation_grid() -> void:

	astar.clear()

	var map_limits: Rect2i = get_used_rect()



	for x in range(map_limits.position.x, map_limits.end.x):

		for y in range(map_limits.position.y, map_limits.end.y):

			var grid_pos = Vector2i(x, y)

			var tile_data: TileData = get_cell_tile_data(grid_pos)

			if tile_data and tile_data.get_custom_data("walkable"):

				astar.add_point(get_point_id(grid_pos), Vector2(grid_pos))



	for x in range(map_limits.position.x, map_limits.end.x):

		for y in range(map_limits.position.y, map_limits.end.y):

			var grid_pos = Vector2i(x, y)

			var point_id = get_point_id(grid_pos)

			if astar.has_point(point_id):

				var neighbors: Array[Vector2i] = get_surrounding_cells(grid_pos)

				for neighbor_pos in neighbors:

					var neighbor_id = get_point_id(neighbor_pos)

					if astar.has_point(neighbor_id):

						var tile_data = get_cell_tile_data(neighbor_pos)

						var cost = float(tile_data.get_custom_data("movement_cost")) if tile_data else 1.0

						astar.connect_points(point_id, neighbor_id, true)

						astar.set_point_weight_scale(neighbor_id, cost)



# Service function: Computes an appropriate slice of path coordinates for an AI actor

func request_ai_path(enemy: Unit, target: Unit, enemy_grid: Vector2i, target_grid: Vector2i) -> Array[Vector2]:

	update_astar_occupancy_for_ai(enemy, target)



	var start_id = get_point_id(enemy_grid)

	var end_id = get_point_id(target_grid)



	var full_path_ids: Array = []

	if astar.has_point(start_id) and astar.has_point(end_id):

		full_path_ids = astar.get_id_path(start_id, end_id)



	reset_astar_occupancy()



	if full_path_ids.size() <= 2:

		return [] # Already adjacent or trapped



	# Snip off the player target's tile position

	full_path_ids.remove_at(full_path_ids.size() - 1)



	# Slice path down to available movement points

	var executable_ids: Array = [full_path_ids[0]]

	var accumulated_cost: int = 0



	for i in range(1, full_path_ids.size()):

		var check_pid = full_path_ids[i]

		var check_grid = Vector2i(astar.get_point_position(check_pid))

		var tile_data = get_cell_tile_data(check_grid)

		var step_cost = tile_data.get_custom_data("movement_cost") if tile_data else 1



		if accumulated_cost + step_cost <= enemy.current_movement_points:

			accumulated_cost += step_cost

			executable_ids.append(check_pid)

		else:

			break



	var world_path: Array[Vector2] = []

	if executable_ids.size() > 1:

		for pid in executable_ids:

			var point_coord = Vector2i(astar.get_point_position(pid))

			world_path.append(to_global(map_to_local(point_coord)))



	return world_path





func enter_targeting_mode(action: UnitAction) -> void:
	_reset_path_preview()

	if selected_unit == null or not is_instance_valid(selected_unit):
		return

	if selected_unit.is_dead:
		return

	selected_action = action
	current_mode = InputMode.TARGETING

	clear_selection_visuals()

	# Get the actual valid enemy targets using the action's targeting rules.
	valid_action_targets = action.get_valid_targets(selected_unit, self)

	if action is MeleeStrike:
		var range_area: Array[Vector2i] = _get_attack_range_area(
			selected_unit,
			action.range_in_cells
		)

		range_highlight.update_attack_zone(
			range_area,
			valid_action_targets,
			tile_set.tile_size
		)
	else:
		for cell in valid_action_targets:
			draw_highlight_around_tile(cell)




func _get_attack_range_area(user: Unit, max_range: int) -> Array[Vector2i]:
	var range_tiles: Array[Vector2i] = []

	if not is_instance_valid(user) or max_range < 0:
		return range_tiles

	var start_cell: Vector2i = local_to_map(to_local(user.global_position))
	var visited: Dictionary = {}
	var queue: Array[Dictionary] = []

	visited[start_cell] = true
	queue.append({"cell": start_cell, "distance": 0})

	while not queue.is_empty():
		var current: Dictionary = queue.pop_front()
		var cell: Vector2i = current["cell"]
		var distance: int = current["distance"]

		if get_cell_source_id(cell) != -1:
			range_tiles.append(cell)

		if distance >= max_range:
			continue

		for neighbor in get_surrounding_cells(cell):
			if visited.has(neighbor):
				continue

			if get_cell_source_id(neighbor) == -1:
				continue

			visited[neighbor] = true
			queue.append({
				"cell": neighbor,
				"distance": distance + 1
			})

	return range_tiles




func cancel_targeting() -> void:

	current_mode = InputMode.MOVE

	selected_action = null

	valid_action_targets.clear()

	clear_selection_visuals()



	# Re-draw movement range

	if selected_unit and is_instance_valid(selected_unit):

		var grid_pos = local_to_map(to_local(selected_unit.global_position))

		draw_highlight_around_tile(grid_pos)

		draw_movement_range(grid_pos, selected_unit.current_movement_points)





func handle_action_click(clicked_cell: Vector2i) -> void:
	if selected_action == null or selected_unit == null or not is_instance_valid(selected_unit) or selected_unit.is_dead:
		return
	if clicked_cell not in valid_action_targets:
		return
	if not selected_action.can_pay_cost(selected_unit):
		cancel_targeting()
		return
	var target_unit := get_unit_at_cell(clicked_cell)
	if target_unit == null or not is_instance_valid(target_unit) or target_unit.is_dead:
		return
	selected_action.execute(selected_unit, target_unit)
	cancel_targeting()
	if is_instance_valid(selected_unit) and not selected_unit.is_dead:
		var action_ui = get_tree().get_first_node_in_group("action_ui")
		if action_ui:
			action_ui.display_actions_for_unit(selected_unit)


func _unhandled_input(event: InputEvent) -> void:

	if event is InputEventMouseButton and event.pressed:

		if event.button_index == MOUSE_BUTTON_LEFT:

			handle_left_click()

		elif event.button_index == MOUSE_BUTTON_RIGHT:

			handle_right_click()





func handle_left_click() -> void:
	_reset_path_preview()

	# IF TARGETING: Left-click acts as a universal "Cancel Action" back to movement

	if current_mode == InputMode.TARGETING:

		cancel_targeting()

		return



	# --- STANDARD MOVEMENT / UNIT + TILE INSPECTION ---

	var mouse_pos = get_global_mouse_position()

	var grid_pos: Vector2i = local_to_map(to_local(mouse_pos))



	# During the player's turn, inspect any other unit without changing
	# the active unit or initiative order.

	if selected_unit == null or not is_instance_valid(selected_unit) or selected_unit.is_dead:

		return

	if selected_unit.faction != Unit.Faction.PLAYER:

		return



	var clicked_unit := get_unit_at_cell(grid_pos)
	if clicked_unit != null and clicked_unit != selected_unit:

		inspect_tile_at(grid_pos)

		_display_inspected_unit_info(clicked_unit)

		return
	elif clicked_unit == selected_unit:

		_display_inspected_unit_info(selected_unit)



	# Movement input remains restricted while the active unit is moving.

	if selected_unit.is_moving:

		return



	var unit_grid_pos = local_to_map(to_local(selected_unit.global_position))



	# CONDITION 1: Clicked directly on the active unit's tile

	if grid_pos == unit_grid_pos:

		if is_inspecting_tile:

			is_inspecting_tile = false

			draw_highlight_around_tile(unit_grid_pos)

			draw_movement_range(unit_grid_pos, selected_unit.current_movement_points)

		elif highlight.points.is_empty():

			is_inspecting_tile = false

			draw_highlight_around_tile(unit_grid_pos)

			draw_movement_range(unit_grid_pos, selected_unit.current_movement_points)

		else:

			clear_selection_visuals()



	# CONDITION 2: Clicked away from the active unit

	else:

		if not highlight.points.is_empty() and not is_inspecting_tile:

			clear_selection_visuals()

		else:

			inspect_tile_at(grid_pos)





func _display_inspected_unit_info(unit: Unit) -> void:
	var action_ui := get_tree().get_first_node_in_group("action_ui")
	if action_ui and action_ui.has_method("display_unit_info"):
		action_ui.display_unit_info(unit)


func handle_right_click() -> void:
	_reset_path_preview()

	var mouse_pos = get_global_mouse_position()

	var grid_pos: Vector2i = local_to_map(to_local(mouse_pos))



	# IF TARGETING: Right-click executes the attack/action on the targeted tile!

	if current_mode == InputMode.TARGETING:

		handle_action_click(grid_pos)

		return



	# --- STANDARD MOVEMENT RIGHT-CLICK ---

	if highlight.points.is_empty() or is_inspecting_tile:

		return



	if selected_unit == null or selected_unit.is_moving or selected_unit.faction == Unit.Faction.ENEMY:

		return



	var unit_grid_pos = local_to_map(to_local(selected_unit.global_position))



	update_astar_occupancy(selected_unit)

	var start_id = get_point_id(unit_grid_pos)

	var end_id = get_point_id(grid_pos)



	if astar.has_point(start_id) and astar.has_point(end_id):

		var path_ids = astar.get_id_path(start_id, end_id)

		var total_path_cost = calculate_path_cost_from_ids(path_ids)

		reset_astar_occupancy()



		if not path_ids.is_empty() and total_path_cost <= selected_unit.current_movement_points:

			var world_path: Array[Vector2] = []

			for pid in path_ids:

				world_path.append(to_global(map_to_local(Vector2i(astar.get_point_position(pid)))))



			highlight.clear_points()

			range_highlight.clear_zone()



			selected_unit.move_along_path(world_path, total_path_cost)

			await selected_unit.movement_complete



			var new_grid_pos = local_to_map(to_local(selected_unit.global_position))



			is_inspecting_tile = false

			draw_highlight_around_tile(new_grid_pos)

			draw_movement_range(new_grid_pos, selected_unit.current_movement_points)



			# Refresh action UI button states after moving

			var action_ui = get_tree().get_first_node_in_group("action_ui")

			if action_ui:

				action_ui.display_actions_for_unit(selected_unit)

		else:

			print("Move rejected!")

	else:

		reset_astar_occupancy()



func clear_selection_visuals() -> void:
	highlight.clear_points()
	range_highlight.clear_zone()
	is_inspecting_tile = false


func _temporarily_disable_point(pid: int) -> void:
	if not astar.has_point(pid):
		return
	if not _temporarily_disabled_points.has(pid):
		_temporarily_disabled_points[pid] = astar.is_point_disabled(pid)
	astar.set_point_disabled(pid, true)


func update_astar_occupancy(current_active_unit: Unit) -> void:

	var all_units = get_tree().get_nodes_in_group("units")

	for u in all_units:

		if u != current_active_unit:

			var u_grid = local_to_map(to_local(u.global_position))

			var pid = get_point_id(u_grid)

			if astar.has_point(pid):

				_temporarily_disable_point(pid)



func update_astar_occupancy_for_ai(current_enemy: Unit, target_player: Unit) -> void:

	var all_units = get_tree().get_nodes_in_group("units")

	for u in all_units:

		if u != current_enemy and u != target_player:

			var u_grid = local_to_map(to_local(u.global_position))

			var pid = get_point_id(u_grid)

			if astar.has_point(pid):

				_temporarily_disable_point(pid)



func reset_astar_occupancy() -> void:
	for pid in _temporarily_disabled_points:
		if astar.has_point(pid):
			astar.set_point_disabled(pid, _temporarily_disabled_points[pid])
	_temporarily_disabled_points.clear()


func calculate_path_cost_from_ids(path_ids: Array) -> int:

	if path_ids.size() <= 1:

		return 0

	var total_cost = 0

	for i in range(1, path_ids.size()):

		var grid_pos = Vector2i(astar.get_point_position(path_ids[i]))

		var tile_data = get_cell_tile_data(grid_pos)

		if tile_data:

			total_cost += tile_data.get_custom_data("movement_cost")

	return total_cost



func draw_movement_range(start_pos: Vector2i, max_mp: int) -> void:

	range_highlight.clear_zone()

	if max_mp <= 0:

		return

	var start_id = get_point_id(start_pos)

	update_astar_occupancy(selected_unit)

	var reachable_tiles: Array[Vector2i] = []

	for x in range(start_pos.x - max_mp, start_pos.x + max_mp + 1):

		for y in range(start_pos.y - max_mp, start_pos.y + max_mp + 1):

			var target_pos = Vector2i(x, y)

			if target_pos == start_pos:

				continue

			var target_id = get_point_id(target_pos)

			if astar.has_point(target_id) and not astar.is_point_disabled(target_id):

				var path_ids = astar.get_id_path(start_id, target_id)

				if not path_ids.is_empty() and calculate_path_cost_from_ids(path_ids) <= max_mp:

					reachable_tiles.append(target_pos)

	reset_astar_occupancy()

	range_highlight.update_zone(reachable_tiles, tile_set.tile_size)



func get_point_id(grid_pos: Vector2i) -> int:

	return (grid_pos.x + 10000) + (grid_pos.y + 10000) * 20000



func draw_highlight_around_tile(grid_pos: Vector2i) -> void:

	highlight.clear_points()

	var size: Vector2 = tile_set.tile_size

	var center: Vector2 = map_to_local(grid_pos)

	var half_w = size.x / 2.0; var quarter_w = size.x / 4.0; var half_h = size.y / 2.0

	var points: Array[Vector2] = [

		center + Vector2(-quarter_w, -half_h), center + Vector2(quarter_w, -half_h),

		center + Vector2(half_w, 0), center + Vector2(quarter_w, half_h),

		center + Vector2(-quarter_w, half_h), center + Vector2(-half_w, 0),

		center + Vector2(-quarter_w, -half_h)

	]

	for p in points:

		highlight.add_point(p)



# Highlights an arbitrary tile and prints its custom data layer properties safely

func inspect_tile_at(grid_pos: Vector2i) -> void:

	var tile_data: TileData = get_cell_tile_data(grid_pos)

	clear_selection_visuals()



	if tile_data == null:

		print("Inspecting Tile ", grid_pos, " -> Empty Void")

		return



	is_inspecting_tile = true # Flag that this highlight belongs to a tile

	draw_highlight_around_tile(grid_pos)



	var move_cost = tile_data.get_custom_data("movement_cost")

	var is_walkable = tile_data.get_custom_data("walkable")



	if move_cost != null:

		print("Inspecting Tile ", grid_pos, " -> Movement Cost: ", move_cost, " | Walkable: ", is_walkable)

	else:

		print("Inspecting Tile ", grid_pos, " -> 'movement_cost' custom layer missing!")



func get_unit_at_cell(cell_pos: Vector2i) -> Unit:

	var all_units = get_tree().get_nodes_in_group("units")

	for u in all_units:

		if u is Unit and is_instance_valid(u):

			var u_cell = local_to_map(to_local(u.global_position))

			if u_cell == cell_pos:

				return u

	return null
