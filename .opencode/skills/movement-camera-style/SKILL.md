---
name: movement-camera-style
description: Use when writing, modifying, or extending player movement, sliding, look controls, camera effects, or player audio (slide loop, landing sound) in Project Hitscan (Godot 4). Covers PlayerMotor.gd, PlayerMovement.gd, PlayerCamera.gd, PlayerPreset.gd, PlayerInputSource.gd, PlayerLook.gd, PlayerSounds.gd, GlobalSettings, tick-based friction, slide mechanics, FOV/roll/landing-kick camera effects, AudioStreamPlayer3D wiring, and the exact code conventions this project uses.
---

# Project Hitscan — Movement & Camera Style

Godot 4, GDScript, `CharacterBody3D` + **Jolt Physics** (`project.godot`).
The simulation is a body-independent `PlayerMotor` owned by the scene-facing
`PlayerMovement` adapter; camera, viewmodel, audio and speed FX are observer
views reading motor state and the shared `PlayerPreset`. Match this structure
exactly when adding anything.

## Godot executable (Steam install)

- **Binary:** `/home/doma/.steam/debian-installation/steamapps/common/Godot Engine/godot.x11.opt.tools.64`
- **Version:** `4.7.2.stable.official.ed1daf0bf`
- Run the project:
  ```bash
  "/home/doma/.steam/debian-installation/steamapps/common/Godot Engine/godot.x11.opt.tools.64" --path /home/doma/Project-Hitscan
  ```
- Open the editor:
  ```bash
  "/home/doma/.steam/debian-installation/steamapps/common/Godot Engine/godot.x11.opt.tools.64" -e --path /home/doma/Project-Hitscan
  ```
- Headless validation / script run (no window):
  ```bash
  "/home/doma/.steam/debian-installation/steamapps/common/Godot Engine/godot.x11.opt.tools.64" --headless --path /home/doma/Project-Hitscan --quit
  ```

## Files and where things live

| Concern | File |
| --- | --- |
| Player rig root / body adapter | `Scripts/PlayerMovement.gd` (on the `Player` node) |
| Movement math, locomotion state, landing recovery | `Scripts/PlayerMotor.gd` (plain `RefCounted`, no nodes) |
| Shared player rig tuning | `Scripts/PlayerPreset.gd` (`Presets/player_default.tres`, `Presets/player_level_1.tres`) |
| Input snapshot and sources | `Scripts/PlayerInputSnapshot.gd`, `Scripts/PlayerInputSource.gd`, `Scripts/DevicePlayerInputSource.gd` |
| Camera effects | `Scripts/PlayerCamera.gd` (child of `Camera holder`) |
| Mouse look / pitch / pointer lock | `Scripts/PlayerLook.gd` (on the `Camera holder` node) |
| Viewmodel pose / equip / reload pose | `Scripts/weapon_holder.gd` (on the `WeaponHolder` node) |
| Weapon fire orchestration | `Scripts/WeaponManager.gd` (on the `WeaponManager` node) |
| Camera recoil | `Scripts/CameraRecoil.gd` (on the `RecoilPivot` node) |
| Speed-line particles | `Scripts/SpeedLineParticles.gd` (on the `Speed lines` node) |
| Slide/landing audio | `Scripts/PlayerSounds.gd` (on the `PlayerSounds` node) |
| Sensitivity / FOV / pitch limit / pointer state | `Scripts/GlobalSettings.gd` (static `class_name`) |
| Node hierarchy | `Scenes/player.tscn` |

Scene hierarchy (names matter, they are wired by typed node exports):

```
Player (CharacterBody3D)                    <- PlayerMovement.gd, yaw here
├── Model (Node3D)
│   ├── Body (MeshInstance3D)
│   ├── Hat (MeshInstance3D)
│   └── Sunglasses (MeshInstance3D)
├── CollisionShape3D (CapsuleShape3D, duplicated at runtime)
├── Camera holder (Node3D)                  <- PlayerLook.gd, pitch here, roll/drop here
│   ├── PlayerCamera (Node)                 <- PlayerCamera.gd, camera effects
│   ├── RecoilPivot (Node3D)                <- CameraRecoil.gd, recoil rotation
│   │   └── Camera3D                        <- FOV written by PlayerCamera only
│   ├── AudioListener3D
│   └── Speed lines (GPUParticles3D)        <- SpeedLineParticles.gd
├── PlayerSounds (Node)                     <- PlayerSounds.gd
├── PlayerSoundSource (AudioStreamPlayer3D)  <- looping slide loop
├── LandingSoundSource (AudioStreamPlayer3D) <- one-shot landing
├── GunViewport (SubViewport)
│   ├── WeaponHolder (Node3D)               <- weapon_holder.gd
│   │   └── WeaponManager (Node)            <- WeaponManager.gd
│   └── Camera3D
└── HUD
    ├── Crosshair
    ├── Ammo (Label)                        <- WeaponHUD.gd
    └── GunViewport (TextureRect)
```

- Yaw is applied to the **player** root (`_player.rotation.y` in `PlayerLook.gd`).
- Pitch is applied to the **Camera holder** (`rotation.x`, clamped by
  `GlobalSettings.pitch_limit_degrees`).
- Slide roll, landing kick and vertical camera drop are applied to the
  **Camera holder** by `PlayerCamera.gd`. Never rotate `Camera3D` itself.
- Typed node exports (`@export var player: PlayerMovement`) are assigned as
  `NodePath` in the scene and **must** be listed in the node's
  `node_paths=PackedStringArray(...)` attribute so Godot resolves them on
  instantiation.
- `PlayerMovement` holds the scene's single `PlayerPreset` reference; every view
  caches it on `_ready` and reads its fields directly. Views do not re-export
  tuning values.
- `PlayerSounds` and `SpeedLineParticles` null-check their node references so the
  rig still works without audio or particles.

## Code conventions (non-negotiable)

- GDScript, fully typed. `const ACTION_W := &"w"` style `StringName` action constants,
  never raw string literals in `Input` calls (`DevicePlayerInputSource.gd`).
- Private state prefixed `_`.
- Group preset tuning with `@export_group("Name")`; give each field a leading
  `##` doc comment when meaning is not obvious (`PlayerPreset.gd`).
- Defaults carry absurdly precise decimals (`7.317`, `1.2522`, `0.546`). These are
  hand-tuned — **do not round, retune, or "clean up" numbers unless asked.**
- Keep the motor body-independent: `PlayerMotor` owns simulation, `PlayerMovement`
  owns the `CharacterBody3D`, collision push, capsule/model geometry and node
  wiring. Do not move node access into the motor.
- Keep one writer per property. Camera FOV belongs to `PlayerCamera`; camera
  holder roll belongs to `PlayerCamera`; player yaw belongs to `PlayerLook`;
  recoil pivot rotation belongs to `CameraRecoil`; body/capsule pose belongs to
  `PlayerMovement`.
- Do not add comments to code you write beyond `##` doc comments on nontrivial
  methods — this project is comment-light.

## Physics pipeline

`PlayerMovement._physics_process` is the fixed body adapter pipeline:

1. `var snapshot := input_source.poll()`
2. `_motor.body_basis = global_basis`
3. `_motor.step(delta, snapshot, Callable(self, "_has_room_to_stand"))`
4. `_apply_pose_geometry(_motor.slide_pose)`
5. `velocity = _motor.velocity`, save `move_velocity`, `move_and_slide()`
6. `_push_rigid_bodies(move_velocity)`
7. `_keep_momentum_through_light_bodies(move_velocity)`
8. `_motor.sync_body(velocity, is_on_floor())`
9. `_log_inputs(delta, snapshot)`

`PlayerMotor.step` is the pre-move phase: input, jump/slide buffers, horizontal
and vertical movement, slide pose (calling `can_stand` through a `Callable`).
`PlayerMotor.sync_body` is the post-move phase: adopts collision-corrected
velocity and floor state, resolves landing recovery and emits
`landed(impact_speed, slide_landing)`. Bunny hops emit `bunny_hopped` from the
motor. `PlayerMovement` forwards both signals to the views.

Views observe on their own schedules:
- `PlayerCamera` runs `_physics_process` with `process_priority = 2` after the
  player and owns FOV, slide roll, landing kick, vertical follow via
  `player.pose_sink`, and the bunny-hop FOV kick. It skips the landing kick when
  `player.is_bunny_hop_pending()`.
- `PlayerSounds` runs `_physics_process` (priority 2) for the slide loop and
  subscribes to `player.landed` for the one-shot.
- `WeaponHolder` runs `_process` and derives its pose from
  `player.locomotion_state`, `player.is_recovering_from_landing()` and
  `player.slide_pose`; it does not track its own walk/landing state.
- `SpeedLineParticles` runs `_process` and derives its landing lock from
  `player.is_recovering_from_landing()`.

## Movement model

Simulation is Quake/Source-flavoured and **tick-based**:

```gdscript
const TICKS_PER_SECOND: float = 20.0
horizontal *= pow(preset.ground_friction_per_tick, delta * TICKS_PER_SECOND)
```

All friction/retention values are **per-tick multipliers**; always convert to
per-frame with `pow(value, delta * TICKS_PER_SECOND)`. Never apply them linearly.

Derived quantities are computed from the tunables, not hardcoded:

```gdscript
velocity.y = sqrt(2.0 * preset.gravity * preset.jump_height)
```

Key tunables (`PlayerPreset.gd`): walk `7.317`, sneak `3.295`, gravity
`32.0`, jump_height `1.2522`, terminal_velocity `78.4`, ground accel `40.0`,
air accel `8.0`, ground friction/tick `0.546`.

Wish direction is body-relative and flattened:

```gdscript
_wish_direction = body_basis * Vector3(input.x, 0.0, -input.y)
_wish_direction.y = 0.0
```

Analog input length is preserved (`_target_speed = speed * input.length()`), and
movement uses `move_toward` with ground vs air acceleration. When there is no
wish direction on the floor, apply ground friction. This is deliberate: air
strafing and momentum preservation are part of the feel — keep `air_acceleration`
low and friction velocity-proportional.

## Slide model (the signature mechanic)

State is a small machine in `PlayerMotor`: `_sliding`, `_slide_time_left`,
`_slide_cooldown`, `_slide_buffer`, plus pose/steer interpolants and
`locomotion_state` (`idle`, `walking`, `mid_air`, `sliding`).

- Entry needs floor, not sneaking, and speed ≥ `slide_entry_speed` (`3.885`).
- **Land buffer**: `snapshot.slide_pressed` sets `_slide_buffer =
  slide_land_buffer` (`0.5`), so pressing in mid-air slides on landing.
- **Boost**: on entry, add `horizontal.normalized() * slide_boost_speed` (`12.914`),
  clamped to `slide_max_speed` (`18.77`); gated by `slide_boost_cooldown` (`2.0`).
- Slide ends on `slide_duration` (`1.0`) expiry or leaving the floor.
- While sliding, friction is `slide_friction_per_tick` (`0.96`) and heading is
  steered toward the look direction at `slide_steer_speed` (`90°`/s) — see
  `_steer_slide`, which also outputs `_slide_steer ∈ [-1, 1]` for the camera lean.
- Jumping cancels the slide and boosts horizontal speed by
  `slide_jump_velocity_share`.
- Landing recovery starts on touchdown above `landing_speed_threshold`; it
  blocks fire and holds the landing pose until horizontal speed drops back to
  the threshold, and ends immediately when airborne.

**Slide pose** sinks the whole body, not just the camera:

```gdscript
_capsule.height = lerpf(_standing_height, _crouch_height, pose)
var sink := (_standing_height - _capsule.height) * -0.5
_collision_shape.position.y = sink
_model.position.y = _model_stand_y + sink
_pose_sink = sink
```

Standing up is refused while blocked, tested by swapping the pose geometry and
calling `test_move(...)` (`PlayerMovement._has_room_to_stand`).

## Camera effect style

Camera effects are **derived from simulation state each physics tick**, never
driven by animation or tween nodes. `PlayerCamera._update` owns them and keeps
them `move_toward`-smoothed:

- **FOV punch**: `_camera.fov = GlobalSettings.field_of_view -
  _preset.slide_camera_fov_shrink * player.slide_pose + _bunny_hop_fov_kick`.
  Note: `slide_camera_fov_shrink` is `-30.0`, so despite the name it *widens*
  FOV by 30° at full slide depth — a speed-rush effect. The base FOV always comes
  from `GlobalSettings.field_of_view`; never hardcode FOV.
- **Speed-weighted lean/roll**: grows with a `speed_weight` via `inverse_lerp`
  between `slide_camera_roll_slow_speed` (`4.0`) and `..._fast_speed` (`14.0`),
  scaled by `slide_camera_roll_degrees` (`4.0`) and `player.slide_steer`,
  smoothed at `slide_camera_roll_speed` (`90°`/s).
- **Single roll application**: `PlayerCamera` is the only place that writes
  `_holder.rotation.z`, combining every roll source so they layer instead of
  overwriting: `rotation.z = deg_to_rad(-(_slide_roll + _landing_kick))`. The
  negation means a positive roll degrees value banks the camera *right*.
- **Landing kick (Valve-style)**: the `landed` signal sets `_landing_kick` to
  `landing_camera_kick_degrees` (`5.0`) unless a bunny hop is pending;
  `_update` integrates a damped spring (`landing_camera_kick_stiffness` `300`,
  `landing_camera_kick_damping` `15`) back toward centre.
- **Bunny-hop FOV kick**: `bunny_hopped` sets `bunny_hop_camera_fov_kick` to
  `bunny_hop_camera_fov_kick`, decaying at `bunny_hop_camera_fov_kick_speed`.
- **Camera drop**: `slide_camera_drop_ratio` (`1.0`) = camera follows the full
  body sink through `player.pose_sink`.
- General pattern for a new effect: add a field to the relevant `PlayerPreset`
  group, keep state in the owning view or `PlayerMotor`, smooth toward targets
  with `move_toward(current, target, speed * delta)`, and write the node property
  in one place. Never write the same property from two modules.

Look is separate: `PlayerLook.gd` consumes `InputEventMouseMotion` only while
`GlobalSettings.pointer_locked`, applies `GlobalSettings.mouse_sensitivity`
(`0.0025`) to yaw, and to pitch with optional `invert_mouse_y` sign flip and
`GlobalSettings.pitch_limit_degrees`. Add input-driven aim behaviour there;
add state-driven camera effects in `PlayerCamera`.

## Audio style

Audio is node-based: every sound gets its own `AudioStreamPlayer3D` wired in
`player.tscn` with its stream assigned. All sound tuning, envelope state, and
playback live on the `PlayerSounds` node (`Scripts/PlayerSounds.gd`); the motor
never references audio nodes. Sources are fetched with `get_node_or_null` and
null-checked, so the player still works without audio. One-shots and loops use
**separate players** so a one-shot never cuts off a loop. An `AudioListener3D`
sits on the `Camera holder`. Streams are assigned in the scene, never
`load()`ed in code; a looping import sets `edit/loop_mode` in the `.import`
(enum: `0` detect, `1` disabled, `2` forward).

- **Slide loop** (`PlayerSoundSource`, `PlayerSounds.update_slide_audio(delta)`):
  reads `player.is_sliding()` and `player.horizontal_speed()`. Playback is gated
  by a `_sound_fade` envelope (`move_toward` toward `1` while sliding else `0`,
  at `slide_audio_fade_speed`); the player starts when the fade becomes audible
  and stops at silence. Pitch and volume rise with horizontal speed via
  `inverse_lerp(slide_audio_slow_speed, slide_audio_fast_speed, horizontal_speed)`:
  pitch `slide_audio_min_pitch`→`slide_audio_max_pitch`, volume
  `slide_audio_quiet_db`→`slide_audio_loud_db` plus `linear_to_db(_sound_fade)`.
- **Landing one-shot** (`LandingSoundSource`, `PlayerSounds.play_landing`):
  fired by the motor's `landed(impact_speed, slide_landing)` signal forwarded
  through `PlayerMovement`. Pitch is `1.0` plus `landing_slide_pitch_bonus` when
  that landing starts a slide, plus
  `randf_range(-landing_pitch_variation, landing_pitch_variation)`.

The landing sound and `PlayerCamera`'s landing kick both react to the same
`landed` signal, so they stay in sync.

## When adding a feature

1. Put a new tunable in the right `PlayerPreset` group with a precise default;
   keep per-weapon tuning on `Weapon` and user settings in `GlobalSettings`.
2. Keep simulation in `PlayerMotor` (`step`/`sync_body`); keep body/collision
   work in `PlayerMovement`; keep presentation in the owning observer view.
3. Smooth toward targets with `move_toward(..., speed * delta)`; convert any
   per-tick constant with `pow(v, delta * TICKS_PER_SECOND)`. For springy kicks,
   integrate a stiffness/damping spring into a state field instead.
4. **Write each node property from exactly one function.** Accumulate layered
   effects into state fields, then combine them in one write. Never write the
   same property from two modules.
5. Apply transforms to the same nodes the project already uses (player = yaw,
   holder = pitch/roll/drop, Camera3D = FOV only); use separate audio players for
   separate sounds and route all playback through `PlayerSounds`.
6. Wire new node references as typed exports plus `node_paths` in `player.tscn`,
   and add a scripted-input integration test when movement behaviour changes.
7. Expose runtime state in `_log_inputs` only if useful for tuning.
