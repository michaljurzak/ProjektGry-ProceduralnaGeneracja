# UnitBehavior.gd
extends Resource
class_name UnitBehavior

# Virtual method to be overridden by custom AI types

func execute_turn(_unit: Unit, combat_manager: Node, _grid_controller: TileMapLayer) -> void:
	# Fallback/Default action if an enemy has no specific AI: just skip turn
	await combat_manager.get_tree().create_timer(0.2).timeout
	combat_manager.end_turn()
