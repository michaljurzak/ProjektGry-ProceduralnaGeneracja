# UnitAction.gd

extends Resource

class_name UnitAction

@export var display_name: String = "Action"
@export var range_in_cells: int = 1

# Resource costs
@export var movement_cost: int = 0
@export var attack_cost: int = 1 # 1 means consumes attack availability

@export var ui_icon: Texture2D

# Check if unit has the resources required
func can_pay_cost(user: Unit) -> bool:
	if user == null or not is_instance_valid(user) or user.is_dead:
		return false
	if user.current_movement_points < movement_cost:
		return false
	if attack_cost > 0 and not user.has_attack_available:
		return false
	return true

# Deduct the action's costs from the user
func pay_cost(user: Unit) -> void:
	if user == null or not is_instance_valid(user) or user.is_dead or not can_pay_cost(user):
		return
	user.current_movement_points -= movement_cost
	if attack_cost > 0:
		user.has_attack_available = false

# Virtual: Overridden by specific actions to return valid target coordinates
func get_valid_targets(user: Unit, grid_controller: TileMapLayer) -> Array[Vector2i]:
	return []

# Virtual: Overridden to perform the action's effect
func execute(user: Unit, target: Unit) -> void:
	if user == null or not is_instance_valid(user) or user.is_dead or not can_pay_cost(user):
		return
	pay_cost(user)
