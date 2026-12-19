class_name TerrainEdgeStyle
extends Resource

## One configurable family of edge decals. Assign a different style_id to
## individual TileSet tiles through the edge_style_id custom-data layer.

@export var style_id: int = 0
@export var allow_overflow: bool = false
@export var priority: int = 0

## Empty means this style may overflow onto any different terrain type.
@export var allowed_target_terrain_ids: Array[int] = []

@export_group("Decal Variants")
## Source textures are oriented with their overflow pointing to the RIGHT (+X).
## Their canvas is centered on the shared edge midpoint when drawn.
@export var decal_none: Texture2D
@export var decal_connect_left: Texture2D
@export var decal_connect_right: Texture2D
@export var decal_connect_both: Texture2D


func can_overflow_to(terrain_id: int) -> bool:
	if not allow_overflow:
		return false
	return allowed_target_terrain_ids.is_empty() or allowed_target_terrain_ids.has(terrain_id)


func get_decal(connect_left: bool, connect_right: bool) -> Texture2D:
	if connect_left and connect_right:
		return decal_connect_both
	if connect_left:
		return decal_connect_left
	if connect_right:
		return decal_connect_right
	return decal_none
