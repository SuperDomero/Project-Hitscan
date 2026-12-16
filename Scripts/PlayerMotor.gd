class_name PlayerMotor
extends RefCounted

## Owns the player's velocity, locomotion state, landing recovery, slide pose
## and movement math. It is independent of the physics body: PlayerMovement
## feeds input and the body transform into step(), moves the body, then feeds
## the collision-corrected velocity and floor state back through sync_body().

signal landed(impact_speed: float, slide_landing: bool)
signal bunny_hopped

enum LocomotionState {
	idle,
	walking,
	mid_air,
	sliding
}

const TICKS_PER_SECOND: float = 20.0

var preset: PlayerPreset
var velocity := Vector3.ZERO
var body_basis := Basis.IDENTITY

var slide_pose: float:
	get:
		return _slide_pose

var slide_steer: float:
	get:
		return _slide_steer

var locomotion_state: LocomotionState:
	get:
		if not _grounded:
			return LocomotionState.mid_air
		if _sliding or _slide_pose > 0.0:
			return LocomotionState.sliding
		if _horizontal_speed() > preset.idle_speed:
			return LocomotionState.walking
		return LocomotionState.idle

var wish_direction: Vector3:
	get:
		return _wish_direction

var target_speed: float:
	get:
		return _target_speed

var slide_time_left: float:
	get:
		return _slide_time_left

var slide_buffer: float:
	get:
		return _slide_buffer

var jump_buffer: float:
	get:
		return _jump_buffer

var bunny_hop_buffered: bool:
	get:
		return _bunny_hop_buffered

var _move_input := Vector2.ZERO
var _wish_direction := Vector3.ZERO
var _target_speed := 0.0
var _sneaking := false
var _sliding := false
var _slide_time_left := 0.0
var _slide_cooldown := 0.0
var _slide_buffer := 0.0
var _jump_buffer := 0.0
var _bunny_hop_buffered := false
var _slide_pose := 0.0
var _slide_steer := 0.0
var _grounded := false
var _was_grounded := true
var _landing_recovery := false


func _init(player_preset: PlayerPreset = null) -> void:
	preset = player_preset if player_preset != null else PlayerPreset.new()


## Pre-move phase: consumes one input snapshot, runs the movement math and
## updates the slide pose. can_stand is called before standing up from a slide.
func step(delta: float, snapshot: PlayerInputSnapshot, can_stand: Callable) -> void:
	_update_input(snapshot)
	_update_jump_buffer(delta, snapshot)
	_update_slide(delta, snapshot)
	_apply_horizontal_movement(delta)
	_apply_vertical_movement(delta)
	_update_slide_pose(delta, can_stand)


## Post-move phase: adopts the body's collision-corrected velocity and floor
## state, and resolves landing recovery and the landed signal on touchdown.
func sync_body(body_velocity: Vector3, grounded: bool) -> void:
	var impact_speed := maxf(-velocity.y, 0.0)
	var touched_down := grounded and not _was_grounded
	velocity = body_velocity

	var slide_landing := false
	if touched_down:
		slide_landing = _slide_buffer > 0.0
		_landing_recovery = _horizontal_speed() > preset.landing_speed_threshold
	elif not grounded or _horizontal_speed() <= preset.landing_speed_threshold:
		_landing_recovery = false

	_grounded = grounded
	_was_grounded = grounded
	if touched_down:
		landed.emit(impact_speed, slide_landing)


func is_grounded() -> bool:
	return _grounded


func is_sliding() -> bool:
	return _sliding


func is_sneaking() -> bool:
	return _sneaking


func is_recovering_from_landing() -> bool:
	return _landing_recovery


func is_bunny_hop_pending() -> bool:
	return _bunny_hop_buffered and _jump_buffer > 0.0


func is_slide_boost_ready() -> bool:
	return _slide_cooldown <= 0.0


## Fire is blocked while sliding and while recovering from a fast landing.
func is_fire_allowed() -> bool:
	if _landing_recovery:
		return false
	return locomotion_state != LocomotionState.sliding


func horizontal_speed() -> float:
	return _horizontal_speed()


func _update_input(snapshot: PlayerInputSnapshot) -> void:
	_move_input = snapshot.move
	var input := _move_input
	if input.length() > 1.0:
		input = input.normalized()

	_sneaking = snapshot.sneak

	var speed := preset.walk_speed
	if _sneaking and not _sliding:
		speed = preset.sneak_speed

	_target_speed = speed * input.length()
	_wish_direction = body_basis * Vector3(input.x, 0.0, -input.y)
	_wish_direction.y = 0.0
	if not _wish_direction.is_zero_approx():
		_wish_direction = _wish_direction.normalized()


## Remembers a jump press for a short window so it can fire on touchdown, and
## tracks whether that press happened mid air for the bunny hop steer.
func _update_jump_buffer(delta: float, snapshot: PlayerInputSnapshot) -> void:
	if not _grounded:
		_jump_buffer = maxf(_jump_buffer - delta, 0.0)
		if _jump_buffer <= 0.0:
			_bunny_hop_buffered = false

	if snapshot.jump_pressed:
		_jump_buffer = preset.bunny_hop_jump_window
		_bunny_hop_buffered = not _grounded


func _update_slide(delta: float, snapshot: PlayerInputSnapshot) -> void:
	_slide_cooldown = maxf(_slide_cooldown - delta, 0.0)
	_slide_buffer = maxf(_slide_buffer - delta, 0.0)

	if _sliding:
		_slide_time_left -= delta
		if _slide_time_left <= 0.0 or not _grounded:
			_sliding = false
		return

	if snapshot.slide_pressed:
		_slide_buffer = preset.slide_land_buffer

	var can_enter := (
		_grounded
		and not _sneaking
		and _horizontal_speed() >= preset.slide_entry_speed
	)
	if _slide_buffer <= 0.0 or not can_enter:
		return

	_start_slide()


func _start_slide() -> void:
	_sliding = true
	_slide_buffer = 0.0
	_slide_time_left = preset.slide_duration
	if _slide_cooldown > 0.0:
		return
	_slide_cooldown = preset.slide_boost_cooldown

	var horizontal := _horizontal_velocity()
	var boosted := horizontal + horizontal.normalized() * preset.slide_boost_speed
	_set_horizontal_velocity(boosted.limit_length(preset.slide_max_speed))


func _apply_horizontal_movement(delta: float) -> void:
	if _jump_buffer > 0.0 and _grounded:
		return

	var horizontal := _horizontal_velocity()

	if _sliding:
		horizontal = _steer_slide(horizontal, delta)
		horizontal *= pow(preset.slide_friction_per_tick, delta * TICKS_PER_SECOND)
	elif _wish_direction.is_zero_approx():
		if _grounded:
			horizontal *= pow(preset.ground_friction_per_tick, delta * TICKS_PER_SECOND)
	else:
		var acceleration := preset.air_acceleration
		if _grounded:
			acceleration = preset.ground_acceleration
		horizontal = horizontal.move_toward(
			_wish_direction * _target_speed, acceleration * delta
		)

	_set_horizontal_velocity(horizontal)


## Bends the slide towards the look direction, at a limited turn rate, and
## records how hard it is turning for the camera roll.
func _steer_slide(horizontal: Vector3, delta: float) -> Vector3:
	var turn := 0.0
	var heading := horizontal.normalized()
	var look := -body_basis.z
	look.y = 0.0
	look = look.normalized()
	if not heading.is_zero_approx() and not look.is_zero_approx():
		var angle := heading.angle_to(look)
		if heading.cross(look).y < 0.0:
			angle = -angle
		var max_turn := deg_to_rad(preset.slide_steer_speed) * delta
		turn = clampf(angle, -max_turn, max_turn)
		horizontal = heading.rotated(Vector3.UP, turn) * horizontal.length()

	var steer := 0.0
	if preset.slide_steer_speed > 0.0 and delta > 0.0:
		steer = -rad_to_deg(turn) / (preset.slide_steer_speed * delta)
	_slide_steer = clampf(steer, -1.0, 1.0)
	return horizontal


func _apply_vertical_movement(delta: float) -> void:
	if _grounded:
		velocity.y = 0.0
		if _jump_buffer > 0.0:
			_perform_jump()
	else:
		velocity.y = maxf(
			velocity.y - preset.gravity * delta, -preset.terminal_velocity
		)


## Jumps, turning a cancelled slide into extra speed and steering a bunny hop
## towards the look direction.
func _perform_jump() -> void:
	_jump_buffer = 0.0
	if _sliding:
		_sliding = false
		var horizontal := _horizontal_velocity()
		_set_horizontal_velocity(
			horizontal * (1.0 + preset.slide_jump_velocity_share)
		)
	velocity.y = sqrt(2.0 * preset.gravity * preset.jump_height)
	if _bunny_hop_buffered:
		_bunny_hop_buffered = false
		_set_horizontal_velocity(
			_horizontal_velocity() * preset.bunny_hop_velocity_multiplier
		)
		_steer_bunny_hop()
		bunny_hopped.emit()


## Rotates the horizontal velocity towards the flattened look direction by at
## most bunny_hop_steer_degrees, keeping its speed.
func _steer_bunny_hop() -> void:
	var horizontal := _horizontal_velocity()
	if horizontal.is_zero_approx():
		return

	var look := -body_basis.z
	look.y = 0.0
	if look.is_zero_approx():
		return
	look = look.normalized()

	var heading := horizontal.normalized()
	var angle := heading.angle_to(look)
	if heading.cross(look).y < 0.0:
		angle = -angle
	var max_turn := deg_to_rad(preset.bunny_hop_steer_degrees)
	var turn := clampf(angle, -max_turn, max_turn)
	_set_horizontal_velocity(heading.rotated(Vector3.UP, turn) * horizontal.length())


## Sinks the body into the slide pose and back out, keeping the feet planted.
func _update_slide_pose(delta: float, can_stand: Callable) -> void:
	var target_pose := 1.0 if _sliding else 0.0
	var pose := move_toward(_slide_pose, target_pose, preset.slide_pose_speed * delta)
	if pose < _slide_pose and can_stand.is_valid() and not can_stand.call():
		return
	_slide_pose = pose


func _horizontal_velocity() -> Vector3:
	return Vector3(velocity.x, 0.0, velocity.z)


func _set_horizontal_velocity(horizontal: Vector3) -> void:
	velocity.x = horizontal.x
	velocity.z = horizontal.z


func _horizontal_speed() -> float:
	return _horizontal_velocity().length()
