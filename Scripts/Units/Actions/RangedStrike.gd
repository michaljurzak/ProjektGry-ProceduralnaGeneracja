
extends MeleeStrike
class_name RangedStrike

@export_group("Projectile Visual")
@export var projectile_duration: float = 0.16
@export var projectile_start_offset: Vector2 = Vector2(0, -18)
@export var projectile_end_offset: Vector2 = Vector2(0, -18)


func get_valid_targets(
	user: Unit,
	grid_controller: TileMapLayer
) -> Array[Vector2i]:

	var valid_targets: Array[Vector2i] = []

	if not is_instance_valid(user) or user.is_dead:
		return valid_targets

	if not is_instance_valid(grid_controller):
		return valid_targets

	var start_cell := grid_controller.local_to_map(
		grid_controller.to_local(user.global_position)
	)

	var visited: Dictionary = {}
	var queue: Array[Dictionary] = []

	visited[start_cell] = true
	queue.append({"cell": start_cell, "distance": 0})

	while not queue.is_empty():
		var current: Dictionary = queue.pop_front()
		var cell: Vector2i = current["cell"]
		var distance: int = current["distance"]

		if distance >= range_in_cells:
			continue

		for neighbor in grid_controller.get_surrounding_cells(cell):
			if visited.has(neighbor):
				continue

			visited[neighbor] = true
			var next_distance: int = distance + 1
			var target_unit: Unit = grid_controller.get_unit_at_cell(neighbor)

			if is_instance_valid(target_unit):
				if target_unit.faction != user.faction and not target_unit.is_dead:
					valid_targets.append(neighbor)

			queue.append({
				"cell": neighbor,
				"distance": next_distance
			})

	return valid_targets


func execute(user: Unit, target: Unit) -> void:
	if not is_instance_valid(user) or not is_instance_valid(target):
		return

	if user.is_dead or target.is_dead or not can_pay_cost(user):
		return

	# Calculate projectile trajectory.
	var start_position := user.global_position + projectile_start_offset
	var end_position := target.global_position + projectile_end_offset

	# Create the visual tracer.
	var tracer := RangedTracer.new()

	var scene_root := user.get_tree().current_scene
	if scene_root == null:
		scene_root = user.get_tree().root

	scene_root.add_child(tracer)

	# Wait until the tracer reaches its target.
	await tracer.play(
		start_position,
		end_position,
		projectile_duration
	)

	# Make sure both units still exist before applying damage.
	if not is_instance_valid(user) or not is_instance_valid(target):
		return

	if user.is_dead or target.is_dead:
		return

	# Execute inherited damage, parry and combat logic.
	super.execute(user, target)
