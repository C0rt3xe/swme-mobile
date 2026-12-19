extends ColorRect

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

@export var flash_every_beats: float = 1.0
@export var pulse_sharpness: float = 3.0
@export var fallback_bpm: float = 120.0
@export var follow_ui_theme: bool = false

const PALETTE_PARAMS := ["color_deep", "color_mid", "color_top", "highlight_color", "ray_color"]
var _menu_base_palette: Dictionary = {}

@export var wave_speed_boost: float = 0.6

var _idle_time: float = 0.0

const _WAVE_PHASE_RATES := {
	"phase_wave_a": 1.0,
	"phase_wave_b": 0.5,
	"phase_wave_c": 0.8,
	"phase_wave_d": 0.3,
	"phase_wave_e": 0.15,
	"phase_ray": 0.12,
	"phase_caustic": 0.35,
}

var _phases: Dictionary = {}


var _disabled: bool = false
var _applied_quality: int = -1


func _ready() -> void:

	for phase_name in _WAVE_PHASE_RATES:
		_phases[phase_name] = 0.0

	_sw.settings_changed.connect(_apply_quality)
	_apply_quality()
	if follow_ui_theme:
		material = material.duplicate()
		for param in PALETTE_PARAMS:
			_menu_base_palette[param] = material.get_shader_parameter(param)
		_sw.settings_changed.connect(_apply_menu_theme)
		_apply_menu_theme()


func _apply_menu_theme() -> void:
	var target: Color = _sw.color()
	var reference: Color = _menu_base_palette["color_mid"]
	var hue_delta: float = target.h - reference.h
	for param in _menu_base_palette:
		var base: Color = _menu_base_palette[param]
		var themed: Color = base
		if _sw.has_custom_color():
			themed = Color.from_hsv(fposmod(base.h + hue_delta, 1.0),
				0.0 if target.s < 0.001 else base.s, base.v, base.a)
		material.set_shader_parameter(param, themed)


func _apply_quality() -> void:
	if _applied_quality == _sw.background_quality:
		return # Язык/затемнение не должны менять управление анимацией переходов.
	_applied_quality = _sw.background_quality
	material.set_shader_parameter("quality", _applied_quality)
	_disabled = _applied_quality == 0
	set_process(not _disabled)


func _preview_tick(delta: float) -> void:
	if material == null or _disabled:
		return
	delta *= _sw.tutorial_speed_scale

	var progress: float
	if _sw.is_playing():
		progress = _sw.get_beat_phase(_sw.get_raw_playback_position(), flash_every_beats)
	else:
		_idle_time += delta
		var flash_duration: float = (60.0 / max(fallback_bpm, 0.001)) * flash_every_beats
		progress = fposmod(_idle_time, flash_duration) / flash_duration

	var pulse: float = pow(1.0 - progress, pulse_sharpness)
	material.set_shader_parameter("beat_pulse", pulse)

	var wave_speed = material.get_shader_parameter("speed")
	if wave_speed == null:
		wave_speed = 0.5

	var boost: float = 1.0 + pulse * wave_speed_boost

	for phase_name in _WAVE_PHASE_RATES:
		_advance_phase(phase_name, _WAVE_PHASE_RATES[phase_name] * wave_speed * boost, delta)


func _advance_phase(phase_name: String, rate: float, delta: float) -> void:
	var value: float = fposmod(_phases[phase_name] + rate * delta, TAU)
	_phases[phase_name] = value
	material.set_shader_parameter(phase_name, value)
