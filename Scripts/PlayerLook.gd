extends Node3D

@export var player_path: NodePath = NodePath("..")

@onready var _player: Node3D = get_node(player_path)


func _ready() -> void:
	GlobalSettings.set_pointer_locked(true)


func _unhandled_input(event: InputEvent) -> void:
	if not GlobalSettings.pointer_locked:
		return
	var mouse_motion := event as InputEventMouseMotion
	if mouse_motion == null:
		return
	GlobalSettings.feed_mouse_motion(mouse_motion.relative)


func _process(_delta: float) -> void:
	if not GlobalSettings.pointer_locked:
		GlobalSettings.reset_mouse_smoothing()
		return
	_apply_look(GlobalSettings.consume_mouse_motion())


func _apply_look(relative: Vector2) -> void:
	var pitch_sensitivity := GlobalSettings.mouse_sensitivity
	if GlobalSettings.invert_mouse_y:
		pitch_sensitivity = -pitch_sensitivity

	var pitch_limit := deg_to_rad(GlobalSettings.pitch_limit_degrees)
	rotation.x = clampf(
		rotation.x - relative.y * pitch_sensitivity,
		-pitch_limit,
		pitch_limit
	)
	_player.rotation.y -= relative.x * GlobalSettings.mouse_sensitivity
