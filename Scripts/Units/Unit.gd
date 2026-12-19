# Unit.gd

extends CharacterBody2D

class_name Unit

signal movement_complete
signal health_changed(current_hp: int, max_hp: int)

enum Faction {
	PLAYER,
	ENEMY
}

@export var faction: Faction
@export var stats: UnitStats
@export var behavior: UnitBehavior

@export_group("Starting Equipment")

@export var starting_head: EquipmentItem
@export var starting_torso: EquipmentItem
@export var starting_legs: EquipmentItem

@export var starting_weapons: Array[EquipmentItem] = []

var equipment: EquipmentManager = EquipmentManager.new()

signal equipment_changed

@export_node_path("Sprite2D") var base_sprite_path: NodePath = ^"Sprite2D"

@onready var base_sprite: Sprite2D = get_node_or_null(base_sprite_path) as Sprite2D
@onready var equipment_visuals: Node2D = get_node_or_null("EquipmentVisuals") as Node2D

@onready var legs_visual: Sprite2D = get_node_or_null("EquipmentVisuals/Legs") as Sprite2D
@onready var torso_visual: Sprite2D = get_node_or_null("EquipmentVisuals/Torso") as Sprite2D
@onready var head_visual: Sprite2D = get_node_or_null("EquipmentVisuals/Head") as Sprite2D
@onready var weapon_visual: Sprite2D = get_node_or_null("EquipmentVisuals/Weapon") as Sprite2D

func refresh_equipment_visuals() -> void:
	if equipment == null:
		return

	if not is_instance_valid(base_sprite):
		push_warning("Base human Sprite2D not found on " + name)
		return

	if not is_instance_valid(equipment_visuals):
		push_warning("EquipmentVisuals node not found on " + name)
		return

	# Match the EquipmentVisuals parent to the human sprite's transform.
	# This preserves the alignment of the original 128x128 artwork.
	equipment_visuals.position = base_sprite.position
	equipment_visuals.rotation = base_sprite.rotation
	equipment_visuals.scale = base_sprite.scale
	equipment_visuals.skew = base_sprite.skew
	equipment_visuals.z_index = base_sprite.z_index

	_update_equipment_sprite(legs_visual, equipment.legs)
	_update_equipment_sprite(torso_visual, equipment.torso)
	_update_equipment_sprite(head_visual, equipment.head)
	_update_equipment_sprite(weapon_visual, equipment.get_active_weapon())


func _update_equipment_sprite(sprite: Sprite2D, item: EquipmentItem) -> void:
	if not is_instance_valid(sprite):
		return

	if item == null or item.world_texture == null:
		sprite.texture = null
		sprite.hide()
		return

	sprite.texture = item.world_texture

	# The EquipmentVisuals parent already matches the base sprite transform.
	# Keep the overlay's local transform neutral.
	sprite.position = Vector2.ZERO
	sprite.rotation = 0.0
	sprite.scale = Vector2.ONE
	sprite.skew = 0.0

	# Match the base sprite's drawing alignment.
	sprite.centered = base_sprite.centered
	sprite.offset = base_sprite.offset
	sprite.flip_h = base_sprite.flip_h
	sprite.flip_v = base_sprite.flip_v

	# Draw the overlay above the human sprite.
	sprite.z_index = 1

	sprite.show()

# Combat attacks
var has_attack_available: bool = true
@export var actions: Array[UnitAction] = []

var current_hp: int
var current_movement_points: int

var active := false
var exhausted := false
var is_moving := false
var is_dead := false

var _damage_shake_tween: Tween
var _damage_shake_sprite: Node2D
var _damage_shake_original_position: Vector2

# Movement variables
var current_path: Array[Vector2] = []
var path_index: int = 0

func _ready() -> void:
	# Keep units above the dual-grid terrain transition overlay.
	z_as_relative = false
	z_index = 2
	if stats == null:
		push_error("Unit %s has no UnitStats resource assigned." % name)
		is_dead = true
		set_process(false)
		return
	current_hp = stats.max_health
	current_movement_points = stats.movement_points
	health_changed.emit(current_hp, stats.max_health)
	add_to_group("units")
	match faction:
		Faction.PLAYER:
			add_to_group("player_units")
		Faction.ENEMY:
			add_to_group("enemy_units")
			
	# Initialize starting armor.
	if starting_head:
		equipment.equip_armor(starting_head)
	if starting_torso:
		equipment.equip_armor(starting_torso)
	if starting_legs:
		equipment.equip_armor(starting_legs)
# Initialize weapon slots.
	for i in range(mini(starting_weapons.size(), 3)):
		if starting_weapons[i]:
			equipment.equip_weapon(starting_weapons[i], i)

	refresh_equipment_visuals()
	equipment_changed.emit()

func begin_turn() -> void:
	if is_dead or stats == null:
		return
	active = true
	exhausted = false
	current_movement_points = stats.movement_points
	has_attack_available = true
	set_meta("is_parrying", false)


func take_damage(amount: int) -> void:
	if is_dead or amount <= 0:
		return

	var previous_hp := current_hp
	current_hp = max(0, current_hp - amount)
	var damage_taken := previous_hp - current_hp

	print(name, " HP: ", current_hp, "/", stats.max_health if stats else "?")
	if stats:
		health_changed.emit(current_hp, stats.max_health)

	if damage_taken > 0:
		play_damage_feedback(damage_taken)

	if current_hp <= 0:
		die()


func play_damage_feedback(damage_amount: int) -> void:
	_shake_sprite()
	spawn_floating_text("-%d" % damage_amount, Color(1.0, 0.25, 0.2))

func _shake_sprite() -> void:
	var sprites := find_children("*", "Sprite2D", true, false)
	if sprites.is_empty():
		sprites = find_children("*", "AnimatedSprite2D", true, false)
	if sprites.is_empty():
		return

	var sprite_node := sprites[0] as Node2D
	if sprite_node == null:
		return

	if _damage_shake_tween and _damage_shake_tween.is_running():
		_damage_shake_tween.kill()
		if is_instance_valid(_damage_shake_sprite):
			_damage_shake_sprite.position = _damage_shake_original_position

	_damage_shake_sprite = sprite_node
	_damage_shake_original_position = sprite_node.position
	var original_position := _damage_shake_original_position

	_damage_shake_tween = create_tween()
	_damage_shake_tween.tween_property(sprite_node, "position", original_position + Vector2(-3, 0), 0.035)
	_damage_shake_tween.tween_property(sprite_node, "position", original_position + Vector2(3, 0), 0.07)
	_damage_shake_tween.tween_property(sprite_node, "position", original_position + Vector2(-2, 0), 0.05)
	_damage_shake_tween.tween_property(sprite_node, "position", original_position, 0.045)

func spawn_floating_text(message: String, text_color: Color = Color(1.0, 0.85, 0.3)) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		scene_root = get_tree().root

	var indicator := Label.new()
	indicator.text = message
	indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	indicator.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	indicator.add_theme_font_size_override("font_size", 18)
	indicator.add_theme_color_override("font_color", text_color)
	indicator.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	indicator.add_theme_constant_override("shadow_offset_x", 1)
	indicator.add_theme_constant_override("shadow_offset_y", 1)
	indicator.size = Vector2(100, 28)
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_root.add_child(indicator)
	indicator.global_position = global_position + Vector2(-50, -38)

	var start_position := indicator.position
	var tween := indicator.create_tween()
	tween.set_parallel(true)
	tween.tween_property(indicator, "position", start_position + Vector2(0, -32), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(indicator, "modulate:a", 0.0, 0.7).set_delay(0.12)
	tween.chain().tween_callback(indicator.queue_free)

func die() -> void:
	if is_dead:
		return
	is_dead = true
	is_moving = false
	current_path.clear()
	print(name, " has been defeated!")
	remove_from_group("units")
	if faction == Faction.PLAYER:
		remove_from_group("player_units")
	else:
		remove_from_group("enemy_units")
	queue_free()

func end_turn() -> void:
	active = false
	exhausted = true

func _process(delta: float) -> void:
	if current_path.is_empty():
		return

	is_moving = true
	var target_pos = current_path[path_index]

	# Move towards the next point in the path.
	var move_speed = stats.speed if stats else 5.0
	global_position = global_position.move_toward(target_pos, move_speed * delta * 60)

	if global_position.is_equal_approx(target_pos):
		global_position = target_pos
		path_index += 1

		# If we reached the end of the path
		if path_index >= current_path.size():
			current_path.clear()
			is_moving = false
			movement_complete.emit()

# --- This function to receive the path from GridControl ---
func move_along_path(world_path: Array[Vector2], total_cost: int) -> void:
	if world_path.size() <= 1:
		movement_complete.emit() # Nothing to do, immediately finish
		return

	current_path = world_path
	path_index = 1 # Skip starting point (which is our current tile)
	current_movement_points -= total_cost

func get_effective_attack() -> int:
	if stats == null:
		return 0
	return stats.attack + equipment.get_attack_bonus()

func get_effective_defense() -> int:
	if stats == null:
		return 0
	return stats.defense + equipment.get_defense_bonus()

func equip_armor(item: EquipmentItem) -> bool:
	if equipment.equip_armor(item):
		_on_equipment_changed()
		return true

	return false


func equip_weapon(item: EquipmentItem, slot: int) -> bool:
	if equipment.equip_weapon(item, slot):
		_on_equipment_changed()
		return true

	return false


func switch_weapon(slot: int) -> bool:
	if equipment.switch_weapon(slot):
		_on_equipment_changed()

		var weapon := equipment.get_active_weapon()
		if weapon != null:
			print(name, " switched to ", weapon.item_name)

		return true

	return false


func _on_equipment_changed() -> void:
	# Update the world sprites immediately.
	refresh_equipment_visuals()

	# Notify UI and other systems.
	equipment_changed.emit()


func get_available_actions() -> Array[UnitAction]:
	var result: Array[UnitAction] = []

	# Permanent unit actions.
	for action in actions:
		if action != null:
			result.append(action)

	# Actions provided by the currently active weapon.
	for action in equipment.get_active_weapon_actions():
		if action not in result:
			result.append(action)
	return result
