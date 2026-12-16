class_name PlayerInputSnapshot
extends RefCounted

## Input state consumed by PlayerMotor for one physics tick.

var move := Vector2.ZERO
var sneak := false
var jump_pressed := false
var jump_held := false
var slide_pressed := false
