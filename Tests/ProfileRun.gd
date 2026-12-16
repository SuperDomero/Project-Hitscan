extends SceneTree

## Gameplay profiler for Project Hitscan.
##
## Loads level_1, reports whole-frame Engine timings, then microbenchmarks each
## mechanic's real per-frame entry point (and its per-call pieces) with a pinned
## state so the numbers are not polluted by the player drifting through the map.
##
## Run with:
##   godot --headless --path . --script res://Tests/ProfileRun.gd
##
## Values are CPU microseconds per call. Headless hides GPU cost; use
## --gpu-profile for rendering hotspots.

const LEVEL_SCENE := preload("res://Scenes/level_1.tscn")

const ITERATIONS := 4000
const WARMUP := 400

var _level: Node
var _player: PlayerMovement
var _source: ScriptedPlayerInputSource
var _holder: WeaponHolder
var _manager: WeaponManager
var _weapon: Weapon
var _look: Node3D
var _camera: PlayerCamera
var _recoil: CameraRecoil
var _speed_fx: Node
var _sounds: PlayerSounds
var _motor: PlayerMotor
var _motor_snapshot := PlayerInputSnapshot.new()
var _rows: Array[Dictionary] = []

var _overhead_delta := 0.0
var _overhead_plain := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	Engine.max_fps = 60
	GlobalSettings.pointer_locked = true

	_level = LEVEL_SCENE.instantiate()
	_player = _level.get_node("Player") as PlayerMovement
	_source = ScriptedPlayerInputSource.new()
	_player.input_source = _source
	root.add_child(_level)
	for _i in 30:
		await process_frame

	_holder = _player.get_node("GunViewport/WeaponHolder") as WeaponHolder
	_manager = _holder.get_node("WeaponManager") as WeaponManager
	_weapon = _manager.active_weapon as Weapon
	_look = _player.get_node("Camera holder") as Node3D
	_camera = _player.get_node("Camera holder/PlayerCamera") as PlayerCamera
	_recoil = _player.get_node("Camera holder/RecoilPivot") as CameraRecoil
	_speed_fx = _player.get_node("Camera holder/Speed lines") as Node
	_sounds = _player.get_node("PlayerSounds") as PlayerSounds

	if _player == null or _holder == null or _manager == null or _weapon == null:
		print("PROFILE ERROR: could not resolve player nodes.")
		quit(1)
		return

	print("")
	print("=== Project Hitscan gameplay profile ===")
	print("scene=%s  weapons=%d  physics=%d Hz" % [
		_level.scene_file_path, _manager._weapons.size(), Engine.physics_ticks_per_second
	])
	print("")

	_release_input()
	await _report_frame_window("idle (no input)", 60, false)
	await _report_frame_window("walking, jumping, sliding, firing", 120, true)
	await _pin_state()
	_run_microbenchmarks()
	_report()

	await process_frame
	quit(0)


## Real engine-reported cost for a short, representative live frame.
func _report_frame_window(label: String, frames: int, drive: bool) -> void:
	var process_total := 0.0
	var physics_total := 0.0
	var physics_steps := 0
	var wall_start := Time.get_ticks_usec()
	var physics_before := Engine.get_physics_frames()
	for frame in frames:
		if drive:
			_drive_input(frame)
		else:
			_release_input()
		await process_frame
		process_total += Performance.get_monitor(Performance.TIME_PROCESS)
		physics_total += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	physics_steps = Engine.get_physics_frames() - physics_before
	var wall := float(Time.get_ticks_usec() - wall_start) / float(frames) / 1_000_000.0

	print("[Whole frame: %s]" % label)
	print("  wall frame time : %8.3f ms  (%5.1f fps)" % [wall * 1000.0, 1.0 / maxf(wall, 0.000001)])
	print("  process total   : %8.3f ms" % (process_total / frames * 1000.0))
	print("  physics total   : %8.3f ms  (%d steps / %d frames)" % [
		physics_total / frames * 1000.0, physics_steps, frames
	])
	print("")


## Freezes the player in a grounded, walking, firing state so every benchmark
## call sees the same branch of every mechanic.
func _pin_state() -> void:
	Engine.max_fps = 0
	_source.reset()
	_source.move = Vector2(0.0, 1.0)
	for _i in 30:
		await physics_frame
	await process_frame

	_holder.play_equip()
	_holder._process(1.0)
	_manager.state = WeaponManager.State.READY

	_weapon.ammo = _weapon.clip_size
	_weapon.is_reloading = false
	_weapon.reload_elapsed = 0.0

	_recoil.kick(1.0, 0.5, 10.0)

	_motor = PlayerMotor.new(_player.preset)
	_motor.body_basis = Basis.IDENTITY
	_motor.sync_body(Vector3(0.0, 0.0, -_player.preset.walk_speed), true)
	_motor_snapshot.move = Vector2(0.0, 1.0)


func _run_microbenchmarks() -> void:
	# Call overhead baselines so the reported cost is the method's own work.
	_overhead_plain = _time_callable(Callable(self, "_noop"), ITERATIONS)
	_overhead_delta = _time_callable(Callable(self, "_noop_delta").bind(0.0), ITERATIONS)

	# --- PlayerMotor: the movement step and body sync phases. ---
	var motor_total := 0.0
	motor_total += _record(
		"PlayerMotor.step",
		Callable(_motor, "step").bind(1.0 / 60.0, _motor_snapshot, Callable(self, "_can_stand_true")),
		_overhead_delta
	)
	motor_total += _record(
		"PlayerMotor.sync_body",
		Callable(_motor, "sync_body").bind(Vector3(0.0, 0.0, -_player.preset.walk_speed), true),
		_overhead_delta
	)
	_add_summary("PlayerMotor (step + sync_body)", motor_total)

	# --- PlayerMovement: the body adapter pieces. ---
	var movement_parts: Array[Dictionary] = [
		{"label": "PlayerMovement._apply_pose_geometry", "fn": Callable(_player, "_apply_pose_geometry").bind(_player.slide_pose)},
		{"label": "PlayerMovement._push_rigid_bodies", "fn": Callable(_player, "_push_rigid_bodies").bind(Vector3.ZERO)},
		{"label": "PlayerMovement._keep_momentum_through_light_bodies", "fn": Callable(_player, "_keep_momentum_through_light_bodies").bind(Vector3.ZERO)},
	]
	var movement_total := 0.0
	for part in movement_parts:
		movement_total += _record(part.label, part.fn, _overhead_delta)
	_add_summary("PlayerMovement (body adapter pieces)", movement_total)

	# --- Other per-frame mechanics ---
	_record("PlayerCamera._physics_process", Callable(_camera, "_physics_process").bind(0.0), _overhead_delta)
	_record("PlayerLook._process (mouse aim)", Callable(_look, "_process").bind(0.0), _overhead_delta)
	_record("CameraRecoil._process (active kick)", Callable(_recoil, "_process").bind(0.0), _overhead_delta)
	_record("SpeedLineParticles._process", Callable(_speed_fx, "_process").bind(0.0), _overhead_delta)
	_record("WeaponHolder._process (pose)", Callable(_holder, "_process").bind(0.0), _overhead_delta)
	_record("WeaponManager._process (input)", Callable(_manager, "_process").bind(0.0), _overhead_delta)
	_record("Weapon._process (fire timer)", Callable(_weapon, "_process").bind(0.0), _overhead_delta)

	if _sounds != null:
		_record(
			"PlayerSounds.update_slide_audio",
			Callable(_sounds, "update_slide_audio").bind(0.0),
			_overhead_delta
		)

	# --- Event-driven paths ---
	_record(
		"WeaponHUD._refresh (on ammo change)",
		Callable(_player.get_node("HUD/Ammo"), "_refresh"),
		_overhead_plain,
		400
	)
	if _sounds != null:
		var weapon_sounds := _weapon.get_node_or_null("WeaponSounds") as WeaponSounds
		if weapon_sounds != null:
			_record(
				"WeaponSounds.play_fire (per shot)",
				Callable(weapon_sounds, "play_fire"),
				_overhead_plain,
				400
			)
	if _weapon._muzzle_flash != null:
		_record(
			"MuzzleFlash.play (per shot)",
			Callable(_weapon._muzzle_flash, "play"),
			_overhead_plain,
			400
		)


func _record(
	label: String, fn: Callable, overhead: float, iterations := ITERATIONS
) -> float:
	var us := _time_callable(fn, iterations) - overhead
	us = maxf(us, 0.0)
	_rows.append({"label": label, "us": us})
	return us


func _add_summary(label: String, us: float) -> void:
	_rows.append({"label": label, "us": us, "summary": true})


func _time_callable(fn: Callable, iterations: int) -> float:
	var warmup := mini(WARMUP, maxi(iterations / 4, 1))
	for _i in warmup:
		fn.call()
	var start := Time.get_ticks_usec()
	for _i in iterations:
		fn.call()
	var elapsed := Time.get_ticks_usec() - start
	return float(elapsed) / float(iterations)


func _report() -> void:
	_rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.us > b.us
	)
	var total := 0.0
	print("[Per-call CPU cost, sorted slowest first]")
	print("mechanic                                     time        % of scripted frame")
	print("-------------------------------------------- ----------- --------------------")
	for row in _rows:
		if row.get("summary", false):
			continue
		total += row.us
	for row in _rows:
		print(
			"%-44s %8.3f us %10.2f%%"
			% [row.label, row.us, (row.us / maxf(total, 0.0001)) * 100.0]
		)
	print("-------------------------------------------- ----------- --------------------")
	print("%-44s %8.3f us %10.2f%%" % ["sum of measured per-frame/event calls", total, 100.0])
	print("")
	print("Note: per-shot/event rows are one-off costs, not added every frame.")


## Reports the amortized cost of the debug input logger, which formats and
## prints a long line every INPUT_LOG_INTERVAL seconds.
func _report_logging_note() -> void:
	pass


func _noop() -> void:
	pass


func _noop_delta(_delta: float) -> void:
	pass


func _can_stand_true() -> bool:
	return true


func _release_input() -> void:
	for action in ["w", "a", "s", "d", "space", "lShift", "lControl", "fire"]:
		Input.action_release(action)
	if _source != null:
		_source.reset()


func _drive_input(frame: int) -> void:
	_source.move = Vector2(0.0, 1.0)
	if frame % 60 == 0:
		_source.press_jump()
	if frame % 90 == 40:
		_source.press_slide()
	if frame % 12 == 0:
		Input.action_press("fire")
	else:
		Input.action_release("fire")
