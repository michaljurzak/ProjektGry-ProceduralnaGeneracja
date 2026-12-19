extends Node2D
class_name ProceduralMap

# --------------------------------------------------
# CONFIGURATION
# --------------------------------------------------

@export_group("Map Size")
@export_range(5, 200, 1) var map_width: int = 30
@export_range(5, 200, 1) var map_height: int = 20

@export_group("Random Seed")
# 0 = generate a new seed. Any other value = reproducible generation.
@export var generation_seed: int = 0

@export_group("Patterns")
@export var patterns: Array[MapPattern] = []
@export var random_pattern: bool = true
@export_range(0, 16, 1) var fixed_pattern_index: int = 0

@export_group("Terrain")
@export var terrain_source_id: int = 0

@export var grass_atlas: Vector2i = Vector2i(0, 0)
@export var stump_atlas: Vector2i = Vector2i(1, 0)
@export var white_flowers_many_atlas: Vector2i = Vector2i(2, 0)
@export var white_flowers_few_atlas: Vector2i = Vector2i(3, 0)
@export var red_flowers_few_atlas: Vector2i = Vector2i(4, 0)

@export var deep_water_atlas: Vector2i = Vector2i(0, 1)
@export var shallow_water_atlas: Vector2i = Vector2i(1, 1)
@export var mud_atlas: Vector2i = Vector2i(0, 2)
@export var sand_atlas: Vector2i = Vector2i(0, 3)

@export_range(0.0, 1.0, 0.01) var water_chance: float = 0.65
@export_range(0.0, 1.0, 0.01) var river_chance: float = 0.35
@export_range(0.0, 1.0, 0.01) var tree_density: float = 0.12

@export_group("Flower Grass")
@export_range(0.0, 1.0, 0.01) var flower_grass_chance: float = 0.14
@export_range(0.0, 1.0, 0.01) var many_white_weight: float = 0.20
@export_range(0.0, 1.0, 0.01) var few_white_weight: float = 0.50
@export_range(0.0, 1.0, 0.01) var few_red_weight: float = 0.30
@export_range(0.0, 1.0, 0.05) var flower_clumping: float = 0.65

@export_group("Node References")
@export var tile_map_path: NodePath = ^"TileMapLayer"
@export var tree_generator_path: NodePath = ^"TreeGenerator"
@export var encounter_generator_path: NodePath = ^"EncounterGenerator"
@export var terrain_edge_overlay_path: NodePath = ^"TerrainEdgeOverlay"

signal map_generated

# --------------------------------------------------
# REFERENCES & STATE
# --------------------------------------------------

var tile_map: TileMapLayer
var tree_generator: TreeGenerator
var encounter_generator: EncounterGenerator
var terrain_edge_overlay: TerrainEdgeOverlay

var rng := RandomNumberGenerator.new()
var patch_noise := FastNoiseLite.new()
var grove_noise := FastNoiseLite.new()

var actual_seed: int = 0
var active_pattern: MapPattern

var water_cells: Dictionary = {}
var shallow_water_cells: Dictionary = {}
var stump_cells: Dictionary = {}


# --------------------------------------------------
# INITIALIZATION
# --------------------------------------------------

func _ready() -> void:
	tile_map = get_node_or_null(tile_map_path) as TileMapLayer
	tree_generator = get_node_or_null(tree_generator_path) as TreeGenerator
	encounter_generator = get_node_or_null(encounter_generator_path) as EncounterGenerator
	terrain_edge_overlay = get_node_or_null(terrain_edge_overlay_path) as TerrainEdgeOverlay

	if not _validate_references():
		return

	if patterns.is_empty():
		patterns = _build_default_patterns()

	generate_map()


func _validate_references() -> bool:
	if tile_map == null or tile_map.tile_set == null:
		push_error("ProceduralMap: TileMapLayer or TileSet is missing.")
		return false
	if terrain_source_id < 0:
		push_error("ProceduralMap: Invalid terrain source ID.")
		return false
	if encounter_generator == null or not encounter_generator.validate_references():
		push_error("ProceduralMap: EncounterGenerator missing or invalid.")
		return false
	return true


func _build_default_patterns() -> Array[MapPattern]:
	var list: Array[MapPattern] = []

	var grove := MapPattern.new()
	grove.pattern_name = "Ancient Grove"
	grove.archetype = MapPattern.Archetype.ANCIENT_GROVE
	grove.selection_weight = 1.3
	grove.mud_weight = 0.22
	grove.sand_weight = 0.04
	grove.water_probability = 0.35
	grove.tree_density = 0.24
	grove.cluster_trees = true
	grove.allow_adjacent_stumps = false
	list.append(grove)

	var dry := MapPattern.new()
	dry.pattern_name = "Drylands"
	dry.archetype = MapPattern.Archetype.DRYLANDS
	dry.selection_weight = 1.1
	dry.base_atlas_override = sand_atlas
	dry.mud_weight = 0.05
	dry.sand_weight = 0.70
	dry.water_probability = 0.30
	dry.tree_density = 0.05
	dry.cluster_trees = false
	list.append(dry)

	var marsh := MapPattern.new()
	marsh.pattern_name = "Marshlands"
	marsh.archetype = MapPattern.Archetype.MARSHLANDS
	marsh.selection_weight = 1.1
	marsh.base_atlas_override = mud_atlas
	marsh.mud_weight = 0.58
	marsh.sand_weight = 0.03
	marsh.water_probability = 0.80
	marsh.shallow_ratio = 0.75
	marsh.tree_density = 0.12
	list.append(marsh)

	var basin := MapPattern.new()
	basin.pattern_name = "Major Basin"
	basin.archetype = MapPattern.Archetype.MAJOR_BASIN
	basin.selection_weight = 1.0
	basin.mud_weight = 0.30
	basin.sand_weight = 0.25
	basin.water_probability = 1.0
	basin.shallow_ratio = 0.40
	basin.tree_density = 0.09
	list.append(basin)

	var divide := MapPattern.new()
	divide.pattern_name = "River Divide"
	divide.archetype = MapPattern.Archetype.RIVER_DIVIDE
	divide.selection_weight = 1.0
	divide.mud_weight = 0.35
	divide.sand_weight = 0.20
	divide.water_probability = 1.0
	divide.shallow_ratio = 0.35
	divide.tree_density = 0.11
	list.append(divide)

	var ring := MapPattern.new()
	ring.pattern_name = "Sunken Ring"
	ring.archetype = MapPattern.Archetype.SUNKEN_RING
	ring.selection_weight = 0.95
	ring.mud_weight = 0.45
	ring.sand_weight = 0.30
	ring.water_probability = 0.95
	ring.shallow_ratio = 0.65
	ring.tree_density = 0.08
	list.append(ring)

	var island := MapPattern.new()
	island.pattern_name = "Lake Island"
	island.archetype = MapPattern.Archetype.LAKE_ISLAND
	island.selection_weight = 1.0
	island.mud_weight = 0.20
	island.sand_weight = 0.35
	island.water_probability = 1.0
	island.shallow_ratio = 0.42
	island.tree_density = 0.14
	island.cluster_trees = true
	list.append(island)

	var oasis := MapPattern.new()
	oasis.pattern_name = "Oasis"
	oasis.archetype = MapPattern.Archetype.OASIS
	oasis.selection_weight = 1.0
	oasis.base_atlas_override = sand_atlas
	oasis.mud_weight = 0.35
	oasis.sand_weight = 0.65
	oasis.water_probability = 1.0
	oasis.shallow_ratio = 0.55
	oasis.tree_density = 0.16
	oasis.cluster_trees = true
	list.append(oasis)

	var deep_woods := MapPattern.new()
	deep_woods.pattern_name = "Deep Woods"
	deep_woods.archetype = MapPattern.Archetype.DEEP_WOODS
	deep_woods.selection_weight = 1.0
	deep_woods.mud_weight = 0.28
	deep_woods.sand_weight = 0.02
	deep_woods.water_probability = 0.25
	deep_woods.shallow_ratio = 0.80
	deep_woods.tree_density = 0.32
	deep_woods.cluster_trees = true
	deep_woods.allow_adjacent_stumps = false
	list.append(deep_woods)

	var hollows := MapPattern.new()
	hollows.pattern_name = "Timber Hollows"
	hollows.archetype = MapPattern.Archetype.TIMBER_HOLLOWS
	hollows.selection_weight = 1.0
	hollows.mud_weight = 0.18
	hollows.sand_weight = 0.10
	hollows.water_probability = 0.45
	hollows.shallow_ratio = 0.60
	hollows.tree_density = 0.25
	hollows.cluster_trees = true
	hollows.allow_adjacent_stumps = false
	list.append(hollows)

	return list


# --------------------------------------------------
# MAIN GENERATION
# --------------------------------------------------

func generate_map() -> void:
	_initialize_rng()
	_clear_previous_generation()

	active_pattern = _select_pattern()
	_configure_noise()
	
	print("[Map] random=%s fixed_idx=%d picked=%s seed=%d" % [
		str(random_pattern),
		fixed_pattern_index,
		active_pattern.pattern_name,
		actual_seed,
	])


	_generate_base_and_biomes()
	_generate_pattern_water()
	_generate_tree_stumps()
	
	encounter_generator.generate_encounter(self, rng)
	tile_map.initialize_navigation_grid()
	
	

	if terrain_edge_overlay != null:
		terrain_edge_overlay.refresh()

	if tree_generator != null:
		seed(actual_seed)
		tree_generator.generate_trees()
		
	map_generated.emit()


func _initialize_rng() -> void:
	actual_seed = randi() if generation_seed == 0 else generation_seed
	rng.seed = actual_seed


func _clear_previous_generation() -> void:
	tile_map.clear()
	water_cells.clear()
	shallow_water_cells.clear()
	stump_cells.clear()
	encounter_generator.clear_units()


func _select_pattern() -> MapPattern:
	if patterns.is_empty():
		patterns = _build_default_patterns()

	if not random_pattern:
		return patterns[clampi(fixed_pattern_index, 0, patterns.size() - 1)]

	var total_weight := 0.0
	for p in patterns:
		if p != null:
			total_weight += maxf(0.0, p.selection_weight)

	if total_weight <= 0.0:
		return patterns[rng.randi_range(0, patterns.size() - 1)]

	var roll := rng.randf() * total_weight
	var acc := 0.0
	for p in patterns:
		if p == null:
			continue
		var w := maxf(0.0, p.selection_weight)
		if w <= 0.0:
			continue
		acc += w
		if roll < acc:
			return p

	return patterns[patterns.size() - 1]



func _configure_noise() -> void:
	patch_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	patch_noise.fractal_octaves = 3
	patch_noise.seed = actual_seed
	patch_noise.frequency = active_pattern.noise_frequency

	grove_noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	grove_noise.fractal_octaves = 2
	grove_noise.seed = actual_seed ^ 0x5F3759DF
	grove_noise.frequency = active_pattern.noise_frequency * 1.5


func _bumpy_radius_norm(cell: Vector2i, center: Vector2, max_r: float, wobble_strength: float) -> float:
	var delta := Vector2(float(cell.x), float(cell.y)) - center
	var angle := atan2(delta.y, delta.x)
	var wave := sin(angle * 3.0 + float(actual_seed % 17)) * 0.5 + cos(angle * 5.0 - float(actual_seed % 11)) * 0.5
	var n := patch_noise.get_noise_2d(float(cell.x) * 1.4, float(cell.y) * 1.4)
	return (delta.length() / max_r) + (wave * 0.55 + n * 0.45) * wobble_strength


# --------------------------------------------------
# BIOME & WATER PATTERNS
# --------------------------------------------------

func _generate_base_and_biomes() -> void:
	var base_atlas := active_pattern.base_atlas_override if active_pattern.base_atlas_override.x >= 0 else grass_atlas
	var center := Vector2(float(map_width) * 0.5, float(map_height) * 0.5)
	var max_r := maxf(1.0, minf(float(map_width), float(map_height)) * 0.5)

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			var n := patch_noise.get_noise_2d(float(x), float(y))
			var atlas := base_atlas

			match active_pattern.archetype:
				MapPattern.Archetype.DRYLANDS:
					atlas = grass_atlas if n < -0.35 else (mud_atlas if n > 0.45 else sand_atlas)
				MapPattern.Archetype.OASIS:
					var r_norm := _bumpy_radius_norm(cell, center, max_r, 0.18)
					if r_norm < 0.34:
						atlas = grass_atlas if n > -0.25 else mud_atlas
					elif r_norm < 0.52:
						atlas = sand_atlas
					else:
						atlas = sand_atlas if n < 0.38 else mud_atlas
				MapPattern.Archetype.MARSHLANDS:
					atlas = grass_atlas if n > 0.16 else mud_atlas
				MapPattern.Archetype.SUNKEN_RING:
					var r_norm := _bumpy_radius_norm(cell, center, max_r, 0.24)
					if r_norm < 0.30:
						atlas = grass_atlas
					elif r_norm < 0.62:
						atlas = mud_atlas if n > 0.05 else sand_atlas
					else:
						atlas = grass_atlas if n > 0.22 else mud_atlas
				MapPattern.Archetype.LAKE_ISLAND:
					var r_norm := _bumpy_radius_norm(cell, center, max_r, 0.20)
					if r_norm < 0.26:
						atlas = grass_atlas
					elif r_norm < 0.36:
						atlas = sand_atlas
					elif r_norm > 0.78:
						atlas = sand_atlas if n < 0.0 else grass_atlas
					else:
						atlas = mud_atlas if n > 0.25 else grass_atlas
				MapPattern.Archetype.DEEP_WOODS:
					atlas = mud_atlas if n > 0.22 else grass_atlas
				MapPattern.Archetype.TIMBER_HOLLOWS:
					var g := grove_noise.get_noise_2d(float(x), float(y))
					if g < -0.35:
						atlas = grass_atlas
					elif n > 0.34:
						atlas = mud_atlas
				_:
					if n > 0.28 and rng.randf() < active_pattern.mud_weight * 1.4:
						atlas = mud_atlas
					elif n < -0.32 and rng.randf() < active_pattern.sand_weight * 1.4:
						atlas = sand_atlas

			_set_terrain_cell(cell, atlas)


func _set_terrain_cell(cell: Vector2i, atlas: Vector2i) -> void:
	var final_atlas := _resolve_grass_atlas(cell) if atlas == grass_atlas else atlas
	tile_map.set_cell(cell, terrain_source_id, final_atlas)


func _generate_pattern_water() -> void:
	var effective_water_prob := clampf(active_pattern.water_probability * (water_chance / 0.65), 0.0, 1.0)
	if rng.randf() > effective_water_prob:
		return

	match active_pattern.archetype:
		MapPattern.Archetype.MAJOR_BASIN:
			_carve_major_basin()
		MapPattern.Archetype.RIVER_DIVIDE:
			_carve_river_divide()
		MapPattern.Archetype.SUNKEN_RING:
			_carve_sunken_ring_moat()
		MapPattern.Archetype.LAKE_ISLAND:
			_carve_lake_island()
		MapPattern.Archetype.OASIS:
			_carve_oasis_basin()
		MapPattern.Archetype.MARSHLANDS:
			_carve_marsh_pools()
		MapPattern.Archetype.DRYLANDS:
			_carve_oasis_pond()
		MapPattern.Archetype.ANCIENT_GROVE, MapPattern.Archetype.DEEP_WOODS, MapPattern.Archetype.TIMBER_HOLLOWS:
			if rng.randf() < river_chance * 0.6:
				_carve_river_divide()
			else:
				_carve_oasis_pond()

	if active_pattern.carve_spawn_ford:
		_ensure_spawn_access()


func _carve_sunken_ring_moat() -> void:
	var center := Vector2(float(map_width) * 0.5, float(map_height) * 0.5)
	var max_r := maxf(1.0, minf(float(map_width), float(map_height)) * 0.5)

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			var r_norm: float = _bumpy_radius_norm(cell, center, max_r, 0.24)
			if r_norm >= 0.34 and r_norm <= 0.58:
				var rim := r_norm <= 0.38 or r_norm >= 0.54
				_place_water(cell, rim or rng.randf() < active_pattern.shallow_ratio)


func _carve_lake_island() -> void:
	var center := Vector2(float(map_width) * 0.5, float(map_height) * 0.5)
	var max_r := maxf(1.0, minf(float(map_width), float(map_height)) * 0.5)

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			var r_norm: float = _bumpy_radius_norm(cell, center, max_r, 0.21)
			if r_norm >= 0.30 and r_norm <= 0.78:
				var is_shallow: bool = r_norm <= 0.36 or r_norm >= 0.72 or rng.randf() < active_pattern.shallow_ratio * 0.5
				_place_water(cell, is_shallow)

	var mid_y := map_height / 2
	for y in range(mid_y - 1, mid_y + 2):
		for x in range(map_width):
			var cell := Vector2i(x, y)
			if water_cells.has(cell):
				_place_water(cell, true)


func _carve_oasis_basin() -> void:
	var center := Vector2(float(map_width) * 0.5, float(map_height) * 0.5)
	var max_r := maxf(1.0, minf(float(map_width), float(map_height)) * 0.5)

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			var r_norm: float = _bumpy_radius_norm(cell, center, max_r, 0.16)
			if r_norm <= 0.25:
				_place_water(cell, r_norm >= 0.17 or rng.randf() < active_pattern.shallow_ratio)


func _carve_major_basin() -> void:
	var center := Vector2i(map_width / 2, map_height / 2)
	var radius := float(mini(map_width, map_height)) * 0.28

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			var wobble := patch_noise.get_noise_2d(float(x) * 1.6, float(y) * 1.6) * 2.2
			var d := float(hex_distance(center, cell)) + wobble
			if d <= radius:
				_place_water(cell, d > radius - 1.8)


func _carve_river_divide() -> void:
	var split_x := map_width / 2
	var half_width := maxi(1, map_width / 12)
	var phase := rng.randf() * TAU

	for y in range(map_height):
		var curve := int(round(sin(float(y) * 0.28 + phase) * 2.2))
		for dx in range(-half_width - 1, half_width + 2):
			var cell := Vector2i(split_x + curve + dx, y)
			if _is_inside_map(cell):
				_place_water(cell, abs(dx) >= half_width)

	var ford_y := rng.randi_range(maxi(2, map_height / 4), mini(map_height - 3, map_height * 3 / 4))
	for y in range(ford_y - 1, ford_y + 2):
		var curve := int(round(sin(float(y) * 0.28 + phase) * 2.2))
		for dx in range(-half_width - 1, half_width + 2):
			var cell := Vector2i(split_x + curve + dx, y)
			if water_cells.has(cell):
				_place_water(cell, true)


func _carve_marsh_pools() -> void:
	var pool_count := maxi(2, (map_width * map_height) / 140)
	for _i in range(pool_count):
		var center := Vector2i(rng.randi_range(2, map_width - 3), rng.randi_range(2, map_height - 3))
		var r := rng.randi_range(2, 4)
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var cell := center + Vector2i(dx, dy)
				if not _is_inside_map(cell):
					continue
				var d := hex_distance(center, cell)
				if d <= r and rng.randf() < 0.72:
					var is_shallow: bool = d >= r - 1 or rng.randf() < active_pattern.shallow_ratio
					_place_water(cell, is_shallow)


func _carve_oasis_pond() -> void:
	if map_width < 10 or map_height < 10:
		return
	var center := Vector2i(rng.randi_range(map_width / 3, map_width * 2 / 3), rng.randi_range(map_height / 3, map_height * 2 / 3))
	var radius := rng.randi_range(2, 3)
	for dx in range(-radius - 1, radius + 2):
		for dy in range(-radius - 1, radius + 2):
			var cell := center + Vector2i(dx, dy)
			if not _is_inside_map(cell):
				continue
			var d := hex_distance(center, cell)
			if d <= radius:
				_place_water(cell, d > radius - 1)


func _ensure_spawn_access() -> void:
	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			if _is_in_any_spawn_area(cell) and water_cells.has(cell):
				_place_water(cell, true)


func _place_water(cell: Vector2i, is_shallow: bool = false) -> void:
	if not _is_inside_map(cell):
		return
	water_cells[cell] = true
	if is_shallow:
		shallow_water_cells[cell] = true
	else:
		shallow_water_cells.erase(cell)
	tile_map.set_cell(cell, terrain_source_id, shallow_water_atlas if is_shallow else deep_water_atlas)


# --------------------------------------------------
# TREE / STUMP GENERATION
# --------------------------------------------------

func _generate_tree_stumps() -> void:
	var candidates: Array[Vector2i] = []

	for x in range(map_width):
		for y in range(map_height):
			var cell := Vector2i(x, y)
			if water_cells.has(cell) or _is_in_any_spawn_area(cell):
				continue

			var density := active_pattern.tree_density
			var g := grove_noise.get_noise_2d(float(x), float(y))

			match active_pattern.archetype:
				MapPattern.Archetype.ANCIENT_GROVE:
					if g < -0.05:
						density = 0.0
					else:
						density = clampf(density * clampf((g + 0.05) * 1.45, 0.35, 1.85), 0.0, 0.48)
				MapPattern.Archetype.DEEP_WOODS:
					var belt := 1.0 - minf(1.0, abs(patch_noise.get_noise_2d(float(x) * 0.8, float(y) * 0.8)) * 2.4)
					var pocket := 0.25 if g < -0.55 else 1.25
					density = clampf(density * (0.35 + belt * 1.2) * pocket, 0.0, 0.56)
				MapPattern.Archetype.TIMBER_HOLLOWS:
					var ring_band := 1.0 - clampf(abs(abs(g) - 0.32) * 4.5, 0.0, 1.0)
					density = clampf(density * (0.15 + ring_band * 2.1), 0.0, 0.46)
				MapPattern.Archetype.OASIS:
					var center := Vector2(float(map_width) * 0.5, float(map_height) * 0.5)
					var max_r := maxf(1.0, minf(float(map_width), float(map_height)) * 0.5)
					var r_norm: float = _bumpy_radius_norm(cell, center, max_r, 0.16)
					density *= 0.18 if (r_norm < 0.26 or r_norm > 0.52) else 1.55
				_:
					if active_pattern.cluster_trees:
						density *= clampf((g + 0.4) * 1.2, 0.15, 1.8)

			if rng.randf() <= density:
				candidates.append(cell)

	candidates.shuffle()

	var accepted: Array[Vector2i] = []
	for cell in candidates:
		if _has_adjacent_stump(cell, accepted):
			continue
		accepted.append(cell)
		stump_cells[cell] = true
		tile_map.set_cell(cell, terrain_source_id, stump_atlas)


func _has_adjacent_stump(cell: Vector2i, existing_stumps: Array[Vector2i]) -> bool:
	for neighbor in tile_map.get_surrounding_cells(cell):
		if existing_stumps.has(neighbor):
			return true
	return false


# --------------------------------------------------
# UTILITIES
# --------------------------------------------------

func _resolve_grass_atlas(cell: Vector2i) -> Vector2i:
	var chance := flower_grass_chance
	if active_pattern != null:
		match active_pattern.archetype:
			MapPattern.Archetype.ANCIENT_GROVE, MapPattern.Archetype.TIMBER_HOLLOWS:
				chance *= 1.35
			MapPattern.Archetype.LAKE_ISLAND, MapPattern.Archetype.OASIS:
				chance *= 1.15
			MapPattern.Archetype.MARSHLANDS, MapPattern.Archetype.DEEP_WOODS:
				chance *= 0.55
			MapPattern.Archetype.DRYLANDS:
				chance *= 0.35

	var n := patch_noise.get_noise_2d(float(cell.x) * 1.9 + 37.0, float(cell.y) * 1.9 - 19.0)
	chance = clampf(chance * lerpf(1.0, clampf((n + 1.0) * 0.85, 0.25, 1.65), flower_clumping), 0.0, 0.85)
	if rng.randf() > chance:
		return grass_atlas

	var w_many := maxf(0.0, many_white_weight)
	var w_white := maxf(0.0, few_white_weight)
	var w_red := maxf(0.0, few_red_weight)
	var total := w_many + w_white + w_red
	if total <= 0.0:
		return grass_atlas

	var roll := rng.randf() * total
	if roll < w_many:
		return white_flowers_many_atlas
	if roll < w_many + w_white:
		return white_flowers_few_atlas
	return red_flowers_few_atlas


func _is_inside_map(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map_width and cell.y < map_height


func _is_in_any_spawn_area(cell: Vector2i) -> bool:
	return is_in_spawn_area(cell, true) or is_in_spawn_area(cell, false)


func is_in_spawn_area(cell: Vector2i, is_player: bool) -> bool:
	var area_width := maxi(3, map_width / 4)
	return cell.x < area_width if is_player else cell.x >= map_width - area_width


func hex_distance(a: Vector2i, b: Vector2i) -> int:
	var ax := a.x - int(floor(float(a.y) / 2.0))
	var bx := b.x - int(floor(float(b.y) / 2.0))
	var az := a.y
	var bz := b.y
	var dx := ax - bx
	var dz := az - bz
	var dy := -dx - dz
	return maxi(abs(dx), maxi(abs(dy), abs(dz)))


func regenerate_with_seed(new_seed: int) -> void:
	generation_seed = new_seed
	generate_map()
	
func apply_config_and_regenerate(config: Dictionary) -> void:
	if config.has("map_width"):
		map_width = clampi(int(config["map_width"]), 5, 200)
	if config.has("map_height"):
		map_height = clampi(int(config["map_height"]), 5, 200)
	if config.has("generation_seed"):
		generation_seed = int(config["generation_seed"])
	if config.has("water_chance"):
		water_chance = clampf(float(config["water_chance"]), 0.0, 1.0)
	if config.has("tree_density"):
		tree_density = clampf(float(config["tree_density"]), 0.0, 1.0)
	if config.has("flower_grass_chance"):
		flower_grass_chance = clampf(float(config["flower_grass_chance"]), 0.0, 1.0)

	if config.has("pattern_index"):
		var idx := int(config["pattern_index"])
		if idx < 0:
			random_pattern = true
			fixed_pattern_index = 0
		else:
			random_pattern = false
			fixed_pattern_index = clampi(idx, 0, maxi(0, patterns.size() - 1))


	if encounter_generator != null:
		if config.has("player_units"):
			var p_count := clampi(int(config["player_units"]), 1, 20)
			encounter_generator.min_player_units = p_count
			encounter_generator.max_player_units = p_count
		if config.has("enemy_units"):
			var e_count := clampi(int(config["enemy_units"]), 1, 20)
			encounter_generator.min_enemy_units = e_count
			encounter_generator.max_enemy_units = e_count

	generate_map()
