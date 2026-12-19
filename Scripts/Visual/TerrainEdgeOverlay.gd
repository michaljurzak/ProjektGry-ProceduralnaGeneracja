class_name TerrainEdgeOverlay

extends Node2D

## Hex edge-overflow decal renderer. This does not create a second grid and

## does not alter the logical TileMapLayer, movement, or pathfinding.

signal terrain_changed(map_cell: Vector2i, terrain_id: int)

@export var hex_grid: TileMapLayer

@export var edge_styles: Array[TerrainEdgeStyle] = []

@export_group("TileSet Custom Data")

@export var terrain_custom_data_name: StringName = &"terrain_type"

@export var edge_style_custom_data_name: StringName = &"edge_style_id"

@export_range(0, 255, 1) var default_terrain_id: int = 0

## If edge_style_id is absent, use terrain_type as the style ID.

@export var fallback_style_id_to_terrain: bool = true

@export_group("Decal Rendering")

## For 32x32 hex tiles, begin with 32x32. Use larger textures if the decal

## artwork needs to extend farther into the neighboring cell.

## The 32x8 source decals should be rotated 90 degrees clockwise first,
## giving an 8x32 image whose overflow side points right (+X).
@export var decal_draw_size: Vector2 = Vector2(8.0, 32.0)

@export var decal_center_offset: Vector2 = Vector2.ZERO

@export_range(-100, 100, 1) var overlay_z_index: int = 1

@export var debug_draw_edge_centers: bool = false

var _terrain_by_cell: Dictionary = {}

var _style_id_by_cell: Dictionary = {}

var _style_by_id: Dictionary = {}

var _uses_explicit_edge_style_layer: bool = false

var _draw_commands: Array[Dictionary] = []

func _ready() -> void:
	if hex_grid == null:
		var parent := get_parent()

		if parent != null:
			var candidate := parent.get_node_or_null("TileMapLayer")

			if candidate is TileMapLayer:
				hex_grid = candidate

	if hex_grid == null:
		push_error("TerrainEdgeOverlay: assign the logical hex TileMapLayer to 'hex_grid'.")
		set_process(false)
		return

	z_as_relative = false
	z_index = overlay_z_index

	_rebuild_style_lookup()
	_read_tile_data()
	_rebuild_all_edges()

func _rebuild_style_lookup() -> void:

	_style_by_id.clear()

	for style in edge_styles:

		if style == null:

			continue

		_style_by_id[style.style_id] = style

func _read_tile_data() -> void:

	_terrain_by_cell.clear()

	_style_id_by_cell.clear()

	_uses_explicit_edge_style_layer = hex_grid.tile_set != null and hex_grid.tile_set.get_custom_data_layer_by_name(edge_style_custom_data_name) != -1

	for cell in hex_grid.get_used_cells():

		var tile_data := hex_grid.get_cell_tile_data(cell)

		var terrain_id := default_terrain_id

		var style_id := -1

		if tile_data != null and hex_grid.tile_set != null:

			if hex_grid.tile_set.get_custom_data_layer_by_name(terrain_custom_data_name) != -1:

				var terrain_value: Variant = tile_data.get_custom_data(terrain_custom_data_name)

				if terrain_value != null:

					terrain_id = _variant_to_int(terrain_value, default_terrain_id)

			if _uses_explicit_edge_style_layer:

				var style_value: Variant = tile_data.get_custom_data(edge_style_custom_data_name)

				style_id = _variant_to_int(style_value, -1)

		if not _uses_explicit_edge_style_layer and fallback_style_id_to_terrain:

			style_id = terrain_id

		_terrain_by_cell[cell] = terrain_id

		_style_id_by_cell[cell] = style_id

func _variant_to_int(value: Variant, fallback: int) -> int:

	if value is int:

		return int(value)

	if value is float:

		return int(value)

	if value is String or value is StringName:

		var parsed := str(value).to_int()

		return parsed

	return fallback

## Changes terrain for a TileMapLayer cell (column, row), not axial coordinates.

func set_cell_terrain(column: int, row: int, terrain_id: int) -> void:

	var cell := Vector2i(column, row)

	if hex_grid == null or hex_grid.get_cell_source_id(cell) == -1:

		push_warning("TerrainEdgeOverlay: cannot set terrain on empty map cell %s." % cell)

		return

	_terrain_by_cell[cell] = terrain_id

	if not _uses_explicit_edge_style_layer and fallback_style_id_to_terrain:

		_style_id_by_cell[cell] = terrain_id

	_rebuild_all_edges()

	terrain_changed.emit(cell, terrain_id)

	queue_redraw()

func get_cell_terrain(column: int, row: int) -> int:

	return int(_terrain_by_cell.get(Vector2i(column, row), default_terrain_id))

## Assigns or disables the decal family for one tile at runtime.

## Pass -1 to disable overflow decals on this tile.

func set_cell_edge_style(column: int, row: int, style_id: int) -> void:

	var cell := Vector2i(column, row)

	if hex_grid == null or hex_grid.get_cell_source_id(cell) == -1:

		push_warning("TerrainEdgeOverlay: cannot set edge style on empty map cell %s." % cell)

		return

	_style_id_by_cell[cell] = style_id

	_rebuild_all_edges()

	queue_redraw()

func refresh() -> void:

	if hex_grid == null:

		return

	_rebuild_style_lookup()

	_read_tile_data()

	_rebuild_all_edges()

	queue_redraw()

func _rebuild_all_edges() -> void:

	_draw_commands.clear()

	if hex_grid == null:

		return

	var cells: Array[Vector2i] = hex_grid.get_used_cells()

	var neighbors_by_cell: Dictionary = {}

	var active_directed_edges: Dictionary = {}

	# Cache each cell's six neighbors in clockwise screen-space order.

	for cell in cells:

		neighbors_by_cell[cell] = _get_sorted_neighbors(cell)

	# Decide exactly one owner for every shared edge. The higher-priority

	# eligible tile owns the decal. Equal priorities use a stable coordinate

	# tie-break so the edge is never drawn twice.

	for cell in cells:

		var neighbors: Array = neighbors_by_cell[cell]

		var source_style := _get_style_for_cell(cell)

		for neighbor_variant in neighbors:

			var neighbor: Vector2i = neighbor_variant

			if not _is_cell_before(cell, neighbor):

				continue

			if not _terrain_by_cell.has(neighbor):

				continue

			var source_terrain := get_cell_terrain(cell.x, cell.y)

			var target_terrain := get_cell_terrain(neighbor.x, neighbor.y)

			if source_terrain == target_terrain:

				continue

			var target_style := _get_style_for_cell(neighbor)

			var source_can := source_style != null and source_style.can_overflow_to(target_terrain)

			var target_can := target_style != null and target_style.can_overflow_to(source_terrain)

			if not source_can and not target_can:

				continue

			var source_owns := false

			if source_can and not target_can:

				source_owns = true

			elif target_can and not source_can:

				source_owns = false

			else:

				if source_style.priority > target_style.priority:

					source_owns = true

				elif source_style.priority < target_style.priority:

					source_owns = false

				else:

					source_owns = _is_cell_before(cell, neighbor)

			var owner := cell if source_owns else neighbor

			var other := neighbor if source_owns else cell

			active_directed_edges[_directed_edge_key(owner, other)] = true

	# Choose the four-way decal variant based on whether the previous and next

	# edges around the same hex also have an active decal.

	for cell in cells:

		var neighbors: Array = neighbors_by_cell[cell]

		if neighbors.size() != 6:

			continue

		var style := _get_style_for_cell(cell)

		if style == null:

			continue

		for i in range(6):

			var neighbor: Vector2i = neighbors[i]

			if not active_directed_edges.has(_directed_edge_key(cell, neighbor)):

				continue

			var previous_neighbor: Vector2i = neighbors[(i + 5) % 6]

			var next_neighbor: Vector2i = neighbors[(i + 1) % 6]

			var connects_left := active_directed_edges.has(_directed_edge_key(cell, previous_neighbor))

			var connects_right := active_directed_edges.has(_directed_edge_key(cell, next_neighbor))

			var texture := style.get_decal(connects_left, connects_right)

			if texture == null:

				continue

			var source_center := _cell_local_position(cell)

			var neighbor_center := _cell_local_position(neighbor)

			var edge_center := _get_shared_hex_edge_center(cell, neighbor)

			var outward_angle := (neighbor_center - source_center).angle()

			_draw_commands.append({

				"texture": texture,

				"position": edge_center + decal_center_offset.rotated(outward_angle),

				"edge_center": edge_center,

				"angle": outward_angle,

				"priority": style.priority,

				"cell": cell

			})

	# Lower priorities are drawn first; higher-priority decals are visually on top.

	_draw_commands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:

		return int(a["priority"]) < int(b["priority"])

	)

func _draw() -> void:

	for command in _draw_commands:

		var texture: Texture2D = command["texture"]

		var center: Vector2 = command["position"]

		var angle: float = command["angle"]

		draw_set_transform(center, angle, Vector2.ONE)

		draw_texture_rect(

			texture,

			Rect2(-decal_draw_size * 0.5, decal_draw_size),

			false

		)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	if debug_draw_edge_centers:

		for command in _draw_commands:

			draw_circle(command["edge_center"], 1.5, Color.MAGENTA)

func _get_style_for_cell(cell: Vector2i) -> TerrainEdgeStyle:

	var style_id := int(_style_id_by_cell.get(cell, -1))

	return _style_by_id.get(style_id) as TerrainEdgeStyle

func _get_sorted_neighbors(cell: Vector2i) -> Array[Vector2i]:

	var neighbors: Array[Vector2i] = []

	for neighbor in hex_grid.get_surrounding_cells(cell):

		# Keep all six directions, including empty cells, so left/right variant

		# selection always refers to the same geometric edge on every hex.

		neighbors.append(neighbor)

	var center := _cell_local_position(cell)

	neighbors.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:

		return (_cell_local_position(a) - center).angle() < (_cell_local_position(b) - center).angle()

	)

	return neighbors

## Returns the midpoint of the actual polygon edge shared with the neighbor.
## Vertex order matches GridControl.gd's flat-topped hex outline.
func _get_shared_hex_edge_center(cell: Vector2i, neighbor: Vector2i) -> Vector2:
	var tile_size := Vector2(hex_grid.tile_set.tile_size)
	var half_w := tile_size.x * 0.5
	var quarter_w := tile_size.x * 0.25
	var half_h := tile_size.y * 0.5

	var vertices: Array[Vector2] = [
		Vector2(-quarter_w, -half_h),
		Vector2(quarter_w, -half_h),
		Vector2(half_w, 0.0),
		Vector2(quarter_w, half_h),
		Vector2(-quarter_w, half_h),
		Vector2(-half_w, 0.0)
	]

	var center := _cell_local_position(cell)
	var neighbor_direction := (_cell_local_position(neighbor) - center).normalized()
	var best_alignment := -INF
	var best_midpoint := Vector2.ZERO
	var cell_map_origin := hex_grid.map_to_local(cell)

	# Find the polygon edge whose outward normal faces the neighboring cell.
	for i in range(6):
		var midpoint_in_grid := (vertices[i] + vertices[(i + 1) % 6]) * 0.5
		var midpoint_in_overlay := to_local(hex_grid.to_global(cell_map_origin + midpoint_in_grid))
		var outward_direction := (midpoint_in_overlay - center).normalized()
		var alignment := outward_direction.dot(neighbor_direction)
		if alignment > best_alignment:
			best_alignment = alignment
			best_midpoint = midpoint_in_overlay

	return best_midpoint


func _cell_local_position(cell: Vector2i) -> Vector2:

	return to_local(hex_grid.to_global(hex_grid.map_to_local(cell)))

func _is_cell_before(a: Vector2i, b: Vector2i) -> bool:

	return a.x < b.x or (a.x == b.x and a.y < b.y)

func _directed_edge_key(from_cell: Vector2i, to_cell: Vector2i) -> String:

	return "%d,%d>%d,%d" % [from_cell.x, from_cell.y, to_cell.x, to_cell.y]
