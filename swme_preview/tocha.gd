extends Sprite2D

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

@export var flash_every_beats: float = 2.0
@export var min_alpha: float = 0.15
@export var max_alpha: float = 1.0
@export var flash_sharpness: float = 2.5


@export var fallback_bpm: float = 120.0

var _idle_time: float = 0.0

var suppress_pulse: bool = false


func _preview_tick(delta: float) -> void:
	if suppress_pulse:
		return

	if not _sw.is_playing():
		_idle_time += delta

	var flash_intensity: float = 1.0 - get_flash_progress()
	flash_intensity = pow(flash_intensity, flash_sharpness)

	modulate.a = lerp(min_alpha, max_alpha, flash_intensity)


func get_current_track_time() -> float:
	if _sw.is_playing():
		return _sw.get_raw_playback_position()
	return _idle_time


func get_flash_duration() -> float:
	var bpm: float = _sw.get_bpm() if _sw.is_playing() else fallback_bpm
	var single_beat: float = 60.0 / max(bpm, 0.001)
	return single_beat * flash_every_beats


func get_flash_progress() -> float:
	if _sw.is_playing():
		return _sw.get_beat_phase(_sw.get_raw_playback_position(), flash_every_beats)
	return fposmod(_idle_time, get_flash_duration()) / get_flash_duration()
