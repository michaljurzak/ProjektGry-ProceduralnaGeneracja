extends CanvasLayer
class_name MapGeneratorMenu

signal config_submitted(config: Dictionary)
signal start_battle_requested

@export var procedural_map: ProceduralMap
@export var encounter_generator: EncounterGenerator
@export var menu_layer: int = 100
@export var open_on_start: bool = true
@export var hide_other_ui_while_open: bool = true

@export_group("Start Battle Cue")
@export var prompt_label_ready: String = "▶ Start Battle"
@export var prompt_label_active: String = "Battle Active"
@export var prompt_color_bright: Color = Color(1.22, 1.15, 0.72, 1.0)
@export var prompt_color_base: Color = Color(1.0, 1.0, 1.0, 1.0)

@onready var toggle_button: Button = get_node_or_null(^"ToggleButton")
@onready var panel: Control = get_node_or_null(^"MenuPanel")
@onready var seed_input: LineEdit = get_node_or_null(^"MenuPanel/VBoxContainer/SeedInput/LineEdit")
@onready var random_seed_button: Button = get_node_or_null(^"MenuPanel/VBoxContainer/SeedInput/RandomSeedButton")
@onready var pattern_option: OptionButton = get_node_or_null(^"MenuPanel/VBoxContainer/PatternOption")
@onready var width_spin: SpinBox = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer/WidthSpin")
@onready var height_spin: SpinBox = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer/HeightSpin")
@onready var player_units_spin: SpinBox = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer2/PlayerUnitsSpin")
@onready var enemy_units_spin: SpinBox = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer2/EnemyUnitsSpin")
@onready var water_slider: HSlider = get_node_or_null(^"MenuPanel/VBoxContainer/WaterSlider")
@onready var tree_slider: HSlider = get_node_or_null(^"MenuPanel/VBoxContainer/TreeSlider")
@onready var flower_slider: HSlider = get_node_or_null(^"MenuPanel/VBoxContainer/FlowerSlider")
@onready var reset_button: Button = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer3/ResetButton")
@onready var generate_button: Button = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer3/GenerateButton")
@onready var start_battle_button: Button = get_node_or_null(^"MenuPanel/VBoxContainer/HBoxContainer3/StartBattleButton")

var _defaults: Dictionary = {}
var _hidden_layers: Array[CanvasLayer] = []
var _rng := RandomNumberGenerator.new()
var _battle_started: bool = false
var _attention_tween: Tween


func _ready() -> void:
	layer = menu_layer
	_rng.randomize()
	_connect_signals()
	_configure_slider_ranges()

	if procedural_map != null:
		bind_targets(procedural_map, encounter_generator)
	else:
		_populate_patterns(null)
		_capture_defaults()
		_sync_ui_from_defaults()

	_set_menu_open(open_on_start)
	_set_battle_button_ready_state(true)


func _exit_tree() -> void:
	_stop_attention_tween()


func bind_targets(map: ProceduralMap, enc: EncounterGenerator = null) -> void:
	procedural_map = map
	if enc != null:
		encounter_generator = enc

	if procedural_map != null:
		if not procedural_map.map_generated.is_connected(_on_map_generated):
			procedural_map.map_generated.connect(_on_map_generated)
		if not procedural_map.is_node_ready():
			await procedural_map.ready

	_populate_patterns(procedural_map)
	_capture_defaults()
	_sync_ui_from_defaults()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and panel != null:
		_set_menu_open(not panel.visible)


func _configure_slider_ranges() -> void:
	for slider in [water_slider, tree_slider, flower_slider]:
		if slider != null:
			slider.min_value = 0.0
			slider.max_value = 1.0
			slider.step = 0.01


func _set_menu_open(is_open: bool) -> void:
	if panel != null:
		panel.visible = is_open
		panel.mouse_filter = Control.MOUSE_FILTER_STOP if is_open else Control.MOUSE_FILTER_IGNORE

	if not hide_other_ui_while_open:
		return

	if is_open:
		_hidden_layers.clear()
		var parent := get_parent()
		if parent != null:
			for child in parent.get_children():
				if child is CanvasLayer and child != self and child.visible:
					child.visible = false
					_hidden_layers.append(child)
	else:
		for layer_node in _hidden_layers:
			if is_instance_valid(layer_node):
				layer_node.visible = true
		_hidden_layers.clear()


func _populate_patterns(map: ProceduralMap) -> void:
	if pattern_option == null:
		return

	pattern_option.clear()
	pattern_option.add_item("Random Pattern", -1)
	pattern_option.set_item_metadata(0, -1)

	if map == null:
		pattern_option.select(0)
		return

	var list := map.patterns
	if list.is_empty():
		list = map._build_default_patterns()

	for i in range(list.size()):
		var p := list[i]
		var label := p.pattern_name if p != null and not p.pattern_name.is_empty() else "Pattern %d" % i
		pattern_option.add_item(label, i)
		pattern_option.set_item_metadata(i + 1, i)

	pattern_option.select(0)


func _capture_defaults() -> void:
	_defaults = {
		"map_width": procedural_map.map_width if procedural_map else 30,
		"map_height": procedural_map.map_height if procedural_map else 20,
		"generation_seed": procedural_map.generation_seed if procedural_map else 0,
		"pattern_index": -1 if (procedural_map == null or procedural_map.random_pattern) else procedural_map.fixed_pattern_index,
		"player_units": encounter_generator.max_player_units if encounter_generator else 2,
		"enemy_units": encounter_generator.max_enemy_units if encounter_generator else 4,
		"water_chance": procedural_map.water_chance if procedural_map else 0.65,
		"tree_density": procedural_map.tree_density if procedural_map else 0.12,
		"flower_grass_chance": procedural_map.flower_grass_chance if procedural_map else 0.14,
	}


func _sync_ui_from_defaults() -> void:
	if width_spin:
		width_spin.value = _defaults["map_width"]
	if height_spin:
		height_spin.value = _defaults["map_height"]
	if player_units_spin:
		player_units_spin.value = _defaults["player_units"]
	if enemy_units_spin:
		enemy_units_spin.value = _defaults["enemy_units"]
	if water_slider:
		water_slider.value = _defaults["water_chance"]
	if tree_slider:
		tree_slider.value = _defaults["tree_density"]
	if flower_slider:
		flower_slider.value = _defaults["flower_grass_chance"]
	if seed_input:
		var s: int = _defaults["generation_seed"]
		seed_input.text = "" if s == 0 else str(s)
	if pattern_option:
		var target_id: int = _defaults["pattern_index"]
		for i in range(pattern_option.item_count):
			if pattern_option.get_item_id(i) == target_id:
				pattern_option.select(i)
				break


func _connect_signals() -> void:
	if toggle_button and not toggle_button.pressed.is_connected(_on_toggle_pressed):
		toggle_button.pressed.connect(_on_toggle_pressed)
	if random_seed_button and not random_seed_button.pressed.is_connected(_on_random_seed_pressed):
		random_seed_button.pressed.connect(_on_random_seed_pressed)
	if reset_button and not reset_button.pressed.is_connected(_on_reset_pressed):
		reset_button.pressed.connect(_on_reset_pressed)
	if generate_button and not generate_button.pressed.is_connected(_on_generate_pressed):
		generate_button.pressed.connect(_on_generate_pressed)
	if start_battle_button and not start_battle_button.pressed.is_connected(_on_start_battle_pressed):
		start_battle_button.pressed.connect(_on_start_battle_pressed)


func _on_toggle_pressed() -> void:
	if panel:
		_set_menu_open(not panel.visible)


func _on_random_seed_pressed() -> void:
	var new_seed := _rng.randi_range(1, 2147483646)
	if seed_input:
		seed_input.text = str(new_seed)


func _on_reset_pressed() -> void:
	_sync_ui_from_defaults()


func _on_generate_pressed() -> void:
	var parsed_seed := 0
	if seed_input != null:
		var cleaned := seed_input.text.strip_edges()
		if cleaned.is_valid_int():
			parsed_seed = cleaned.to_int()

	var selected_pattern_id := -1
	if pattern_option != null and pattern_option.selected >= 0:
		var meta: Variant = pattern_option.get_item_metadata(pattern_option.selected)
		selected_pattern_id = int(meta) if meta != null else pattern_option.get_item_id(pattern_option.selected)

	var config := {
		"generation_seed": parsed_seed,
		"pattern_index": selected_pattern_id,
		"map_width": int(width_spin.value) if width_spin else 30,
		"map_height": int(height_spin.value) if height_spin else 20,
		"player_units": int(player_units_spin.value) if player_units_spin else 2,
		"enemy_units": int(enemy_units_spin.value) if enemy_units_spin else 4,
		"water_chance": water_slider.value if water_slider else 0.65,
		"tree_density": tree_slider.value if tree_slider else 0.12,
		"flower_grass_chance": flower_slider.value if flower_slider else 0.14,
	}

	_battle_started = false
	_stop_attention_tween()
	if start_battle_button != null:
		start_battle_button.disabled = true
		start_battle_button.modulate = prompt_color_base

	config_submitted.emit(config)
	# Keep the menu open so the player can review the map or press Start Battle.


func _on_start_battle_pressed() -> void:
	_battle_started = true
	_stop_attention_tween()
	_set_battle_button_ready_state(false)
	_set_menu_open(false)
	start_battle_requested.emit()


func _on_map_generated() -> void:
	_battle_started = false
	_set_battle_button_ready_state(true)
	_start_attention_tween()


func _set_battle_button_ready_state(is_ready_to_start: bool) -> void:
	if start_battle_button == null:
		return
	start_battle_button.disabled = not is_ready_to_start or _battle_started
	start_battle_button.text = prompt_label_ready if is_ready_to_start and not _battle_started else prompt_label_active
	if not is_ready_to_start:
		start_battle_button.modulate = prompt_color_base


func _start_attention_tween() -> void:
	_stop_attention_tween()
	if start_battle_button == null or _battle_started:
		return

	start_battle_button.pivot_offset = start_battle_button.size * 0.5
	_attention_tween = create_tween()
	_attention_tween.set_loops()
	_attention_tween.tween_property(start_battle_button, "modulate", prompt_color_bright, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_attention_tween.parallel().tween_property(start_battle_button, "scale", Vector2(1.04, 1.04), 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_attention_tween.tween_property(start_battle_button, "modulate", prompt_color_base, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_attention_tween.parallel().tween_property(start_battle_button, "scale", Vector2(1.0, 1.0), 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _stop_attention_tween() -> void:
	if _attention_tween != null and _attention_tween.is_valid():
		_attention_tween.kill()
	_attention_tween = null
	if start_battle_button != null:
		start_battle_button.scale = Vector2.ONE
