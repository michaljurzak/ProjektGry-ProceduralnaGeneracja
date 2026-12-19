
extends Node
class_name TreeOccluder

@export_node_path("Sprite2D") var sprite_path: NodePath = ^"../Sprite"

@export_group("Detection")
@export var unit_group: StringName = &"units"
@export var unit_feet_offset: Vector2 = Vector2.ZERO
@export var depth_tolerance: float = 1.0
@export_range(0.1, 3.0, 0.1) var unit_refresh_interval: float = 0.5
@export_range(0.016, 0.2, 0.001) var update_interval: float = 0.033
@export_range(1, 16, 1) var max_tracked_units: int = 16

@export_group("Transparency")
@export_range(1.0, 1000.0, 1.0) var occlusion_radius: float = 40.0
@export_range(0.0, 500.0, 1.0) var feather_distance: float = 20.0
@export_range(0.0, 1.0, 0.01) var max_transparency: float = 0.5

const DITHER_SHADER: Shader = preload(
	"res://Scripts/Visual/Trees/TreeOcclusionDither.gdshader"
)

# Shared between all TreeOccluder instances.
# This prevents every tree from independently scanning the unit group.
static var _shared_unit_cache: Dictionary = {}

var _sprite: Sprite2D
var _tree_pivot: Node2D
var _material: ShaderMaterial

var _cached_units: Array[Node2D] = []
var _tracked_positions := PackedVector2Array()

var _next_update_usec: int = 0


func _ready() -> void:
	_sprite = get_node_or_null(sprite_path) as Sprite2D
	_tree_pivot = get_parent() as Node2D

	if _tree_pivot == null:
		push_error("TreeOccluder: Parent must be a Node2D.")
		set_process(false)
		return

	if _sprite == null:
		push_error("TreeOccluder: Sprite2D not found.")
		set_process(false)
		return

	_material = ShaderMaterial.new()
	_material.shader = DITHER_SHADER
	_sprite.material = _material

	_apply_shader_parameters()

	_update_occlusion()


func _process(_delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()

	if now_usec < _next_update_usec:
		return

	_next_update_usec = now_usec + int(update_interval * 1000000.0)

	_refresh_unit_cache_if_needed()
	_update_occlusion()


# Refreshes the shared unit list only when its cache expires.
func _refresh_unit_cache_if_needed() -> void:
	var now_msec: int = Time.get_ticks_msec()
	var cache: Dictionary = _shared_unit_cache.get(unit_group, {})

	if cache.is_empty() or now_msec >= int(cache["expires_at"]):
		var units: Array[Node2D] = []

		for candidate in get_tree().get_nodes_in_group(unit_group):
			if candidate is Node2D and not candidate.is_queued_for_deletion():
				units.append(candidate as Node2D)

		var refresh_time := maxi(
			1,
			roundi(unit_refresh_interval * 1000.0)
		)

		cache = {
			"expires_at": now_msec + refresh_time,
			"units": units
		}

		_shared_unit_cache[unit_group] = cache

	_cached_units = cache["units"]


func _update_occlusion() -> void:
	if _material == null:
		return

	var next_positions := PackedVector2Array()

	if not _cached_units.is_empty():
		var tree_base: Vector2 = _tree_pivot.global_position
		var sprite_rect: Rect2 = _get_sprite_world_rect()

		for unit in _cached_units:
			if not is_instance_valid(unit):
				continue

			if unit.is_queued_for_deletion():
				continue

			if not unit.is_in_group(unit_group):
				continue

			var feet: Vector2 = unit.global_position + unit_feet_offset

			# Only units behind the tree.
			if feet.y >= tree_base.y - depth_tolerance:
				continue

			# Only units close to the visible sprite.
			if _distance_to_rect(feet, sprite_rect) > occlusion_radius:
				continue

			next_positions.append(feet)

			if next_positions.size() >= max_tracked_units:
				break

	# Avoid uploading shader parameters if nothing changed.
	if next_positions == _tracked_positions:
		return

	_tracked_positions = next_positions

	_material.set_shader_parameter(
		"occlusion_enabled",
		not _tracked_positions.is_empty()
	)

	_material.set_shader_parameter(
		"unit_count",
		_tracked_positions.size()
	)

	_material.set_shader_parameter(
		"unit_positions",
		_tracked_positions
	)


func _get_sprite_world_rect() -> Rect2:
	var rect: Rect2 = _sprite.get_rect()
	var transform: Transform2D = _sprite.get_global_transform()

	var a: Vector2 = transform * rect.position
	var b: Vector2 = transform * Vector2(rect.end.x, rect.position.y)
	var c: Vector2 = transform * rect.end
	var d: Vector2 = transform * Vector2(rect.position.x, rect.end.y)

	var left: float = minf(minf(a.x, b.x), minf(c.x, d.x))
	var right: float = maxf(maxf(a.x, b.x), maxf(c.x, d.x))
	var top: float = minf(minf(a.y, b.y), minf(c.y, d.y))
	var bottom: float = maxf(maxf(a.y, b.y), maxf(c.y, d.y))

	return Rect2(
		Vector2(left, top),
		Vector2(right - left, bottom - top)
	)


func _distance_to_rect(point: Vector2, rect: Rect2) -> float:
	var nearest := Vector2(
		clampf(point.x, rect.position.x, rect.end.x),
		clampf(point.y, rect.position.y, rect.end.y)
	)

	return point.distance_to(nearest)


func _apply_shader_parameters() -> void:
	_material.set_shader_parameter("occlusion_radius", occlusion_radius)
	_material.set_shader_parameter("feather_distance", feather_distance)
	_material.set_shader_parameter("max_transparency", max_transparency)
