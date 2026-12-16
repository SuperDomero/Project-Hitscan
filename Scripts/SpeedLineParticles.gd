extends GPUParticles3D

## Speed-line effect driven by the player's velocity and landing recovery.

@export var player: PlayerMovement
@export var camera_holder: Node3D

@onready var _player: PlayerMovement = player

var _preset: PlayerPreset
var _particle_material: ParticleProcessMaterial = null
var _base_spawn_offset := 0.0
var _speed_ratio := 0.0
var _amount_ratio := 0.0
var _landing_lock := false


func _ready() -> void:
	local_coords = false
	_particle_material = process_material as ParticleProcessMaterial
	if _particle_material != null:
		_base_spawn_offset = _particle_material.emission_shape_offset.z
	_preset = _player.preset if _player != null else PlayerPreset.new()
	_update_orientation()
	amount_ratio = 0.0


func _process(delta: float) -> void:
	_update_landing()
	_update_orientation()
	_update_speed(delta)


## Locks the particles off while the player recovers from a fast landing and
## releases them once the player has slowed back down to walk speed.
func _update_landing() -> void:
	if _player == null:
		return

	var recovering := _player.is_recovering_from_landing()
	var was_locked := _landing_lock
	_landing_lock = recovering
	if _landing_lock and not was_locked:
		emitting = false
		restart()
	emitting = not _landing_lock


## Scales the active particle count and spawn offset with speed, using the same
## fade the shader effect used for its alpha.
func _update_speed(delta: float) -> void:
	if _player == null:
		return

	var speed := _player.velocity.length()
	var target_ratio := 0.0
	if _preset.speed_fx_max_speed > _preset.speed_fx_min_speed:
		target_ratio = clampf(
			inverse_lerp(
				_preset.speed_fx_min_speed, _preset.speed_fx_max_speed, speed
			),
			0.0,
			1.0
		)
	elif speed >= _preset.speed_fx_max_speed:
		target_ratio = 1.0
	if _landing_lock:
		target_ratio = 0.0

	var fade := 1.0 - exp(-_preset.speed_fx_fade_speed * delta)
	_speed_ratio = lerpf(_speed_ratio, target_ratio, fade)
	_amount_ratio = lerpf(
		_amount_ratio,
		target_ratio * _preset.speed_fx_max_amount_ratio,
		fade
	)
	amount_ratio = _amount_ratio

	if _particle_material != null:
		var distance := -lerpf(
			_base_spawn_offset,
			_preset.speed_fx_spawn_offset_at_max_speed,
			_speed_ratio
		)
		var target := global_position
		if camera_holder != null:
			target = (
				camera_holder.global_position
				+ camera_holder.global_basis * Vector3(0.0, 0.0, -distance)
			)
		else:
			target -= global_basis.z * distance
		var local_offset := global_basis.inverse() * (target - global_position)
		_particle_material.emission_shape_offset = local_offset


## Reorients the emitter so newly spawned particles face the player's velocity.
## Already spawned particles keep the orientation they were spawned with.
func _update_orientation() -> void:
	if _player == null:
		return

	var velocity := _player.velocity
	if velocity.length() < _preset.speed_fx_min_velocity:
		return

	var direction := velocity.normalized()
	var up := Vector3.UP
	if absf(direction.dot(up)) > 0.99:
		up = Vector3.BACK
	global_basis = Basis.looking_at(direction, up)
