# ActionUI.gd
extends CanvasLayer
class_name ActionUI

signal action_selected(action: UnitAction)

@onready var container: Container = get_node_or_null("ActionButtonContainer")
@onready var unit_info_panel: Control = get_node_or_null("UnitInfoPanel")
@onready var unit_name_label: Label = get_node_or_null("UnitInfoPanel/VBoxContainer/UnitNameLabel")
@onready var hp_label: Label = get_node_or_null("UnitInfoPanel/VBoxContainer/HPLabel")
@onready var hp_bar: ProgressBar = get_node_or_null("UnitInfoPanel/VBoxContainer/HPBar")

@export_group("Action Buttons")
@export var action_button_size: Vector2 = Vector2(64, 64)
@export var action_icon_size: Vector2 = Vector2(64, 64)

@onready var equipment_icon_container: HBoxContainer = get_node_or_null(
	"UnitInfoPanel/VBoxContainer/EquipmentIcons"
)

var equipment_icon_slots: Array[TextureRect] = []
var displayed_unit: Unit = null


func _ready() -> void:
	if container == null:
		push_warning("ActionUI: ActionButtonContainer was not found.")
	else:
		container.hide()
		
	if container:
		container.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	if unit_info_panel:
		unit_info_panel.hide()

	if unit_name_label == null or hp_label == null or hp_bar == null:
		push_warning("ActionUI: HP display nodes are missing.")

	_build_equipment_icons()


func clear_buttons() -> void:
	if container == null:
		return

	for child in container.get_children():
		child.queue_free()

	container.hide()


func _disconnect_displayed_unit() -> void:
	if not is_instance_valid(displayed_unit):
		displayed_unit = null
		return

	var health_callback := Callable(self, "_on_displayed_unit_health_changed")
	var equipment_callback := Callable(self, "_on_displayed_unit_equipment_changed")

	if displayed_unit.health_changed.is_connected(health_callback):
		displayed_unit.health_changed.disconnect(health_callback)

	if displayed_unit.has_signal("equipment_changed"):
		if displayed_unit.is_connected("equipment_changed", equipment_callback):
			displayed_unit.disconnect("equipment_changed", equipment_callback)

	displayed_unit = null


func display_unit_info(unit: Unit) -> void:
	_disconnect_displayed_unit()

	if not is_instance_valid(unit) or unit.is_dead or unit.stats == null:
		if unit_info_panel:
			unit_info_panel.hide()
		return

	displayed_unit = unit

	var health_callback := Callable(self, "_on_displayed_unit_health_changed")
	var equipment_callback := Callable(self, "_on_displayed_unit_equipment_changed")

	displayed_unit.health_changed.connect(health_callback)

	if displayed_unit.has_signal("equipment_changed"):
		displayed_unit.equipment_changed.connect(equipment_callback)
	else:
		push_warning("ActionUI: Unit has no equipment_changed signal.")

	_update_unit_info(unit.current_hp, unit.stats.max_health)
	refresh_equipment_icons(unit)

	if unit_info_panel:
		unit_info_panel.show()


func clear_unit_info() -> void:
	_disconnect_displayed_unit()

	if unit_info_panel:
		unit_info_panel.hide()


func _on_displayed_unit_health_changed(current_hp: int, max_hp: int) -> void:
	_update_unit_info(current_hp, max_hp)


func _update_unit_info(current_hp: int, max_hp: int) -> void:
	if not is_instance_valid(displayed_unit):
		return

	if unit_name_label:
		var faction_name := "Player" if displayed_unit.faction == Unit.Faction.PLAYER else "Enemy"
		var unit_display_name := displayed_unit.stats.display_name

		if unit_display_name.is_empty():
			unit_display_name = displayed_unit.name

		unit_name_label.text = "%s - %s" % [faction_name, unit_display_name]

	if hp_label:
		hp_label.text = "HP: %d / %d" % [current_hp, max_hp]

	if hp_bar:
		hp_bar.min_value = 0
		hp_bar.max_value = max(1, max_hp)
		hp_bar.value = clampi(current_hp, 0, max_hp)



func display_actions_for_unit(unit: Unit) -> void:
	clear_buttons()

	if not is_instance_valid(unit):
		return

	if unit.faction != Unit.Faction.PLAYER:
		return

	if container == null:
		return

	# Display normal and equipment-granted actions.
	for action in unit.get_available_actions():
		if action == null:
			continue
			
		print("========== ACTION DEBUG ==========")
		print("Name: ", action.display_name)
		print("Script: ", action.get_script())
		print("Icon: ", action.ui_icon)
		print("Icon path: ", action.ui_icon.resource_path if action.ui_icon else "NULL")
		print("==================================")

		if action.display_name == "Parry":
			var test_texture := load(
				"res://Assets/Sprites/ActionIcons/ParryIcon.png"
			) as Texture2D

			print("Direct texture load: ", test_texture)
			print("Direct texture path: ", test_texture.resource_path if test_texture else "FAILED")

		var btn := _create_icon_button(
			action.ui_icon,
			action_button_size,
			action_icon_size,
			action.display_name
		)

		btn.disabled = not action.can_pay_cost(unit)

		if action.ui_icon == null:
			btn.text = action.display_name

		btn.pressed.connect(
			func():
				_on_action_button_pressed(action)
		)

		container.add_child(btn)

	# Separator between actions and weapon selection.
	var separator := HSeparator.new()
	container.add_child(separator)

	# Display all three weapon slots.
	for i in range(3):
		var weapon: EquipmentItem = unit.equipment.weapon_slots[i]

		var btn := _create_icon_button(
			weapon.ui_icon if weapon != null else null,
			action_button_size,
			action_icon_size,
			"Weapon %d: %s" % [
				i + 1,
				weapon.item_name if weapon != null else "Empty"
			]
		)

		btn.disabled = weapon == null

		if weapon == null:
			btn.text = "Empty"
		elif weapon.ui_icon == null:
			btn.text = weapon.item_name

		if i == unit.equipment.active_weapon_index:
			btn.modulate = Color(1.0, 0.85, 0.4)
		else:
			btn.modulate = Color.WHITE

		var slot_index := i

		btn.pressed.connect(
			func():
				if unit.switch_weapon(slot_index):
					display_actions_for_unit(unit)
		)

		container.add_child(btn)

	if not container.get_children().is_empty():
		container.show()


func _on_action_button_pressed(action: UnitAction) -> void:
	action_selected.emit(action)


func _build_equipment_icons() -> void:
	if equipment_icon_container == null:
		push_warning("ActionUI: EquipmentIcons container not found.")
		return

	for child in equipment_icon_container.get_children():
		child.queue_free()

	equipment_icon_slots.clear()

	for i in range(6):
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(32, 32)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = "Empty"

		equipment_icon_container.add_child(icon)
		equipment_icon_slots.append(icon)


func refresh_equipment_icons(unit: Unit) -> void:
	if not is_instance_valid(unit) or unit.equipment == null:
		return

	var equipped_items: Array[EquipmentItem] = [
		unit.equipment.head,
		unit.equipment.torso,
		unit.equipment.legs,
		unit.equipment.weapon_slots[0],
		unit.equipment.weapon_slots[1],
		unit.equipment.weapon_slots[2]
	]

	var slot_names: Array[String] = [
		"Head", "Torso", "Legs",
		"Weapon 1", "Weapon 2", "Weapon 3"
	]

	for i in range(mini(equipment_icon_slots.size(), equipped_items.size())):
		var item: EquipmentItem = equipped_items[i]
		var icon: TextureRect = equipment_icon_slots[i]

		if item == null:
			icon.texture = null
			icon.tooltip_text = slot_names[i] + ": Empty"
		else:
			icon.texture = item.ui_icon
			icon.tooltip_text = slot_names[i] + ": " + item.item_name

		if i >= 3 and unit.equipment.active_weapon_index == i - 3:
			icon.modulate = Color(1.0, 0.85, 0.4)
		else:
			icon.modulate = Color.WHITE


func _on_displayed_unit_equipment_changed() -> void:
	if is_instance_valid(displayed_unit):
		refresh_equipment_icons(displayed_unit)
		
func _create_icon_button(
	texture: Texture2D,
	button_size: Vector2,
	icon_size: Vector2,
	tooltip: String
) -> Button:
	var btn := Button.new()

	btn.custom_minimum_size = button_size
	btn.tooltip_text = tooltip
	btn.focus_mode = Control.FOCUS_NONE

	if texture != null:
		btn.icon = null
		btn.text = ""

		var icon := TextureRect.new()
		icon.texture = texture
		icon.custom_minimum_size = icon_size
		icon.size = icon_size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE

		btn.add_child(icon)
		btn.resized.connect(
			func():
				icon.position = (btn.size - icon.size) / 2.0
		)

		btn.add_theme_stylebox_override(
			"normal",
			_create_transparent_button_style()
		)

	return btn


func _create_transparent_button_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()
