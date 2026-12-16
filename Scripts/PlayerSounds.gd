class_name PlayerSounds
extends Node

## Observes the player motor and plays the slide loop and landing sounds.

@export var player: PlayerMovement
@export var sound_source_path: NodePath = ^"../PlayerSoundSource"
@export var landing_sound_path: NodePath = ^"../LandingSoundSource"

@onready var _sound_source: AudioStreamPlayer3D = get_node_or_null(sound_source_path)
@onready var _landing_source: AudioStreamPlayer3D = get_node_or_null(landing_sound_path)

var _preset: PlayerPreset
var _sound_fade := 0.0


func _ready() -> void:
	process_priority = 2
	_preset = player.preset if player != null else PlayerPreset.new()
	if player != null:
		player.landed.connect(_on_landed)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	update_slide_audio(delta)


func _on_landed(_impact_speed: float, slide_landing: bool) -> void:
	play_landing(slide_landing)


## Plays the looping slide sound while sliding, fading it in and out with the
## slide and pitching and raising its volume with the horizontal speed.
func update_slide_audio(delta: float) -> void:
	if player == null or _sound_source == null:
		return

	var sliding := player.is_sliding()
	var fade_target := 1.0 if sliding else 0.0
	_sound_fade = move_toward(
		_sound_fade, fade_target, _preset.slide_audio_fade_speed * delta
	)

	var audible := _sound_fade > 0.001
	if audible and not _sound_source.playing:
		_sound_source.play()
	elif not audible and _sound_source.playing:
		_sound_source.stop()
		return
	if not audible:
		return

	var speed_weight := clampf(
		inverse_lerp(
			_preset.slide_audio_slow_speed,
			_preset.slide_audio_fast_speed,
			player.horizontal_speed()
		),
		0.0,
		1.0
	)
	_sound_source.pitch_scale = lerpf(
		_preset.slide_audio_min_pitch, _preset.slide_audio_max_pitch, speed_weight
	)
	_sound_source.volume_db = (
		lerpf(_preset.slide_audio_quiet_db, _preset.slide_audio_loud_db, speed_weight)
		+ linear_to_db(_sound_fade)
	)


## Pitches the landing up when it begins a slide, plus a small random offset.
func play_landing(slide_landing: bool) -> void:
	if _landing_source == null:
		return
	var pitch := 1.0 + (_preset.landing_slide_pitch_bonus if slide_landing else 0.0)
	pitch += randf_range(
		-_preset.landing_pitch_variation, _preset.landing_pitch_variation
	)
	_landing_source.pitch_scale = maxf(pitch, 0.01)
	_landing_source.play()
