
extends Node2D
class_name RangedTracer

var start_position: Vector2
var end_position: Vector2
var progress: float = 0.0

var tracer_color: Color = Color(1.0, 0.85, 0.35, 1.0)
var tracer_length: float = 18.0
var duration: float = 0.16


func play(
	from_position: Vector2,
	to_position: Vector2,
	travel_duration: float = 0.16
) -> void:
	start_position = from_position
	end_position = to_position
	duration = travel_duration
	progress = 0.0

	# Draw in world coordinates, independently of the scene root transform.
	set_as_top_level(true)
	global_position = Vector2.ZERO

	queue_redraw()

	var tween := create_tween()
	tween.tween_method(
		_set_progress,
		0.0,
		1.0,
		duration
	).set_trans(Tween.TRANS_LINEAR)

	await tween.finished

	queue_free()


func _set_progress(value: float) -> void:
	progress = value
	queue_redraw()


func _draw() -> void:
	var direction := (end_position - start_position).normalized()
	var current_position := start_position.lerp(end_position, progress)

	var tail_position := current_position - direction * tracer_length

	# Prevent the tracer from extending behind its starting position.
	var distance_from_start := start_position.distance_to(current_position)
	if distance_from_start < tracer_length:
		tail_position = start_position

	var alpha := 1.0 - progress * 0.35

	# Outer glow.
	draw_line(
		tail_position,
		current_position,
		Color(
			tracer_color.r,
			tracer_color.g,
			tracer_color.b,
			alpha * 0.3
		),
		5.0,
		true
	)

	# Main tracer.
	draw_line(
		tail_position,
		current_position,
		Color(
			tracer_color.r,
			tracer_color.g,
			tracer_color.b,
			alpha
		),
		2.0,
		true
	)

	# Bright projectile head.
	draw_circle(
		current_position,
		2.5,
		Color(1.0, 1.0, 0.9, alpha)
	)
