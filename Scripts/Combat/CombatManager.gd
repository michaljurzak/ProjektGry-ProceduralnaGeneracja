extends Node

signal battle_started
signal battle_ended(player_won: bool)

@export var grid_controller: TileMapLayer
@export var action_ui: CanvasLayer # Drag your ActionUI instance here in Inspector
@export var procedural_map: ProceduralMap

@export_group("Battle Outcome Banner")
@export var outcome_layer: int = 110
@export var victory_text: String = "Battle Won"
@export var defeat_text: String = "Battle Lost"
@export var victory_color: Color = Color(0.98, 0.88, 0.35, 1.0)
@export var defeat_color: Color = Color(0.95, 0.42, 0.42, 1.0)

var initiative_queue: Array[Unit] = []
var selected_unit: Unit = null
var battle_active: bool = false
var _battle_resolved: bool = false

var _outcome_layer: CanvasLayer
var _outcome_label: Label


func _ready() -> void:
	_build_outcome_banner()

	if action_ui:
		action_ui.add_to_group("action_ui")
		if not action_ui.action_selected.is_connected(_on_player_action_selected):
			action_ui.action_selected.connect(_on_player_action_selected)

	if grid_controller == null:
		push_error("GridController missing on " + str(get_path()))
		return

	if not grid_controller.is_node_ready():
		await grid_controller.ready

	if procedural_map != null:
		if not procedural_map.map_generated.is_connected(_on_map_generated):
			procedural_map.map_generated.connect(_on_map_generated)
		if not procedural_map.is_node_ready() or (procedural_map.water_cells.is_empty() and procedural_map.stump_cells.is_empty()):
			await procedural_map.map_generated

	_reset_combat_state()


func _build_outcome_banner() -> void:
	_outcome_layer = CanvasLayer.new()
	_outcome_layer.name = "BattleOutcomeLayer"
	_outcome_layer.layer = outcome_layer
	_outcome_layer.visible = false
	add_child(_outcome_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outcome_layer.add_child(root)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outcome_layer.add_child(panel)

	_outcome_label = Label.new()
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_outcome_label.add_theme_font_size_override("font_size", 48)
	panel.add_child(_outcome_label)


func _show_outcome_banner(player_won: bool) -> void:
	if _outcome_layer == null or _outcome_label == null:
		return
	_outcome_label.text = victory_text if player_won else defeat_text
	_outcome_label.modulate = victory_color if player_won else defeat_color
	_outcome_layer.visible = true


func _hide_outcome_banner() -> void:
	if _outcome_layer != null:
		_outcome_layer.visible = false


func _count_living_by_faction() -> Dictionary:
	var counts := {
		Unit.Faction.PLAYER: 0,
		Unit.Faction.ENEMY: 0,
	}
	for u in get_tree().get_nodes_in_group("units"):
		if u is Unit and is_instance_valid(u) and not u.is_dead:
			counts[u.faction] = int(counts.get(u.faction, 0)) + 1
	return counts


func _check_battle_outcome() -> bool:
	if _battle_resolved:
		return true

	var counts := _count_living_by_faction()
	var alive_players: int = counts[Unit.Faction.PLAYER]
	var alive_enemies: int = counts[Unit.Faction.ENEMY]

	if alive_enemies <= 0 and alive_players > 0:
		_finish_battle(true)
		return true
	if alive_players <= 0 and alive_enemies > 0:
		_finish_battle(false)
		return true
	if alive_players <= 0 and alive_enemies <= 0:
		_finish_battle(false)
		return true

	return false


func _finish_battle(player_won: bool) -> void:
	_battle_resolved = true
	battle_active = false
	selected_unit = null
	initiative_queue.clear()

	if grid_controller:
		grid_controller.cancel_targeting()
		grid_controller.clear_selection_visuals()
	if action_ui:
		action_ui.clear_buttons()
		action_ui.call("clear_unit_info")

	_show_outcome_banner(player_won)
	battle_ended.emit(player_won)


func start_battle() -> void:
	if battle_active:
		return
	_hide_outcome_banner()
	_battle_resolved = false
	battle_active = true
	battle_started.emit()
	start_new_round()


func _reset_combat_state() -> void:
	battle_active = false
	_battle_resolved = false
	selected_unit = null
	initiative_queue.clear()
	_hide_outcome_banner()
	if grid_controller:
		grid_controller.cancel_targeting()
		grid_controller.clear_selection_visuals()
	if action_ui:
		action_ui.clear_buttons()
		action_ui.call("clear_unit_info")


# Creates the initiative order
func start_new_round() -> void:
	if not battle_active:
		return

	if _check_battle_outcome():
		return

	print("\n=== STARTING NEW ROUND ===")
	var sorted_units: Array[Unit] = []
	for u in get_tree().get_nodes_in_group("units"):
		if u is Unit and is_instance_valid(u) and not u.is_dead:
			sorted_units.append(u)

	sorted_units.sort_custom(func(a: Unit, b: Unit):
		var ai_a := a.stats.initiative if a.stats else 0
		var ai_b := b.stats.initiative if b.stats else 0
		return ai_a > ai_b
	)

	initiative_queue = sorted_units
	if initiative_queue.is_empty():
		_finish_battle(false)
		print("[Combat] No living units remain. Combat stopped.")
		return

	advance_to_next_unit()


func advance_to_next_unit() -> void:
	if not battle_active:
		return

	if _check_battle_outcome():
		return

	if grid_controller:
		grid_controller.clear_selection_visuals()

	while not initiative_queue.is_empty():
		var candidate: Unit = initiative_queue[0]
		if is_instance_valid(candidate) and not candidate.is_dead:
			break
		initiative_queue.pop_front()

	if initiative_queue.is_empty():
		start_new_round()
		return

	selected_unit = initiative_queue[0]
	selected_unit.begin_turn()
	grid_controller.set_active_unit(selected_unit)

	if action_ui:
		action_ui.call("display_unit_info", selected_unit)

	var grid_pos := grid_controller.local_to_map(grid_controller.to_local(selected_unit.global_position))

	match selected_unit.faction:
		Unit.Faction.PLAYER:
			print("[Player Turn] ", selected_unit.name)
			grid_controller.draw_highlight_around_tile(grid_pos)
			grid_controller.draw_movement_range(grid_pos, selected_unit.current_movement_points)
			if action_ui:
				action_ui.display_actions_for_unit(selected_unit)
		Unit.Faction.ENEMY:
			print("[Enemy Turn] ", selected_unit.name)
			if action_ui:
				action_ui.clear_buttons()
			grid_controller.draw_highlight_around_tile(grid_pos)
			execute_enemy_ai_turn()


func execute_enemy_ai_turn() -> void:
	if not battle_active or not is_instance_valid(selected_unit):
		end_turn()
		return

	if _check_battle_outcome():
		return

	# If the unit has a custom script assigned, execute it via the resource!
	if selected_unit.behavior:
		print("Executing decoupled AI Behavior Resource for ", selected_unit.name)
		await selected_unit.behavior.execute_turn(selected_unit, self, grid_controller)
		_check_battle_outcome()
		return
	else:
		# Fallback if an enemy lacks a behavior resource
		print("Warning: ", selected_unit.name, " has no behavior script assigned! Skipping turn.")
		end_turn()
		return


func _on_player_action_selected(action: UnitAction) -> void:
	if not battle_active:
		return
	# Put GridController into targeting mode for the chosen action
	if grid_controller:
		grid_controller.enter_targeting_mode(action)


func _on_end_turn_button_pressed() -> void:
	if not battle_active:
		return

	if selected_unit == null:
		return

	if selected_unit.is_moving:
		return

	if selected_unit.faction != Unit.Faction.PLAYER:
		return

	print("[Player ended turn] ", selected_unit.name)
	end_turn()


func end_turn() -> void:
	# Clean up UI and targeting state
	if action_ui:
		action_ui.clear_buttons()

	if grid_controller:
		grid_controller.cancel_targeting()

	if selected_unit and is_instance_valid(selected_unit):
		selected_unit.end_turn()

	if not initiative_queue.is_empty():
		initiative_queue.remove_at(0)

	if _check_battle_outcome():
		return

	if battle_active:
		advance_to_next_unit()


func _on_map_generated() -> void:
	_reset_combat_state()
