class_name DevicePlayerInputSource
extends PlayerInputSource

const ACTION_FORWARD := &"w"
const ACTION_BACK := &"s"
const ACTION_LEFT := &"a"
const ACTION_RIGHT := &"d"
const ACTION_JUMP := &"space"
const ACTION_SLIDE := &"lShift"
const ACTION_SNEAK := &"lControl"

var _snapshot := PlayerInputSnapshot.new()


func poll() -> PlayerInputSnapshot:
	_snapshot.move = Vector2(
		Input.get_axis(ACTION_LEFT, ACTION_RIGHT),
		Input.get_axis(ACTION_BACK, ACTION_FORWARD)
	)
	_snapshot.sneak = Input.is_action_pressed(ACTION_SNEAK)
	_snapshot.jump_pressed = Input.is_action_just_pressed(ACTION_JUMP)
	_snapshot.jump_held = Input.is_action_pressed(ACTION_JUMP)
	_snapshot.slide_pressed = Input.is_action_just_pressed(ACTION_SLIDE)
	return _snapshot
