extends Node2D
class_name TreeGenerator

@export_group("TileMap")
@export var tile_map_path: NodePath = ^"../TileMapLayer"
@export var stump_cells: Array[Vector2i] = [Vector2i(0, 0)]
@export var use_stump_custom_data: bool = false
@export var stump_custom_data_name: StringName = &"tree_stump"
@export var stump_custom_data_value: Variant = true

@export_group("Tree Sprite")
@export var tree_texture: Texture2D = preload("res://Assets/Sprites/Tree_Spruce.png")
@export var origin_tree_position: Vector2 = Vector2(55.499996, -19.0)
@export var tree_scale: Vector2 = Vector2(1.78125, 1.5390626)
@export var tree_z_index: int = 10

@export_group("Wind Variation")
@export_range(0.0, 10.0, 0.1) var sway_amplitude_min: float = 0.7
@export_range(0.0, 10.0, 0.1) var sway_amplitude_max: float = 2.0
@export_range(0.1, 5.0, 0.1) var sway_speed_min: float = 0.65
@export_range(0.1, 5.0, 0.1) var sway_speed_max: float = 1.15

var _tile_map: TileMapLayer
var _trees_container: Node2D

func _ready() -> void:
	_tile_map = get_node_or_null(tile_map_path) as TileMapLayer
	if _tile_map == null:
		push_error("TreeGenerator: TileMapLayer not found. Check tile_map_path.")
		set_process(false)
		return
	if tree_texture == null:
		push_error("TreeGenerator: Assign a tree texture.")
		set_process(false)
		return

	_trees_container = get_node_or_null("GeneratedTrees") as Node2D
	if _trees_container == null:
		_trees_container = Node2D.new()
		_trees_container.name = "GeneratedTrees"
		add_child(_trees_container)
	generate_trees()

func generate_trees() -> void:
	if _tile_map == null or tree_texture == null or _trees_container == null:
		return
	for child in _trees_container.get_children():
		child.queue_free()

	if use_stump_custom_data:
		for cell in _tile_map.get_used_cells():
			if _is_stump_by_custom_data(cell):
				_create_tree_for_cell(cell)
	else:
		for cell in stump_cells:
			if _tile_map.get_cell_source_id(cell) != -1:
				_create_tree_for_cell(cell)

func _is_stump_by_custom_data(cell: Vector2i) -> bool:
	var tile_data: TileData = _tile_map.get_cell_tile_data(cell)
	if tile_data == null or _tile_map.tile_set == null:
		return false
	if _tile_map.tile_set.get_custom_data_layer_by_name(stump_custom_data_name) == -1:
		push_warning("TreeGenerator: TileSet has no custom-data layer named '%s'." % stump_custom_data_name)
		return false
	return tile_data.get_custom_data(stump_custom_data_name) == stump_custom_data_value

func _create_tree_for_cell(cell: Vector2i) -> void:
	var cell_position := to_local(_tile_map.to_global(_tile_map.map_to_local(cell)))
	var grid_origin_position := to_local(
		_tile_map.to_global(_tile_map.map_to_local(Vector2i.ZERO))
	)
	var sprite_center := origin_tree_position + cell_position - grid_origin_position
	var scaled_half_height := tree_texture.get_height() * tree_scale.y * 0.5

	var pivot := Node2D.new()
	pivot.name = "Tree_%d_%d" % [cell.x, cell.y]
	pivot.position = sprite_center + Vector2(0.0, scaled_half_height)
	pivot.z_index = tree_z_index
	pivot.z_as_relative = true
	pivot.set_script(TreeWindScript)
	pivot.set("sway_amplitude_degrees", randf_range(sway_amplitude_min, sway_amplitude_max))
	pivot.set("sway_speed", randf_range(sway_speed_min, sway_speed_max))
	pivot.set("sway_phase", randf_range(0.0, TAU))

	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	sprite.texture = tree_texture
	sprite.centered = true
	sprite.position = Vector2(0.0, -tree_texture.get_height() * 0.5)
	sprite.scale = tree_scale
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	pivot.add_child(sprite)
	
	sprite.modulate = Color.WHITE
	sprite.self_modulate = Color.WHITE

	var occluder := Node.new()
	occluder.name = "TreeOccluder"
	occluder.set_script(TreeOccluderScript)
	pivot.add_child(occluder)

	_trees_container.add_child(pivot)

const TreeWindScript: Script = preload("res://Scripts/Visual/Trees/TreeWind.gd")
const TreeOccluderScript: Script = preload("res://Scripts/Visual/Trees/TreeOccluder.gd")
