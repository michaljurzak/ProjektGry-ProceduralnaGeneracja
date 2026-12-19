extends Resource
class_name MapPattern

enum Archetype {
	ANCIENT_GROVE,     # Dense stump/tree groves with tactical clearings
	DRYLANDS,          # Sand-dominant dunes with a small oasis
	MARSHLANDS,        # Mud-heavy wetlands & shallow channels
	MAJOR_BASIN,       # One large central body of water + shallow rim/fords
	RIVER_DIVIDE,      # Split battlefield with a navigable shallow crossing
	SUNKEN_RING,       # Organic bumpy ring moat framing a central duel clearing
	LAKE_ISLAND,       # Ring/body of water framing a grassy central island
	OASIS,             # Arid sands with a central watering hole & rim foliage
	DEEP_WOODS,        # Heavy timber/stump maze with tight tactical lanes
	TIMBER_HOLLOWS,    # Clearings/glades encircled by dense forest clusters
}

@export var pattern_name: String = "Ancient Grove"
@export var archetype: Archetype = Archetype.ANCIENT_GROVE
@export_range(0.0, 10.0, 0.1) var selection_weight: float = 1.0

@export_group("Base & Patches")
@export var base_atlas_override: Vector2i = Vector2i(-1, -1) # (-1,-1) = grass
@export_range(0.0, 1.0, 0.01) var mud_weight: float = 0.25
@export_range(0.0, 1.0, 0.01) var sand_weight: float = 0.15
@export_range(0.01, 0.25, 0.005) var noise_frequency: float = 0.09

@export_group("Water & Obstacles")
@export_range(0.0, 1.0, 0.01) var water_probability: float = 0.65
@export_range(0.0, 1.0, 0.01) var shallow_ratio: float = 0.45
@export_range(0.0, 1.0, 0.01) var tree_density: float = 0.12
@export var cluster_trees: bool = true
@export var allow_adjacent_stumps: bool = false
@export var carve_spawn_ford: bool = true
