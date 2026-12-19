extends Resource
class_name EquipmentItem

enum EquipmentType {
	HEAD,
	TORSO,
	LEGS,
	WEAPON
}

@export var item_name: String = "Equipment"
@export var equipment_type: EquipmentType = EquipmentType.WEAPON

@export_group("Stat Bonuses")
@export var attack_bonus: int = 0
@export var defense_bonus: int = 0

@export_group("Weapon Properties")
@export var granted_actions: Array[UnitAction] = []

@export_multiline var description: String = ""

@export_group("Visuals")
@export var world_texture: Texture2D
@export var ui_icon: Texture2D

func is_weapon() -> bool:
	return equipment_type == EquipmentType.WEAPON


func is_armor() -> bool:
	return equipment_type != EquipmentType.WEAPON
