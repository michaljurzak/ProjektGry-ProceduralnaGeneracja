extends UnitAction
class_name MeleeStrike

@export var base_damage: int = 6
@export var riposte_damage_multiplier: float = 0.8 # Riposte damage scaling

func get_valid_targets(user: Unit, grid_controller: TileMapLayer) -> Array[Vector2i]:
	var valid_targets: Array[Vector2i] = []
	var user_grid_pos = grid_controller.local_to_map(grid_controller.to_local(user.global_position))

	var neighbor_cells = grid_controller.get_surrounding_cells(user_grid_pos)

	for cell in neighbor_cells:
		var target_unit = grid_controller.get_unit_at_cell(cell)
		if target_unit and target_unit.faction != user.faction:
			valid_targets.append(cell)

	return valid_targets

func execute(user: Unit, target: Unit) -> void:
	if user == null or target == null or not is_instance_valid(user) or not is_instance_valid(target):
		return
	if user.is_dead or target.is_dead or not can_pay_cost(user):
		return
	
	super.execute(user, target)
	
	if target == null:
		return

	# --- 1. CHECK IF TARGET IS PARRYING ---
	var is_target_parrying = target.has_meta("is_parrying") and target.get_meta("is_parrying") == true

	if is_target_parrying:
		# Reset the parry so it's consumed after one use
		target.set_meta("is_parrying", false)

		# Block chance formula: Defender Agility vs Attacker Agility
		# e.g., Base 40% block chance + 2% per point of defender agility, reduced by 1% per attacker agility
		var def_agility = target.stats.agility if target.stats else 0
		var atk_agility = user.stats.agility if user.stats else 0

		var block_chance = clamp(0.40 + (def_agility * 0.02) - (atk_agility * 0.01), 0.1, 0.9)
		var roll = randf()

		if roll <= block_chance:
			print("[Combat] ", target.name, " PARRY BLOCKED ", user.name, "'s attack!")
			if target.has_method("spawn_floating_text"):
				target.spawn_floating_text("BLOCKED!")

			# --- 2. EXECUTE RIPOSTE ---
			var target_attack = target.get_effective_attack() if target.stats else 4
			var riposte_damage = int((base_damage + target_attack) * riposte_damage_multiplier)
			riposte_damage = max(1, riposte_damage)

			print("[Combat] RIPOSTE! ", target.name, " counter-attacks ", user.name, " for ", riposte_damage, " damage!")
			user.take_damage(riposte_damage)
			return # Attack is fully negated, exit early
		else:
			print("[Combat] ", target.name, " attempted to parry, but the block failed!")

	# --- 3. STANDARD MISS CHANCE CALCULATION ---
	var defender_agility = target.stats.agility if target.stats else 0
	var miss_chance: float = defender_agility * 0.02
	var hit_chance: float = 1.0 - miss_chance

	if randf() > hit_chance:
		print("[Combat] ", user.name, " attacked ", target.name, " but MISSED!")
		if target.has_method("spawn_floating_text"):
			target.spawn_floating_text("MISS!")
		return

	# --- 4. STANDARD DAMAGE CALCULATION (ON HIT) ---
	var attacker_stat = user.get_effective_attack() if user.stats else 0
	var defender_stat = target.get_effective_defense() if target.stats else 0

	var total_damage = base_damage + attacker_stat - defender_stat
	total_damage = max(1, total_damage)

	print("[Combat] ", user.name, " strikes ", target.name, " for ", total_damage, " damage!")
	target.take_damage(total_damage)
