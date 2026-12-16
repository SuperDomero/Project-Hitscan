extends SceneTree

const PLAYER_SCENE := preload("res://Scenes/player.tscn")
const LEVEL_SCENE := preload("res://Scenes/level_1.tscn")

var _checks := 0
var _failures := 0
var _landed_events: Array[Dictionary] = []
var _bunny_hop_count := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_motor_locomotion_transitions()
	_test_motor_slide_and_can_stand()
	_test_motor_slide_jump()
	_test_motor_bunny_hop()
	_test_motor_landing_recovery()
	_test_scripted_input_source()
	await _test_player_scripted_input()
	await _test_player_scene_wiring()
	await _test_player_camera_kicks()
	await _test_player_camera_slide_follow()
	await _test_preset_use()
	_test_level_preset()

	await process_frame
	print("")
	print("Player movement tests: %d checks, %d failures." % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_motor_locomotion_transitions() -> void:
	var preset := PlayerPreset.new()
	var motor := PlayerMotor.new(preset)
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.mid_air,
		"a fresh motor starts airborne"
	)
	motor.sync_body(Vector3.ZERO, true)
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.idle,
		"grounded stationary motor is idle"
	)

	var snapshot := PlayerInputSnapshot.new()
	snapshot.move = Vector2(0.0, 1.0)
	for _i in 30:
		_step_motor(motor, snapshot)
		motor.sync_body(motor.velocity, true)
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.walking,
		"moving on the ground is walking"
	)
	_check(
		is_equal_approx(motor.horizontal_speed(), preset.walk_speed),
		"walking converges on walk speed"
	)

	snapshot.sneak = true
	for _i in 60:
		_step_motor(motor, snapshot)
		motor.sync_body(motor.velocity, true)
	_check(
		is_equal_approx(motor.horizontal_speed(), preset.sneak_speed),
		"sneaking converges on sneak speed"
	)

	snapshot.sneak = false
	snapshot.move = Vector2.ZERO
	for _i in 120:
		_step_motor(motor, snapshot)
		motor.sync_body(motor.velocity, true)
		if motor.horizontal_speed() <= preset.idle_speed:
			break
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.idle,
		"ground friction returns the motor to idle"
	)

	snapshot.jump_pressed = true
	_step_motor(motor, snapshot)
	snapshot.jump_pressed = false
	_check(motor.velocity.y > 0.0, "a jump press gives upward velocity")
	motor.sync_body(motor.velocity, false)
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.mid_air,
		"leaving the floor is mid_air"
	)


func _test_motor_slide_and_can_stand() -> void:
	var preset := PlayerPreset.new()
	var motor := PlayerMotor.new(preset)
	motor.sync_body(Vector3.ZERO, true)
	var snapshot := PlayerInputSnapshot.new()
	snapshot.move = Vector2(0.0, 1.0)
	for _i in 30:
		_step_motor(motor, snapshot)
		motor.sync_body(motor.velocity, true)

	snapshot.move = Vector2.ZERO
	snapshot.slide_pressed = true
	_step_motor(motor, snapshot)
	snapshot.slide_pressed = false
	motor.sync_body(motor.velocity, true)
	_check(motor.is_sliding(), "a slide press on the ground starts a slide")
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.sliding,
		"sliding is its own locomotion state"
	)
	_check(motor.slide_pose > 0.0, "starting a slide sinks the slide pose")
	_check(not motor.is_fire_allowed(), "fire is blocked while sliding")
	_check(
		motor.horizontal_speed() > preset.walk_speed,
		"starting a slide grants the slide boost"
	)

	var ended_with_pose := false
	for _i in 240:
		_step_motor(motor, snapshot, false)
		motor.sync_body(motor.velocity, true)
		if not motor.is_sliding() and motor.slide_pose > 0.0:
			ended_with_pose = true
			break
	_check(not motor.is_sliding(), "the slide ends after its duration")
	_check(
		ended_with_pose and motor.slide_pose > 0.0,
		"can_stand blocks the slide pose from standing up"
	)
	var blocked_pose := motor.slide_pose
	_check(
		motor.locomotion_state == PlayerMotor.LocomotionState.sliding
			and not motor.is_fire_allowed(),
		"grounded slide pose still counts as sliding"
	)
	_step_motor(motor, snapshot, false)
	_check(
		is_equal_approx(motor.slide_pose, blocked_pose),
		"slide pose stays sunk while can_stand is false"
	)
	_step_motor(motor, snapshot, true)
	_check(
		motor.slide_pose < blocked_pose,
		"slide pose rises once can_stand is true"
	)


func _test_motor_slide_jump() -> void:
	var preset := PlayerPreset.new()
	var motor := PlayerMotor.new(preset)
	motor.sync_body(Vector3.ZERO, true)
	var snapshot := PlayerInputSnapshot.new()
	snapshot.move = Vector2(0.0, 1.0)
	for _i in 30:
		_step_motor(motor, snapshot)
		motor.sync_body(motor.velocity, true)
	snapshot.move = Vector2.ZERO
	snapshot.slide_pressed = true
	_step_motor(motor, snapshot)
	snapshot.slide_pressed = false
	motor.sync_body(motor.velocity, true)
	var sliding_speed := motor.horizontal_speed()

	snapshot.jump_pressed = true
	_step_motor(motor, snapshot)
	snapshot.jump_pressed = false
	_check(not motor.is_sliding(), "jumping cancels the slide")
	_check(
		is_equal_approx(
			motor.horizontal_speed(),
			sliding_speed * (1.0 + preset.slide_jump_velocity_share)
		),
		"a slide jump keeps the configured share of slide speed"
	)
	_check(motor.velocity.y > 0.0, "a slide jump leaves the ground")
	motor.sync_body(motor.velocity, false)
	_check(
		motor.is_fire_allowed(),
		"fire is allowed again in mid air after a slide jump"
	)


func _test_motor_bunny_hop() -> void:
	var preset := PlayerPreset.new()
	var motor := PlayerMotor.new(preset)
	_bunny_hop_count = 0
	motor.bunny_hopped.connect(func() -> void: _bunny_hop_count += 1)
	motor.sync_body(Vector3.ZERO, true)
	var snapshot := PlayerInputSnapshot.new()
	snapshot.move = Vector2(0.0, 1.0)
	for _i in 30:
		_step_motor(motor, snapshot)
		motor.sync_body(motor.velocity, true)
	snapshot.move = Vector2.ZERO

	snapshot.jump_pressed = true
	_step_motor(motor, snapshot)
	snapshot.jump_pressed = false
	motor.sync_body(motor.velocity, false)
	var airborne_speed := motor.horizontal_speed()

	snapshot.jump_pressed = true
	_step_motor(motor, snapshot)
	snapshot.jump_pressed = false
	_check(motor.is_bunny_hop_pending(), "a mid-air jump press buffers a bunny hop")
	motor.sync_body(motor.velocity, true)
	_check(
		motor.is_bunny_hop_pending(),
		"touchdown keeps the buffered bunny hop"
	)

	motor.body_basis = Basis(Vector3.UP, PI / 2.0)
	_step_motor(motor, snapshot)
	_check(_bunny_hop_count == 1, "the buffered jump emits bunny_hopped")
	_check(motor.velocity.y > 0.0, "the bunny hop jumps again")
	_check(
		absf(
			motor.horizontal_speed()
			- airborne_speed * preset.bunny_hop_velocity_multiplier
		) < 0.25,
		"bunny hop keeps the configured velocity share"
	)


func _test_motor_landing_recovery() -> void:
	var preset := PlayerPreset.new()
	var motor := PlayerMotor.new(preset)
	_landed_events.clear()
	motor.landed.connect(
		func(impact_speed: float, slide_landing: bool) -> void:
			_landed_events.append({
				"impact_speed": impact_speed,
				"slide_landing": slide_landing,
			})
	)
	motor.sync_body(Vector3.ZERO, true)
	_check(_landed_events.is_empty(), "settling onto the floor does not emit landed")

	motor.sync_body(Vector3.ZERO, false)
	var snapshot := PlayerInputSnapshot.new()
	_step_motor(motor, snapshot)
	var falling_impact := -motor.velocity.y
	motor.sync_body(Vector3(-8.0, 0.0, 0.0), true)
	_check(_landed_events.size() == 1, "a touchdown emits landed once")
	if not _landed_events.is_empty():
		var event: Dictionary = _landed_events[0]
		_check(
			is_equal_approx(float(event.impact_speed), falling_impact)
				and falling_impact > 0.0,
			"landed reports the downward impact speed"
		)
		_check(
			not bool(event.slide_landing),
			"landed reports no slide landing without a slide press"
		)
	_check(
		motor.is_recovering_from_landing(),
		"a fast touchdown starts landing recovery"
	)
	_check(not motor.is_fire_allowed(), "fire is blocked during landing recovery")
	motor.sync_body(Vector3(-4.0, 0.0, 0.0), true)
	_check(
		not motor.is_recovering_from_landing(),
		"landing recovery ends once the player slows down"
	)
	_check(motor.is_fire_allowed(), "fire returns after landing recovery")

	motor.sync_body(Vector3.ZERO, false)
	var air_slide := PlayerInputSnapshot.new()
	air_slide.slide_pressed = true
	_step_motor(motor, air_slide)
	motor.sync_body(Vector3.ZERO, true)
	_check(_landed_events.size() == 2, "a second touchdown emits landed")
	if _landed_events.size() >= 2:
		var second: Dictionary = _landed_events[1]
		_check(
			bool(second.slide_landing),
			"a buffered slide press is reported as a slide landing"
		)
	_check(
		not motor.is_recovering_from_landing(),
		"a slow touchdown does not start landing recovery"
	)


func _test_scripted_input_source() -> void:
	var source := ScriptedPlayerInputSource.new()
	source.move = Vector2(1.0, 0.0)
	source.sneak = true
	source.jump_held = true
	source.press_jump()
	source.press_slide()
	var first := source.poll()
	_check(
		first.move == Vector2(1.0, 0.0)
			and first.sneak
			and first.jump_pressed
			and first.jump_held
			and first.slide_pressed,
		"scripted source reports held state and press edges"
	)
	var second := source.poll()
	_check(
		not second.jump_pressed and not second.slide_pressed,
		"scripted press edges last one tick"
	)
	_check(
		second.move == Vector2(1.0, 0.0)
			and second.sneak
			and second.jump_held,
		"scripted held state persists between ticks"
	)


func _test_player_scripted_input() -> void:
	var fixture := _new_player_fixture(true)
	var player := fixture.player as PlayerMovement
	var source := fixture.source as ScriptedPlayerInputSource
	source.move = Vector2(0.0, 1.0)
	await _wait_physics_frames(20)
	_check(
		player.locomotion_state == PlayerMotor.LocomotionState.walking,
		"PlayerMovement polls the scripted input source and walks"
	)
	_check(
		player.horizontal_speed() > 0.0,
		"scripted input moves the physics body"
	)

	source.press_slide()
	await _wait_physics_frames(2)
	_check(player.is_sliding(), "scripted input drives the motor through PlayerMovement")
	_check(
		player.slide_pose > 0.0 and player.pose_sink < 0.0,
		"PlayerMovement owns the capsule pose sink"
	)
	var capsule := player.get_node("CollisionShape3D") as CollisionShape3D
	_check(
		(capsule.shape as CapsuleShape3D).height < 2.0,
		"the collision capsule sinks while sliding"
	)
	_free_player_fixture(fixture)


func _test_player_scene_wiring() -> void:
	var fixture := _new_player_fixture()
	var player := fixture.player as PlayerMovement
	await process_frame
	_check(
		player.get_script().resource_path == "res://Scripts/PlayerMovement.gd",
		"player.tscn attaches PlayerMovement"
	)
	_check(
		player.preset != null
			and player.preset.resource_path.ends_with("Presets/player_default.tres"),
		"player.tscn assigns the default player preset"
	)
	_check(
		player.input_source is ScriptedPlayerInputSource,
		"tests can inject a scripted input source"
	)

	var camera_holder := player.get_node("Camera holder") as Node3D
	var camera_node := player.get_node("Camera holder/PlayerCamera") as PlayerCamera
	var sounds := player.get_node("PlayerSounds") as PlayerSounds
	var holder := player.get_node("GunViewport/WeaponHolder") as WeaponHolder
	var manager := player.get_node(
		"GunViewport/WeaponHolder/WeaponManager"
	) as WeaponManager
	var speed_fx := player.get_node("Camera holder/Speed lines") as GPUParticles3D
	var recoil := player.get_node("Camera holder/RecoilPivot") as CameraRecoil
	var hud := player.get_node("HUD/Ammo") as WeaponHUD
	var world_camera := camera_holder.find_child(
		"Camera3D", true, false
	) as Camera3D

	_check(
		camera_node != null and camera_node.player == player,
		"PlayerCamera is wired to PlayerMovement"
	)
	_check(
		sounds != null and sounds.player == player,
		"PlayerSounds is wired to PlayerMovement"
	)
	_check(
		holder != null
			and holder.player == player
			and holder.weapon_manager == manager,
		"WeaponHolder is wired to PlayerMovement and WeaponManager"
	)
	_check(
		manager != null
			and manager.player == player
			and manager.weapon_holder == holder,
		"WeaponManager is wired to PlayerMovement and WeaponHolder"
	)
	_check(
		speed_fx != null
			and speed_fx.get("player") == player
			and speed_fx.get("camera_holder") == camera_holder,
		"SpeedLineParticles is wired to PlayerMovement and the camera holder"
	)
	_check(
		recoil != null and recoil.weapon_manager == manager,
		"CameraRecoil is wired to WeaponManager"
	)
	_check(
		hud != null and hud.weapon_manager == manager,
		"WeaponHUD is wired to WeaponManager"
	)
	_check(
		world_camera != null
			and is_equal_approx(world_camera.fov, GlobalSettings.field_of_view),
		"PlayerCamera initializes the base field of view"
	)
	_free_player_fixture(fixture)


func _test_player_camera_kicks() -> void:
	var fixture := _new_player_fixture()
	var player := fixture.player as PlayerMovement
	var camera_holder := player.get_node("Camera holder") as Node3D
	var world_camera := camera_holder.find_child(
		"Camera3D", true, false
	) as Camera3D
	await process_frame
	_check(
		is_equal_approx(camera_holder.rotation.z, 0.0),
		"the camera holder starts level"
	)

	player.landed.emit(10.0, false)
	await _wait_physics_frames(2)
	_check(
		absf(camera_holder.rotation.z) > 0.01,
		"PlayerCamera applies the landing kick to the camera holder roll"
	)

	var base_fov := GlobalSettings.field_of_view
	player.bunny_hopped.emit()
	await _wait_physics_frames(1)
	_check(
		world_camera.fov > base_fov,
		"PlayerCamera applies the bunny hop field of view kick"
	)
	_free_player_fixture(fixture)


func _test_player_camera_slide_follow() -> void:
	var fixture := _new_player_fixture(true)
	var player := fixture.player as PlayerMovement
	var source := fixture.source as ScriptedPlayerInputSource
	var camera_holder := player.get_node("Camera holder") as Node3D
	var world_camera := camera_holder.find_child(
		"Camera3D", true, false
	) as Camera3D
	var base_fov := GlobalSettings.field_of_view
	var stand_y := camera_holder.position.y
	source.move = Vector2(0.0, 1.0)
	await _wait_physics_frames(20)
	source.press_slide()
	await _wait_physics_frames(4)
	_check(player.is_sliding(), "the player is sliding for the camera test")
	_check(player.slide_pose > 0.0, "the slide pose is active")
	_check(
		world_camera.fov > base_fov,
		"PlayerCamera widens the field of view with the slide pose"
	)
	_check(
		camera_holder.position.y < stand_y,
		"PlayerCamera follows the slide pose downward"
	)

	var roll_before := camera_holder.rotation.z
	player.rotation.y = 0.7
	await _wait_physics_frames(6)
	_check(
		absf(player.slide_steer) > 0.0,
		"the motor records slide steering"
	)
	_check(
		absf(camera_holder.rotation.z - roll_before) > 0.005,
		"PlayerCamera rolls the camera holder with slide steering"
	)
	_free_player_fixture(fixture)


func _test_preset_use() -> void:
	var fixture := _new_player_fixture()
	_free_player_fixture(fixture)

	var custom_preset := PlayerPreset.new()
	custom_preset.bunny_hop_camera_fov_kick = 12.0
	custom_preset.equip_speed = 100.0
	var custom_fixture := _new_player_fixture(false, custom_preset)
	var custom_player := custom_fixture.player as PlayerMovement
	var custom_holder := custom_player.get_node(
		"GunViewport/WeaponHolder"
	) as WeaponHolder
	var custom_camera_holder := custom_player.get_node("Camera holder") as Node3D
	var custom_world_camera := custom_camera_holder.find_child(
		"Camera3D", true, false
	) as Camera3D
	await process_frame
	_check(custom_player.preset == custom_preset, "a scene uses the assigned preset reference")
	var base_fov := GlobalSettings.field_of_view
	custom_player.bunny_hopped.emit()
	await _wait_physics_frames(2)
	_check(
		custom_world_camera.fov > base_fov + 10.0,
		"PlayerCamera reads its kick from the shared preset"
	)
	custom_holder.play_equip()
	custom_holder._process(0.01)
	_check(
		custom_holder.is_equip_fire_ready(),
		"WeaponHolder reads equip speed from the shared preset"
	)
	_free_player_fixture(custom_fixture)


func _test_level_preset() -> void:
	var level := LEVEL_SCENE.instantiate()
	var level_player := level.get_node("Player") as PlayerMovement
	_check(
		level_player != null
			and level_player.preset != null
			and level_player.preset.resource_path.ends_with(
				"Presets/player_level_1.tres"
			),
		"level_1 assigns the level 1 player preset"
	)
	if level_player != null and level_player.preset != null:
		var level_preset := level_player.preset
		_check(
			is_equal_approx(level_preset.slide_steer_speed, 20.0)
				and is_equal_approx(level_preset.bunny_hop_camera_fov_kick, 10.0)
				and is_equal_approx(level_preset.push_ignore_mass, 1.0)
				and is_equal_approx(level_preset.slide_capsule_height, 0.3)
				and is_equal_approx(level_preset.slide_camera_roll_degrees, 15.0)
				and is_equal_approx(level_preset.landing_camera_kick_damping, 12.0),
			"the level 1 preset carries the former scene overrides"
		)
	level.free()


func _new_player_fixture(with_floor := false, preset: PlayerPreset = null) -> Dictionary:
	var player := PLAYER_SCENE.instantiate() as PlayerMovement
	var source := ScriptedPlayerInputSource.new()
	player.input_source = source
	if preset != null:
		player.preset = preset
	var floor_body: StaticBody3D = null
	if with_floor:
		floor_body = _make_floor()
		root.add_child(floor_body)
	root.add_child(player)
	return {
		"player": player,
		"source": source,
		"floor": floor_body,
	}


func _make_floor() -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape_node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40.0, 1.0, 40.0)
	shape_node.shape = box
	body.add_child(shape_node)
	body.position = Vector3(0.0, -1.5, 0.0)
	return body


func _free_player_fixture(fixture: Dictionary) -> void:
	var player := fixture.get("player") as Node
	if is_instance_valid(player):
		for audio in player.find_children("*", "AudioStreamPlayer", true, false):
			(audio as AudioStreamPlayer).stop()
		for audio in player.find_children("*", "AudioStreamPlayer3D", true, false):
			(audio as AudioStreamPlayer3D).stop()
		player.free()
	var floor_body := fixture.get("floor") as Node
	if is_instance_valid(floor_body):
		floor_body.free()
	fixture.clear()


func _step_motor(
	motor: PlayerMotor,
	snapshot: PlayerInputSnapshot,
	can_stand := true,
	delta := 1.0 / 60.0
) -> void:
	if can_stand:
		motor.step(delta, snapshot, Callable(self, "_can_stand_true"))
	else:
		motor.step(delta, snapshot, Callable(self, "_can_stand_false"))


func _can_stand_true() -> bool:
	return true


func _can_stand_false() -> bool:
	return false


func _wait_physics_frames(count: int) -> void:
	for _frame in count:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("  PASS  ", description)
	else:
		_failures += 1
		print("  FAIL  ", description)
