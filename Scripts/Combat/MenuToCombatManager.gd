extends ProceduralMap
class_name MenuToCombatManager

@export_group("Battle Wiring")
@export var combat_manager_path: NodePath = ^"CombatManager"
@export var map_menu_path: NodePath = ^"MapGeneratorMenu"

var combat_manager: Node
var map_menu: MapGeneratorMenu


func _ready() -> void:
	combat_manager = get_node_or_null(combat_manager_path)
	map_menu = get_node_or_null(map_menu_path) as MapGeneratorMenu

	super._ready()

	if map_menu != null:
		map_menu.bind_targets(self, encounter_generator)
		if not map_menu.config_submitted.is_connected(_on_map_config_submitted):
			map_menu.config_submitted.connect(_on_map_config_submitted)
		if map_menu.has_signal("start_battle_requested") and not map_menu.start_battle_requested.is_connected(_on_start_battle_requested):
			map_menu.start_battle_requested.connect(_on_start_battle_requested)


func _on_map_config_submitted(config: Dictionary) -> void:
	print("[Menu] submitted pattern_index=", config.get("pattern_index", -999), " seed=", config.get("generation_seed", 0))
	apply_config_and_regenerate(config)


func _on_start_battle_requested() -> void:
	if combat_manager != null and combat_manager.has_method("start_battle"):
		combat_manager.call("start_battle")
