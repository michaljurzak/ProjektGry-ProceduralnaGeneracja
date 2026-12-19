extends Camera2D

# --- PANNING CONFIG ---
@export var pan_speed: float = 500.0 # Pixels per second

# --- ZOOM CONFIG ---
@export var min_zoom: float = 0.5    # Zoomed far out
@export var max_zoom: float = 2.0    # Zoomed close in
@export var zoom_speed: float = 0.1  # How much zoom changes per click
@export var zoom_lerp_factor: float = 12.0 # Higher = snappier zoom changes

# Internal target zoom we smoothly glide toward
var _target_zoom: Vector2 = Vector2.ONE

func _ready() -> void:
	# Start with the current camera zoom settings
	_target_zoom = zoom

func _process(delta: float) -> void:
	handle_panning(delta)
	handle_zoom_smoothing(delta)

# Handles keyboard translation (WASD)
func handle_panning(delta: float) -> void:
	var input_dir: Vector2 = Vector2.ZERO
	
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		input_dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		input_dir.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		input_dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		input_dir.x += 1
		
	# Normalize vector so moving diagonally isn't faster than orthagonally
	if input_dir != Vector2.ZERO:
		input_dir = input_dir.normalized()
		# Account for current zoom value so panning doesn't feel sluggish when zoomed out
		position += input_dir * (pan_speed / zoom.x) * delta

# Handles mouse wheel incremental updates
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			change_zoom_target(zoom_speed)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			change_zoom_target(-zoom_speed)

# Increments target thresholds safely
func change_zoom_target(amount: float) -> void:
	var new_zoom_val: float = clamp(_target_zoom.x + amount, min_zoom, max_zoom)
	_target_zoom = Vector2(new_zoom_val, new_zoom_val)

# Smoothly interpolates (lerps) the actual zoom to the target zoom frame-by-frame
func handle_zoom_smoothing(delta: float) -> void:
	if zoom.distance_to(_target_zoom) > 0.001:
		zoom = zoom.lerp(_target_zoom, zoom_lerp_factor * delta)
	else:
		zoom = _target_zoom
