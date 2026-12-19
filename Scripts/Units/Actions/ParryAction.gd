# ParryAction.gd

extends UnitAction
class_name ParryAction


@export var stamina_cost: int = 0 # Adjust if you use an action point or stamina system

func get_valid_targets(user: Unit, grid_controller: TileMapLayer) -> Array[Vector2i]:
	# Parry is a self-targeted defensive stance, so the "target" is just the user's own tile
	var valid_targets: Array[Vector2i] = []
	var user_grid_pos = grid_controller.local_to_map(grid_controller.to_local(user.global_position))
	valid_targets.append(user_grid_pos)
	return valid_targets

func execute(user: Unit, target: Unit) -> void:
	if user == null or not is_instance_valid(user) or user.is_dead or not can_pay_cost(user):
		return
	super.execute(user, target)
	if user == null:
		return

	# Set a flag or state on the user indicating they are parrying

	user.set_meta("is_parrying", true)
	print("[Combat] ", user.name, " takes a defensive Parry stance!")

	if user.has_method("spawn_floating_text"):
		user.spawn_floating_text("PARRY")
		
func _init() -> void:
	if ui_icon == null:
		ui_icon = load(
			"res://Assets/Sprites/ActionIcons/ParryIcon.png"
		) as Texture2D
