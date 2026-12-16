class_name PlayerMovement
extends CharacterBody3D

## Scene-facing player rig module. Owns the PlayerPreset reference, the
## CharacterBody3D adapter, collision push and capsule/model pose geometry, and
## forwards the motor's read-only queries and signals to the other views.

signal landed(impact_speed: float, slide_landing: bool)
signal bunny_hopped

const INPUT_LOG_INTERVAL: float = 5.0

@export var preset: PlayerPreset
@export var collision_shape_path: NodePath = ^"CollisionShape3D"
@export var model_path: NodePath = ^"Model"

## Input source the motor polls each physics tick. Tests can replace it with a
## ScriptedPlayerInputSource through this field.
var input_source: PlayerInputSource = DevicePlayerInputSource.new()

var slide_pose: float:
	get:
		return _motor.slide_pose if _motor != null else 0.0

var slide_steer: float:
	get:
		return _motor.slide_steer if _motor != null else 0.0

var locomotion_state: PlayerMotor.LocomotionState:
	get:
		if _motor == null:
			return PlayerMotor.LocomotionState.idle
		return _motor.locomotion_state

## Downward offset of the capsule from its standing pose. PlayerCamera uses it
## to follow the body sink while sliding.
var pose_sink: float:
	get:
		return _pose_sink

@onready var _collision_shape: CollisionShape3D = get_node(collision_shape_path)
@onready var _model: Node3D = get_node(model_path)

var _motor: PlayerMotor
var _capsule := CapsuleShape3D.new()
var _standing_height := 0.0
var _crouch_height := 0.0
var _model_stand_y := 0.0
var _pose_sink := 0.0
var _input_log_accumulator := 0.0


func _enter_tree() -> void:
	if preset == null:
		preset = PlayerPreset.new()


func _ready() -> void:
	_motor = PlayerMotor.new(preset)
	_motor.landed.connect(_on_motor_landed)
	_motor.bunny_hopped.connect(_on_motor_bunny_hopped)

	_capsule = _collision_shape.shape.duplicate() as CapsuleShape3D
	_collision_shape.shape = _capsule
	_standing_height = _capsule.height
	_crouch_height = minf(preset.slide_capsule_height, _standing_height)
	_model_stand_y = _model.position.y
	_apply_pose_geometry(_motor.slide_pose)


func _physics_process(delta: float) -> void:
	var snapshot := input_source.poll()
	_motor.body_basis = global_basis
	_motor.step(delta, snapshot, Callable(self, "_has_room_to_stand"))
	_apply_pose_geometry(_motor.slide_pose)

	velocity = _motor.velocity
	var move_velocity := velocity
	move_and_slide()
	_push_rigid_bodies(move_velocity)
	_keep_momentum_through_light_bodies(move_velocity)
	_motor.sync_body(velocity, is_on_floor())
	_log_inputs(delta, snapshot)


func _on_motor_landed(impact_speed: float, slide_landing: bool) -> void:
	landed.emit(impact_speed, slide_landing)


func _on_motor_bunny_hopped() -> void:
	bunny_hopped.emit()


## Fire is blocked while sliding and while recovering from a fast landing.
func is_fire_allowed() -> bool:
	return _motor.is_fire_allowed() if _motor != null else true


func is_sliding() -> bool:
	return _motor.is_sliding() if _motor != null else false


func is_sneaking() -> bool:
	return _motor.is_sneaking() if _motor != null else false


func is_recovering_from_landing() -> bool:
	return _motor.is_recovering_from_landing() if _motor != null else false


func is_bunny_hop_pending() -> bool:
	return _motor.is_bunny_hop_pending() if _motor != null else false


func horizontal_speed() -> float:
	return Vector3(velocity.x, 0.0, velocity.z).length()


## Sinks the body into the slide pose and back out, keeping the feet planted.
func _apply_pose_geometry(pose: float) -> void:
	_capsule.height = lerpf(_standing_height, _crouch_height, pose)
	var sink := (_standing_height - _capsule.height) * -0.5
	_pose_sink = sink
	_collision_shape.position.y = sink
	_model.position.y = _model_stand_y + sink


## Standing up stays blocked while the standing shape does not fit in the
## space the crouched shape currently occupies.
func _has_room_to_stand() -> bool:
	_apply_pose_geometry(0.0)
	var has_room := not test_move(global_transform, Vector3.ZERO)
	_apply_pose_geometry(_motor.slide_pose)
	return has_room


## Applies an impulse to every rigid body the player ran into this tick. The
## move velocity is captured before move_and_slide, because that call removes the
## component that points into the surface.
func _push_rigid_bodies(move_velocity: Vector3) -> void:
	var horizontal := Vector3(move_velocity.x, 0.0, move_velocity.z)
	if horizontal.is_zero_approx():
		return

	var pushed: Array[int] = []
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var body := collision.get_collider() as RigidBody3D
		if body == null or body.freeze:
			continue
		if preset.push_max_mass > 0.0 and body.mass > preset.push_max_mass:
			continue
		var body_id := body.get_instance_id()
		if pushed.has(body_id):
			continue

		var normal := collision.get_normal()
		normal.y = 0.0
		if normal.is_zero_approx():
			continue
		normal = normal.normalized()

		var impact_speed := -horizontal.dot(normal)
		if impact_speed <= 0.0:
			continue

		var impulse := minf(
			impact_speed * preset.push_impulse_per_speed, preset.push_max_impulse
		)
		if impulse <= 0.0:
			continue

		pushed.append(body_id)
		body.sleeping = false
		body.apply_impulse(
			-normal * impulse,
			collision.get_position() - body.global_position
		)


## Restores the horizontal velocity move_and_slide removed on impact with bodies
## lighter than push_ignore_mass, so they are shoved aside instead of stopping
## the player or bending its path.
func _keep_momentum_through_light_bodies(move_velocity: Vector3) -> void:
	if preset.push_ignore_mass <= 0.0:
		return

	var horizontal := Vector3(move_velocity.x, 0.0, move_velocity.z)
	if horizontal.is_zero_approx():
		return

	var restored := Vector3(velocity.x, 0.0, velocity.z)
	var changed := false
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		var body := collision.get_collider() as RigidBody3D
		if body == null or body.freeze or body.mass >= preset.push_ignore_mass:
			continue
		if preset.push_max_mass > 0.0 and body.mass > preset.push_max_mass:
			continue

		var normal := collision.get_normal()
		normal.y = 0.0
		if normal.is_zero_approx():
			continue
		normal = normal.normalized()

		var removed := -horizontal.dot(normal)
		if removed <= 0.0:
			continue

		restored -= normal * removed
		changed = true

	if changed:
		velocity.x = restored.x
		velocity.z = restored.z


func _log_inputs(delta: float, snapshot: PlayerInputSnapshot) -> void:
	if not OS.is_debug_build():
		return
	_input_log_accumulator += delta
	if _input_log_accumulator < INPUT_LOG_INTERVAL:
		return
	_input_log_accumulator = 0.0
	print(
		"input=", snapshot.move,
		" slide=", _motor.is_sliding(),
		" sneak=", snapshot.sneak,
		" jump=", snapshot.jump_held,
		" | wish=", _motor.wish_direction,
		" target_speed=", _motor.target_speed,
		" velocity=", velocity,
		" on_floor=", is_on_floor(),
		" slide_time=", _motor.slide_time_left,
		" slide_buffer=", snappedf(_motor.slide_buffer, 0.01),
		" jump_buffer=", snappedf(_motor.jump_buffer, 0.01),
		" bunny_hop=", _motor.bunny_hop_buffered,
		" boost_ready=", _motor.is_slide_boost_ready(),
		" pose=", _motor.slide_pose
	)
