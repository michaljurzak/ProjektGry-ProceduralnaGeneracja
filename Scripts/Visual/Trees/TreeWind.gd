extends Node2D
class_name TreeWind

## Attach to a Node2D pivot located at the base of a tree.

@export_range(0.0, 10.0, 0.1) var sway_amplitude_degrees: float = 1.5
@export_range(0.1, 5.0, 0.1) var sway_speed: float = 0.9
@export var sway_phase: float = 0.0

var _elapsed_time: float = 0.0


func _process(delta: float) -> void:
	_elapsed_time += delta
	var sway := sin(_elapsed_time * sway_speed + sway_phase)
	rotation = deg_to_rad(sway * sway_amplitude_degrees)
