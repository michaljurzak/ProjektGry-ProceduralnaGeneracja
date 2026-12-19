
extends Node2D

var valid_tiles: Array[Vector2i] = []
var tile_size: Vector2 = Vector2.ZERO

# Attack visualization.
var attack_range_tiles: Array[Vector2i] = []
var attack_target_tiles: Array[Vector2i] = []

# Movement visualization colors.
@export var fill_color: Color = Color(0.5, 0.5, 0.5, 0.2)
@export var line_color: Color = Color(0.8, 0.8, 0.8, 0.8)
@export var line_width: float = 2.0

# Attack visualization colors.
@export var attack_range_color: Color = Color("#995052")
@export var attack_target_color: Color = Color("#ff3030")

@export var attack_range_width: float = 2.5
@export var attack_target_width: float = 3.0


func _ready() -> void:
	# Render highlights above terrain transitions.
	z_as_relative = false
	z_index = 3


# Existing movement-range functionality.
func update_zone(tiles: Array[Vector2i], size: Vector2) -> void:
	valid_tiles = tiles
	tile_size = size
	queue_redraw()


func update_attack_zone(
	range_area_tiles: Array[Vector2i],
	target_tiles: Array[Vector2i],
	size: Vector2
) -> void:
	valid_tiles.clear()
	attack_range_tiles = range_area_tiles
	attack_target_tiles = target_tiles
	tile_size = size
	queue_redraw()


func clear_zone() -> void:
	valid_tiles.clear()
	attack_range_tiles.clear()
	attack_target_tiles.clear()
	queue_redraw()


func _draw() -> void:
	for grid_pos in valid_tiles:
		var points := get_hex_points(grid_pos)
		draw_polygon(points, [fill_color])
		draw_polyline(points, line_color, line_width, true)

	# Draw only the outer perimeter of the complete attack-range area.
	var range_set: Dictionary = {}
	for cell in attack_range_tiles:
		range_set[cell] = true

	var parent_layer := get_parent() as TileMapLayer
	if parent_layer != null:
		for cell in attack_range_tiles:
			var points := get_hex_points(cell)
			var center := parent_layer.map_to_local(cell)

			# Each pair of consecutive vertices represents one hex edge.
			for i in range(6):
				var point_a: Vector2 = points[i]
				var point_b: Vector2 = points[i + 1]
				var midpoint := (point_a + point_b) * 0.5
				var outward := (midpoint - center).normalized()

				# Check which tile lies immediately outside this edge.
				var probe: Vector2 = midpoint + outward * (min(tile_size.x, tile_size.y) * 0.15)
				var neighbor := parent_layer.local_to_map(probe)

				# Shared edges inside the attack area are not drawn.
				if not range_set.has(neighbor):
					draw_line(
						point_a,
						point_b,
						attack_range_color,
						attack_range_width,
						true
					)

	# Target highlights remain complete red hex outlines.
	for grid_pos in attack_target_tiles:
		var points := get_hex_points(grid_pos)
		draw_polyline(points, attack_target_color, attack_target_width, true)


# Flat-topped hex geometry matching GridControl.gd.
func get_hex_points(grid_pos: Vector2i) -> PackedVector2Array:
	var parent_layer := get_parent() as TileMapLayer

	if parent_layer == null:
		return PackedVector2Array()

	var center: Vector2 = parent_layer.map_to_local(grid_pos)

	var half_w := tile_size.x / 2.0
	var quarter_w := tile_size.x / 4.0
	var half_h := tile_size.y / 2.0

	return PackedVector2Array([
		center + Vector2(-quarter_w, -half_h),
		center + Vector2(quarter_w, -half_h),
		center + Vector2(half_w, 0),
		center + Vector2(quarter_w, half_h),
		center + Vector2(-quarter_w, half_h),
		center + Vector2(-half_w, 0),
		center + Vector2(-quarter_w, -half_h)
	])
