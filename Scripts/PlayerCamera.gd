class_name PlayerCamera
extends Node

## Observes the player motor and owns the camera effects: field of view, slide
## roll and landing kick on the camera holder, plus vertical follow of the
## slide pose.

@export var player: PlayerMovement

var _holder: Node3D
var _camera: Camera3D
var _preset: PlayerPreset
var _camera_stand_y := 0.0
var _bunny_hop_fov_kick := 0.0
var _slide_roll := 0.0
var _landing_kick := 0.0
var _landing_kick_velocity := 0.0


func _ready() -> void:
	process_priority = 2
	_holder = get_parent() as Node3D
	if _holder != null:
		_camera = _holder.find_child("Camera3D", true, false) as Camera3D
		_camera_stand_y = _holder.position.y
	_preset = player.preset if player != null else PlayerPreset.new()
	if player != null:
		player.landed.connect(_on_landed)
		player.bunny_hopped.connect(_on_bunny_hopped)
		_update(0.0)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_update(delta)


func _update(delta: float) -> void:
	_bunny_hop_fov_kick = move_toward(
		_bunny_hop_fov_kick, 0.0, _preset.bunny_hop_camera_fov_kick_speed * delta
	)

	var speed_weight := clampf(
		inverse_lerp(
			_preset.slide_camera_roll_slow_speed,
			_preset.slide_camera_roll_fast_speed,
			player.horizontal_speed()
		),
		0.0,
		1.0
	)
	var roll_target := (
		_preset.slide_camera_roll_degrees
		* player.slide_pose
		* player.slide_steer
		* speed_weight
	)
	_slide_roll = move_toward(
		_slide_roll, roll_target, _preset.slide_camera_roll_speed * delta
	)

	var acceleration := (
		-_preset.landing_camera_kick_stiffness * _landing_kick
		- _preset.landing_camera_kick_damping * _landing_kick_velocity
	)
	_landing_kick_velocity += acceleration * delta
	_landing_kick += _landing_kick_velocity * delta

	if _camera != null:
		_camera.fov = (
			GlobalSettings.field_of_view
			- _preset.slide_camera_fov_shrink * player.slide_pose
			+ _bunny_hop_fov_kick
		)
	if _holder != null:
		_holder.position.y = (
			_camera_stand_y + player.pose_sink * _preset.slide_camera_drop_ratio
		)
		_holder.rotation.z = deg_to_rad(-(_slide_roll + _landing_kick))


func _on_landed(_impact_speed: float, _slide_landing: bool) -> void:
	if player == null or player.is_bunny_hop_pending():
		return
	_landing_kick = _preset.landing_camera_kick_degrees
	_landing_kick_velocity = 0.0


func _on_bunny_hopped() -> void:
	_bunny_hop_fov_kick = _preset.bunny_hop_camera_fov_kick
