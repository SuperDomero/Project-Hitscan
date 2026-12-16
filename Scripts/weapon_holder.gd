class_name WeaponHolder
extends Node3D

## Presents the viewmodel from the player motor's locomotion state, landing
## recovery and slide pose. All tuning comes from the shared PlayerPreset.

## Emitted once per equip when the raise settles enough to allow fire.
signal equip_ready

@export var player: PlayerMovement
@export var weapon_manager: WeaponManager
@export var camera_holder_path: NodePath = ^"Camera holder"

@onready var _player: PlayerMovement = player
@onready var _weapon_manager: WeaponManager = weapon_manager

var _preset: PlayerPreset
var _resting_position := Vector3.ZERO
var _resting_rotation := Vector3.ZERO
var _bob_distance := 0.0
var _walk_blend := 0.0
var _state_position := Vector3.ZERO
var _state_rotation := Vector3.ZERO
var _camera_holder: Node3D = null
var _last_yaw := 0.0
var _last_pitch := 0.0
var _sway_position := Vector3.ZERO
var _sway_rotation := Vector3.ZERO
var _equip_amount := 0.0
var _equip_ready_emitted := true
var _empty_amount := 0.0
var _weapon_reloading := false


func _ready() -> void:
	process_priority = 2
	_resting_position = position
	_resting_rotation = rotation_degrees
	if _player != null:
		_preset = _player.preset
		_camera_holder = _player.get_node_or_null(camera_holder_path) as Node3D
		_last_yaw = _player.rotation.y
		if _camera_holder != null:
			_last_pitch = _camera_holder.rotation.x
	else:
		_preset = PlayerPreset.new()
	if _weapon_manager != null:
		_weapon_manager.weapon_changed.connect(_on_weapon_changed)
		_weapon_manager.reload_started.connect(_on_reload_started)
		_weapon_manager.reload_finished.connect(_on_reload_finished)


func _process(delta: float) -> void:
	if _player == null:
		return

	var horizontal_speed := _horizontal_speed()
	var target_position := Vector3.ZERO
	var target_rotation := Vector3.ZERO
	var target_walk_blend := 0.0

	if _player.locomotion_state == PlayerMotor.LocomotionState.mid_air:
		target_position = _preset.airborne_position_offset
		target_rotation = _preset.airborne_rotation_degrees
	elif _player.is_recovering_from_landing():
		target_position = _preset.landing_position_offset
		target_rotation = _preset.landing_rotation_degrees
	elif _player.slide_pose > 0.0:
		target_position = _preset.slide_position_offset
		target_rotation = _preset.slide_rotation_degrees
	elif _player.locomotion_state == PlayerMotor.LocomotionState.walking:
		target_walk_blend = 1.0
		_bob_distance += horizontal_speed * delta

	var blend := 1.0 - exp(-_preset.pose_blend_speed * delta)
	_state_position = _state_position.lerp(target_position, blend)
	_state_rotation = _state_rotation.lerp(target_rotation, blend)
	_walk_blend = lerpf(_walk_blend, target_walk_blend, blend)

	var amplitude := minf(
		horizontal_speed * _preset.bob_amplitude_scale, _preset.bob_max_amplitude
	)
	var phase := _bob_distance * _preset.bob_frequency_scale
	var bob_position := Vector3(
		sin(phase) * amplitude,
		sin(phase * 2.0) * amplitude * _preset.bob_vertical_amplitude_ratio,
		0.0
	)
	var bob_rotation := Vector3(
		0.0, 0.0, sin(phase) * _preset.bob_roll_amplitude_degrees
	)

	_update_sway(delta)
	_update_equip_pose(delta)
	_update_empty_pose(delta)

	var empty_weight := _empty_amount * (1.0 - _equip_amount)
	_apply_pose(
		_state_position + bob_position * _walk_blend + _sway_position
			+ _preset.equip_position_offset * _equip_amount
			+ _preset.empty_position_offset * empty_weight,
		_state_rotation + bob_rotation * _walk_blend + _sway_rotation
			+ _preset.equip_rotation_degrees * _equip_amount
			+ _preset.empty_rotation_degrees * empty_weight
	)


## Starts the procedural raise when a new weapon is equipped.
func play_equip() -> void:
	_equip_amount = 1.0
	_equip_ready_emitted = false


func _update_equip_pose(delta: float) -> void:
	_equip_amount = move_toward(_equip_amount, 0.0, _preset.equip_speed * delta)
	if not _equip_ready_emitted and _equip_amount <= _preset.equip_fire_threshold:
		_equip_ready_emitted = true
		equip_ready.emit()


func _update_empty_pose(delta: float) -> void:
	var target := 1.0 if _weapon_reloading else 0.0
	_empty_amount = move_toward(
		_empty_amount, target, _preset.empty_blend_speed * delta
	)


func _on_weapon_changed(weapon: Weapon) -> void:
	_weapon_reloading = weapon != null and weapon.is_reloading


func _on_reload_started(_duration: float) -> void:
	_weapon_reloading = true


func _on_reload_finished() -> void:
	_weapon_reloading = false


## Turns the per-frame look rotation into a lagging viewmodel sway.
func _update_sway(delta: float) -> void:
	if delta <= 0.0:
		return

	var yaw := _player.rotation.y
	var pitch := 0.0
	if _camera_holder != null:
		pitch = _camera_holder.rotation.x
	var yaw_delta := wrapf(yaw - _last_yaw, -PI, PI)
	var pitch_delta := pitch - _last_pitch
	_last_yaw = yaw
	_last_pitch = pitch

	var yaw_speed := rad_to_deg(yaw_delta) / delta
	var pitch_speed := rad_to_deg(pitch_delta) / delta
	var target_position := Vector3.ZERO
	if _preset.sway_position_scale > 0.0:
		target_position = (
			Vector3(yaw_speed, -pitch_speed, 0.0)
			.limit_length(
				_preset.sway_max_position / _preset.sway_position_scale
			)
			* _preset.sway_position_scale
		)
	var target_rotation := Vector3.ZERO
	if _preset.sway_rotation_scale > 0.0:
		target_rotation = (
			Vector3(-pitch_speed, -yaw_speed, 0.0)
			.limit_length(
				_preset.sway_max_rotation_degrees / _preset.sway_rotation_scale
			)
			* _preset.sway_rotation_scale
		)

	var blend := 1.0 - exp(-_preset.sway_smoothing * delta)
	_sway_position = _sway_position.lerp(target_position, blend)
	_sway_rotation = _sway_rotation.lerp(target_rotation, blend)


## Writes the resting pose plus the current interpolated pose in one place.
func _apply_pose(offset: Vector3, rotation_offset: Vector3) -> void:
	position = _resting_position + offset
	rotation_degrees = _resting_rotation + rotation_offset


func _horizontal_speed() -> float:
	return _player.horizontal_speed()
