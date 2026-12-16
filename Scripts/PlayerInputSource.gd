class_name PlayerInputSource
extends RefCounted

## Supplies one PlayerInputSnapshot per physics tick. PlayerMovement defaults
## to the device source; tests inject a scripted source through the same seam.

func poll() -> PlayerInputSnapshot:
	return PlayerInputSnapshot.new()
