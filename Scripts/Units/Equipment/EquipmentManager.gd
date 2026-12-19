extends RefCounted
class_name EquipmentManager

const WEAPON_SLOT_COUNT := 3

var head: EquipmentItem
var torso: EquipmentItem
var legs: EquipmentItem

var weapon_slots: Array[EquipmentItem] = [
	null, null, null
]

var active_weapon_index: int = 0


func equip_armor(item: EquipmentItem) -> bool:
	if item == null or item.is_weapon():
		return false

	match item.equipment_type:
		EquipmentItem.EquipmentType.HEAD:
			head = item
		EquipmentItem.EquipmentType.TORSO:
			torso = item
		EquipmentItem.EquipmentType.LEGS:
			legs = item
		_:
			return false

	return true


func equip_weapon(item: EquipmentItem, slot: int) -> bool:
	if item == null or not item.is_weapon():
		return false

	if slot < 0 or slot >= WEAPON_SLOT_COUNT:
		return false

	weapon_slots[slot] = item
	return true


func switch_weapon(slot: int) -> bool:
	if slot < 0 or slot >= WEAPON_SLOT_COUNT:
		return false

	if weapon_slots[slot] == null:
		return false

	active_weapon_index = slot
	return true


func get_active_weapon() -> EquipmentItem:
	return weapon_slots[active_weapon_index]


func get_attack_bonus() -> int:
	var weapon := get_active_weapon()

	if weapon:
		return weapon.attack_bonus

	return 0


func get_defense_bonus() -> int:
	var total := 0

	if head:
		total += head.defense_bonus

	if torso:
		total += torso.defense_bonus

	if legs:
		total += legs.defense_bonus

	return total


func get_active_weapon_actions() -> Array[UnitAction]:
	var result: Array[UnitAction] = []
	var weapon := get_active_weapon()

	if weapon == null:
		return result

	for action in weapon.granted_actions:
		if action != null:
			result.append(action)

	return result
