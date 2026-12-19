extends Node
class_name EncounterGenerator

@export var hero_scene: PackedScene = preload("res://Scenes/Units/Hero.tscn")
@export var ghoul_scene: PackedScene = preload("res://Scenes/Units/Ghoul.tscn")

@export_range(1, 20, 1) var max_player_units: int = 2
@export_range(1, 20, 1) var max_enemy_units: int = 4
@export_range(1, 20, 1) var min_player_units: int = 2
@export_range(1, 20, 1) var min_enemy_units: int = 4


@export var player_group_path: NodePath = ^"../TileMapLayer/UnitsContainer/PlayerGroup"
@export var enemy_group_path: NodePath = ^"../TileMapLayer/UnitsContainer/EnemyGroup"

var player_group: Node2D
var enemy_group: Node2D

var generated_player_units: Array[Unit] = []
var generated_enemy_units: Array[Unit] = []


func _ready() -> void:
	player_group = get_node_or_null(player_group_path) as Node2D
	enemy_group = get_node_or_null(enemy_group_path) as Node2D


func validate_references() -> bool:
	if player_group == null or enemy_group == null:
		push_error("EncounterGenerator: Encounter groups not found.")
		return false
	if hero_scene == null or ghoul_scene == null:
		push_error("EncounterGenerator: Unit scenes are missing.")
		return false
	return true


func clear_units() -> void:
	if player_group != null:
		for child in player_group.get_children():
			player_group.remove_child(child)
			child.queue_free()

	if enemy_group != null:
		for child in enemy_group.get_children():
			enemy_group.remove_child(child)
			child.queue_free()

	generated_player_units.clear()
	generated_enemy_units.clear()



func generate_encounter(map: ProceduralMap, rng: RandomNumberGenerator) -> void:
	if not validate_references() or map == null or map.tile_map == null:
		return

	clear_units()

	var player_count := rng.randi_range(mini(min_player_units, max_player_units), max_player_units)
	var enemy_count := rng.randi_range(mini(min_enemy_units, max_enemy_units), max_enemy_units)

	var player_positions := _find_spawn_positions(map, rng, player_count, true)
	var enemy_positions := _find_spawn_positions(map, rng, enemy_count, false)

	for i in range(player_positions.size()):
		_spawn_unit(
			map.tile_map,
			hero_scene,
			player_group,
			player_positions[i],
			Unit.Faction.PLAYER,
			"Hero" if i == 0 else "Hero%d" % (i + 1)
		)

	for i in range(enemy_positions.size()):
		_spawn_unit(
			map.tile_map,
			ghoul_scene,
			enemy_group,
			enemy_positions[i],
			Unit.Faction.ENEMY,
			"Ghoul" if i == 0 else "Ghoul%d" % (i + 1)
		)


func _find_spawn_positions(
	map: ProceduralMap,
	rng: RandomNumberGenerator,
	count: int,
	is_player: bool
) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var candidates: Array[Vector2i] = []

	for x in range(map.map_width):
		for y in range(map.map_height):
			var cell := Vector2i(x, y)
			if map.stump_cells.has(cell):
				continue
			if map.water_cells.has(cell) and not map.shallow_water_cells.has(cell):
				continue
			if not map.is_in_spawn_area(cell, is_player):
				continue
			candidates.append(cell)

	_shuffle_with_rng(candidates, rng)

	for cell in candidates:
		var too_close := false
		for existing in result:
			if map.hex_distance(cell, existing) < 2:
				too_close = true
				break
		if not too_close:
			result.append(cell)
			if result.size() >= count:
				break
	return result


func _shuffle_with_rng(arr: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := arr[i]
		arr[i] = arr[j]
		arr[j] = tmp



func _find_unit_node(root: Node) -> Unit:
	if root is Unit:
		return root as Unit
	var body := root.get_node_or_null(^"CharacterBody2D") as Unit
	if body != null:
		return body
	# Fallback in case the hierarchy ever varies.
	for child in root.find_children("*", "Unit", true, false):
		return child as Unit
	return null


func _spawn_unit(
	tile_map: TileMapLayer,
	scene: PackedScene,
	group: Node2D,
	cell: Vector2i,
	faction: int, # or Unit.Faction
	unit_name: String
) -> void:
	var instance := scene.instantiate()
	if instance == null:
		push_error("EncounterGenerator: Failed to instantiate scene '%s'." % scene.resource_path)
		return

	var root_2d := instance as Node2D
	if root_2d == null:
		push_error("EncounterGenerator: Scene '%s' root is not a Node2D (%s)." % [scene.resource_path, instance.get_class()])
		instance.queue_free()
		return

	var unit := _find_unit_node(root_2d)
	if unit == null:
		push_error("EncounterGenerator: No Unit node found in '%s'." % scene.resource_path)
		root_2d.queue_free()
		return

	root_2d.name = unit_name
	unit.faction = faction
	unit.add_to_group("units")

	group.add_child(root_2d)
	root_2d.global_position = tile_map.to_global(tile_map.map_to_local(cell))

	if faction == Unit.Faction.PLAYER:
		generated_player_units.append(unit)
	else:
		generated_enemy_units.append(unit)
