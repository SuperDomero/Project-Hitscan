class_name ScriptedPlayerInputSource
extends PlayerInputSource

## Scriptable PlayerInputSource for tests. Held state stays until changed;
## press_jump() and press_slide() produce a one-tick press edge on the next poll.

var move := Vector2.ZERO
var sneak := false
var jump_held := false

var _jump_pressed := false
var _slide_pressed := false
var _snapshot := PlayerInputSnapshot.new()


func poll() -> PlayerInputSnapshot:
	_snapshot.move = move
	_snapshot.sneak = sneak
	_snapshot.jump_pressed = _jump_pressed
	_snapshot.jump_held = jump_held or _jump_pressed
	_snapshot.slide_pressed = _slide_pressed
	_jump_pressed = false
	_slide_pressed = false
	return _snapshot


func press_jump() -> void:
	_jump_pressed = true


func press_slide() -> void:
	_slide_pressed = true


func reset() -> void:
	move = Vector2.ZERO
	sneak = false
	jump_held = false
	_jump_pressed = false
	_slide_pressed = false
