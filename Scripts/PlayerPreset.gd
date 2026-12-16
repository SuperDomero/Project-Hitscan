class_name PlayerPreset
extends Resource

## Tunables for the player rig. PlayerMovement holds one preset reference for
## the scene; views cache it on ready and read their slice from it.

@export_group("Movement")
@export var walk_speed: float = 7.317
@export var sneak_speed: float = 3.295
@export var gravity: float = 32.0
@export var jump_height: float = 1.2522
@export var terminal_velocity: float = 78.4
@export var ground_acceleration: float = 40.0
@export var air_acceleration: float = 8.0
@export var ground_friction_per_tick: float = 0.546
## Minimum horizontal speed needed to enter a slide.
@export var slide_entry_speed: float = 3.885
## Instant speed gain on the first frame of a slide.
@export var slide_boost_speed: float = 12.914
@export var slide_max_speed: float = 18.77
@export var slide_duration: float = 1.0
@export var slide_friction_per_tick: float = 0.96
## Degrees per second the slide may bend towards the look direction.
@export var slide_steer_speed: float = 90.0
## Time before the next slide is allowed to grant its speed boost again.
@export var slide_boost_cooldown: float = 2.0
## Seconds a slide press is remembered, so pressing in mid air slides on landing.
@export var slide_land_buffer: float = 0.5
## Share of the sliding velocity added to the horizontal speed when a slide is
## cancelled into a jump, 1.0 adds the full sliding velocity.
@export var slide_jump_velocity_share: float = 1.0
## Seconds a jump press before landing is remembered, so it fires on touchdown.
@export var bunny_hop_jump_window: float = 0.2
## Degrees the horizontal velocity turns towards the look direction on a bunny hop.
@export var bunny_hop_steer_degrees: float = 60.0
## Share of the horizontal velocity kept on a bunny hop, 1.0 keeps all of it.
@export var bunny_hop_velocity_multiplier: float = 0.9
## Horizontal speed above which a touchdown starts landing recovery, blocking
## fire and holding the landing pose until the player slows back down.
@export var landing_speed_threshold: float = 7.317
## Impulse applied to a rigid body per m/s of the player's horizontal speed into
## it, in kg·m/s. Higher speeds (like a slide) shove harder.
@export var push_impulse_per_speed: float = 1.0
## Cap on the impulse from a single collision, in kg·m/s.
@export var push_max_impulse: float = 15.0
## Bodies heavier than this are not pushed, 0.0 pushes any mass.
@export var push_max_mass: float = 0.0
## Bodies lighter than this neither slow the player nor bend its path on impact.
## 0.0 lets every body block.
@export var push_ignore_mass: float = 5.0
## Height of the collision pill while sliding, also used to sink the body.
@export var slide_capsule_height: float = 0.1
@export var slide_pose_speed: float = 4.0
## Horizontal speed below which the player counts as standing still.
@export var idle_speed: float = 0.1

@export_group("Camera")
## Share of the body sink the camera follows, 1.0 drops with the full pose.
@export var slide_camera_drop_ratio: float = 1.0
## Field of view degrees subtracted at full slide depth; negative values widen it.
@export var slide_camera_fov_shrink: float = -30.0
## Roll degrees at full slide steering, leaning into the turn.
@export var slide_camera_roll_degrees: float = 4.0
## Slide speeds between which the lean grows, none below and full above.
@export var slide_camera_roll_slow_speed: float = 4.0
@export var slide_camera_roll_fast_speed: float = 14.0
## Roll degrees per second the camera catches up with the steering.
@export var slide_camera_roll_speed: float = 90.0
## Roll degrees kicked to the right on landing, layered over the slide roll.
@export var landing_camera_kick_degrees: float = 5.0
## Stiffness and damping of the spring that returns the kick to centre.
@export var landing_camera_kick_stiffness: float = 300.0
@export var landing_camera_kick_damping: float = 15.0
## Field of view degrees the camera kicks wider on a bunny hop.
@export var bunny_hop_camera_fov_kick: float = 3.284
## Degrees per second the bunny hop FOV kick returns to the base field of view.
@export var bunny_hop_camera_fov_kick_speed: float = 8.0

@export_group("Viewmodel")
## Radians of bob cycle per metre travelled on the ground.
@export var bob_frequency_scale: float = 1.5
## Horizontal sway in metres per unit of horizontal speed.
@export var bob_amplitude_scale: float = 0.01
## Upper limit of the horizontal sway in metres.
@export var bob_max_amplitude: float = 0.15
## Vertical bounce as a share of the horizontal sway.
@export var bob_vertical_amplitude_ratio: float = 0.5
## Roll degrees swaying side to side with the bob.
@export var bob_roll_amplitude_degrees: float = 1.5
## How quickly the pose interpolates between states, in blend units per second.
@export var pose_blend_speed: float = 10.0
## Metres of viewmodel offset per degree per second of look speed.
@export var sway_position_scale: float = 0.0006
## Degrees of viewmodel rotation per degree per second of look speed.
@export var sway_rotation_scale: float = 0.004
## Upper limit of the sway offset in metres.
@export var sway_max_position: float = 0.2
## Upper limit of the sway rotation in degrees.
@export var sway_max_rotation_degrees: float = 2.5
## How quickly the sway follows the look direction and settles back to rest.
@export var sway_smoothing: float = 12.0
## Local offset at the start of the procedural equip animation.
@export var equip_position_offset: Vector3 = Vector3(0.0, -0.25, -0.12)
## Local rotation in degrees at the start of the procedural equip animation.
@export var equip_rotation_degrees: Vector3 = Vector3(-35.0, 10.0, 15.0)
## Blend units per second the equip pose settles at.
@export var equip_speed: float = 3.5
## Equip amount below which the weapon counts as raised and fire is allowed.
@export var equip_fire_threshold: float = 0.1
## Local offset held while the active weapon is reloading.
@export var empty_position_offset: Vector3 = Vector3(0.0, -0.10, 0.05)
## Local rotation in degrees held while the active weapon is reloading.
@export var empty_rotation_degrees: Vector3 = Vector3(10.0, -18.0, -25.0)
## Blend units per second the empty pose fades in and out at.
@export var empty_blend_speed: float = 10.0
## Local offset held while recovering from a fast landing.
@export var landing_position_offset: Vector3 = Vector3.ZERO
## Local rotation in degrees held while recovering from a fast landing.
@export var landing_rotation_degrees: Vector3 = Vector3(30.0, 0.0, 0.0)
## Local offset applied while sliding.
@export var slide_position_offset: Vector3 = Vector3(-0.05, -0.05, 0.0)
## Local rotation in degrees applied while sliding, added to the resting pose.
@export var slide_rotation_degrees: Vector3 = Vector3(-20.0, 10.0, 40.0)
## Local offset applied while airborne.
@export var airborne_position_offset: Vector3 = Vector3(-0.05, -0.05, 0.0)
## Local rotation in degrees applied while airborne, added to the resting pose.
@export var airborne_rotation_degrees: Vector3 = Vector3(-20.0, 0.0, 0.0)

@export_group("Audio")
## Speeds between which the slide sound rises in pitch and volume.
@export var slide_audio_slow_speed: float = 1.885
@export var slide_audio_fast_speed: float = 8.77
@export var slide_audio_min_pitch: float = 0.85
@export var slide_audio_max_pitch: float = 1.35
@export var slide_audio_quiet_db: float = -46.0
@export var slide_audio_loud_db: float = -36.0
## Fraction of full volume the sound fades in or out per second.
@export var slide_audio_fade_speed: float = 8.0
## Extra pitch added to the landing sound when the landing starts a slide.
@export var landing_slide_pitch_bonus: float = 0.25
## Random pitch variation applied to every landing, in both directions.
@export var landing_pitch_variation: float = 0.3

@export_group("Speed FX")
## Velocity below this keeps the previous spawn orientation.
@export var speed_fx_min_velocity: float = 0.1
## Speed at which the effect starts to appear.
@export var speed_fx_min_speed: float = 8.0
## Speed at which the effect reaches full intensity and length.
@export var speed_fx_max_speed: float = 16.0
## Highest fraction of the emitter's amount that can be active.
@export var speed_fx_max_amount_ratio: float = 3.0
## How quickly the effect follows the speed.
@export var speed_fx_fade_speed: float = 6.0
## Spawn distance ahead of the camera at full speed, in metres. Negative values
## push the spawn box further ahead.
@export var speed_fx_spawn_offset_at_max_speed: float = -3.5
