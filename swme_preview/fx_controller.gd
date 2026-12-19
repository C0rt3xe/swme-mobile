extends CanvasLayer

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

const SHADER_EFFECTS := {
	"FX_BW":        {"node": "Bw",        "phase_speed": 0.0},
	"FX_PIXELATE":  {"node": "Pixelate",  "phase_speed": 0.0},
	"FX_OLD_TV":    {"node": "OldTv",     "phase_speed": 0.55},
	"FX_INVERT":    {"node": "Invert",    "phase_speed": 0.0},
	"FX_GLITCH":    {"node": "Glitch",    "phase_speed": 1.0},
	"FX_ZOOM_BLUR": {"node": "ZoomBlur",  "phase_speed": 0.0},
	"FX_WAVE":      {"node": "Wave",      "phase_speed": 0.8},
	"FX_POSTERIZE": {"node": "Posterize", "phase_speed": 0.0},
	"FX_DUOTONE":   {"node": "Duotone",   "phase_speed": 0.0},
	"FX_HALFTONE":  {"node": "Halftone",  "phase_speed": 0.0},
	"FX_ENDING":    {"node": "Ending",    "phase_speed": 0.18},
	"FX_ASH_WIND":  {"node": "AshWind",   "phase_speed": 0.5},
	"FX_AQUA":      {"node": "Aqua",      "phase_speed": 0.0, "beat_pulse": true},
	"FX_DREAD":     {"node": "Dread",     "phase_speed": 0.12},
	"FX_RGB_SPLIT": {"node": "RgbSplit",  "phase_speed": 0.0, "beat_pulse": true},
}

const BEAT_PULSE_SHARPNESS := 3.0

@export var flash_rect_path: NodePath
@export var blackout_rect_path: NodePath   ## Чёрный рект BLACKOUT — лежит ПОСЛЕДНИМ в слое, накрывает даже вспышку

@export var camera_path: NodePath          ## CameraBob — тряска мира через его shake_offset
@export var hud_layer_path: NodePath       ## CanvasLayer с HUD — трясётся синхронно с миром
@export var background_rect_path: NodePath ## ColorRect фона с волновым шейдером (перекраска)

@export_group("Появление/уход шейдерных эффектов")
@export var fx_fade_time: float = 0.35

@export_group("Перекраска фона (BG_COLOR)")
@export_range(0.0, 1.0) var bg_saturation_blend: float = 0.85
@export_range(0.0, 1.0) var bg_value_blend: float = 0.6

@export_group("Плавный сброс на рестарте")
@export var restart_fade_time: float = 0.6

@export_group("Вспышка")
@export_range(0.0, 1.0) var flash_peak_alpha: float = 0.9
@export var flash_fade_time: float = 0.28
@export_range(0.0, 1.0) var flash_ramp_peak_alpha: float = 0.7
@export var flash_ramp_punch_time: float = 0.08

@export_group("Тряска")
@export var shake_amplitude_px: float = 30.0
@export var shake_decay_time: float = 0.45
@export var shake_rotation_deg: float = 0.7
@export_range(0.0, 1.0) var shake_bg_factor: float = 0.25

const BG_COLOR_UNIFORMS := ["color_deep", "color_mid", "color_top"]

@onready var _flash_rect: ColorRect = get_node_or_null(flash_rect_path)
@onready var _blackout_rect: ColorRect = get_node_or_null(blackout_rect_path)
@onready var _camera = get_node_or_null(camera_path)
@onready var _hud_layer: CanvasLayer = get_node_or_null(hud_layer_path)
@onready var _bg_rect: ColorRect = get_node_or_null(background_rect_path)

var _effects: Dictionary = {}

var _flash_tween: Tween
var _blackout_tween: Tween
var _bg_tween: Tween
var _bg_material: ShaderMaterial
var _bg_base_colors: Dictionary = {}
var _bg_restore_colors: Dictionary = {}

var _shake_strength: float = 0.0
var _shake_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for fx_type in SHADER_EFFECTS:
		var base_name: String = SHADER_EFFECTS[fx_type]["node"]
		_effects[fx_type] = {
			"rect": get_node_or_null(NodePath(base_name + "Rect")),
			"copy": get_node_or_null(NodePath(base_name + "Copy")),
			"tween": null,
			"phase": 0.0,
		}

	if _bg_rect and _bg_rect.material is ShaderMaterial:
		_bg_material = _bg_rect.material
		for uniform_name in BG_COLOR_UNIFORMS:
			_bg_base_colors[uniform_name] = _bg_material.get_shader_parameter(uniform_name)
		_bg_restore_colors = _bg_base_colors.duplicate()

	if _flash_rect:
		_flash_rect.visible = false
	if _blackout_rect:
		_blackout_rect.visible = false


func _preview_tick(delta: float) -> void:
	for fx_type in SHADER_EFFECTS:
		var speed: float = SHADER_EFFECTS[fx_type]["phase_speed"]
		if speed <= 0.0:
			continue
		var effect: Dictionary = _effects[fx_type]
		if effect["rect"] and effect["rect"].visible:
			effect["phase"] = fposmod(effect["phase"] + delta * speed, 1.0)
			effect["rect"].material.set_shader_parameter("fx_phase", effect["phase"])

	for fx_type in SHADER_EFFECTS:
		if not SHADER_EFFECTS[fx_type].get("beat_pulse", false):
			continue
		var beat_effect: Dictionary = _effects[fx_type]
		if beat_effect["rect"] == null or not beat_effect["rect"].visible:
			continue
		var pulse: float = 0.0
		if _sw.is_playing():
			var beat_phase: float = _sw.get_beat_phase(_sw.get_raw_playback_position())
			pulse = pow(1.0 - beat_phase, BEAT_PULSE_SHARPNESS)
		beat_effect["rect"].material.set_shader_parameter("fx_beat", pulse)

	if _shake_active:
		_shake_strength *= exp(-delta * 4.0 / max(shake_decay_time, 0.01))
		if _shake_strength < 0.5:
			_shake_active = false
			_apply_shake_offset(Vector2.ZERO, 0.0)
		else:
			var jitter := Vector2(
				_rng.randf_range(-1.0, 1.0),
				_rng.randf_range(-1.0, 1.0)
			) * _shake_strength
			var tilt: float = deg_to_rad(shake_rotation_deg) \
				* (_shake_strength / max(shake_amplitude_px, 0.01)) \
				* _rng.randf_range(-1.0, 1.0)
			_apply_shake_offset(jitter, tilt)


func _apply_shake_offset(jitter: Vector2, tilt: float = 0.0) -> void:
	if _camera and "shake_offset" in _camera:
		_camera.shake_offset = -jitter
		_camera.shake_rotation = tilt
	if _hud_layer:
		_hud_layer.offset = jitter
	if _bg_rect:
		var bg_layer := _bg_rect.get_parent() as CanvasLayer
		if bg_layer:
			bg_layer.offset = jitter * shake_bg_factor


func start_effect(fx_type: String, duration: float) -> void:
	var effect: Dictionary = _effects.get(fx_type, {})
	if effect.is_empty() or effect["rect"] == null:
		return

	duration = max(duration, 0.2)
	var fade: float = min(fx_fade_time, duration / 3.0)
	var hold: float = duration - 2.0 * fade

	if effect["tween"]:
		effect["tween"].kill()

	var rect: ColorRect = effect["rect"]
	rect.visible = true
	if effect["copy"]:
		effect["copy"].visible = true

	var tween := _sw.animate(self)
	tween.tween_property(rect.material, "shader_parameter/intensity", 1.0, fade) \
		.from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold)
	tween.tween_property(rect.material, "shader_parameter/intensity", 0.0, fade) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void:
		rect.visible = false
		if effect["copy"]:
			effect["copy"].visible = false
	)
	effect["tween"] = tween


func shake() -> void:
	_shake_strength = shake_amplitude_px
	_shake_active = true


func flash() -> void:
	if _flash_rect == null:
		return
	if _flash_tween:
		_flash_tween.kill()

	_flash_rect.visible = true
	_flash_rect.modulate = Color(1.0, 1.0, 1.0, flash_peak_alpha)

	_flash_tween = _sw.animate(self)
	_flash_tween.tween_property(_flash_rect, "modulate:a", 0.0, flash_fade_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void: _flash_rect.visible = false)


func flash_ramp(ramp_time: float) -> void:
	if _flash_rect == null:
		return
	if _flash_tween:
		_flash_tween.kill()

	_flash_rect.visible = true
	_flash_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var total: float = maxf(ramp_time, 0.1)
	var punch: float = minf(flash_ramp_punch_time, total * 0.25)

	_flash_tween = _sw.animate(self)
	_flash_tween.tween_property(_flash_rect, "modulate:a", flash_ramp_peak_alpha, total - punch) \
		.from(0.0).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	_flash_tween.tween_property(_flash_rect, "modulate:a", flash_peak_alpha, punch) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_property(_flash_rect, "modulate:a", 0.0, flash_fade_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void: _flash_rect.visible = false)


func flash_colored(color: Color, peak_alpha: float) -> void:
	if _flash_rect == null:
		return
	if _flash_tween:
		_flash_tween.kill()

	_flash_rect.visible = true
	_flash_rect.modulate = Color(color.r, color.g, color.b, clampf(peak_alpha, 0.0, 1.0))

	_flash_tween = _sw.animate(self)
	_flash_tween.tween_property(_flash_rect, "modulate:a", 0.0, flash_fade_time * 0.6) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func() -> void:
		_flash_rect.visible = false
		_flash_rect.modulate = Color(1.0, 1.0, 1.0, 0.0)
	)


func blackout(duration: float) -> void:
	if _blackout_rect == null:
		return
	if _blackout_tween:
		_blackout_tween.kill()

	_blackout_rect.modulate.a = 1.0
	_blackout_rect.visible = true

	_blackout_tween = _sw.animate(self)
	_blackout_tween.tween_interval(max(duration, 0.1))
	_blackout_tween.tween_callback(func() -> void: _blackout_rect.visible = false)


func fade_out() -> void:
	for fx_type in _effects:
		var effect: Dictionary = _effects[fx_type]
		if effect["tween"]:
			effect["tween"].kill()
			effect["tween"] = null
		var rect: ColorRect = effect["rect"]
		if rect == null or not rect.visible:
			continue
		var copy: Node = effect["copy"]
		var tween := _sw.animate(self)
		tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tween.tween_property(rect.material, "shader_parameter/intensity", 0.0, restart_fade_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_callback(func() -> void:
			rect.visible = false
			if copy:
				copy.visible = false
		)
		effect["tween"] = tween

	if _flash_rect and _flash_rect.visible:
		if _flash_tween:
			_flash_tween.kill()
		_flash_tween = _sw.animate(self)
		_flash_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_flash_tween.tween_property(_flash_rect, "modulate:a", 0.0, flash_fade_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_flash_tween.tween_callback(func() -> void: _flash_rect.visible = false)

	if _blackout_rect and _blackout_rect.visible:
		if _blackout_tween:
			_blackout_tween.kill()
		_blackout_tween = _sw.animate(self)
		_blackout_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_blackout_tween.tween_property(_blackout_rect, "modulate:a", 0.0, restart_fade_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_blackout_tween.tween_callback(func() -> void: _blackout_rect.visible = false)

	if _bg_material:
		if _bg_tween:
			_bg_tween.kill()
		_bg_restore_colors = _bg_base_colors.duplicate()
		var from_colors: Dictionary = {}
		for uniform_name in BG_COLOR_UNIFORMS:
			from_colors[uniform_name] = _bg_material.get_shader_parameter(uniform_name)
		_bg_tween = _sw.animate(self)
		_bg_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_bg_tween.tween_method(
			func(t: float) -> void:
				for uniform_name in BG_COLOR_UNIFORMS:
					var blended: Color = from_colors[uniform_name].lerp(_bg_base_colors[uniform_name], t)
					_bg_material.set_shader_parameter(uniform_name, blended),
			0.0, 1.0, restart_fade_time
		)

	_shake_active = false
	_shake_strength = 0.0
	_apply_shake_offset(Vector2.ZERO, 0.0)


func reset() -> void:
	for fx_type in _effects:
		var effect: Dictionary = _effects[fx_type]
		if effect["tween"]:
			effect["tween"].kill()
			effect["tween"] = null
		effect["phase"] = 0.0
		if effect["rect"]:
			effect["rect"].visible = false
			effect["rect"].material.set_shader_parameter("intensity", 0.0)
		if effect["copy"]:
			effect["copy"].visible = false

	if _flash_tween:
		_flash_tween.kill()
		_flash_tween = null
	if _flash_rect:
		_flash_rect.visible = false
		_flash_rect.modulate.a = 0.0

	if _blackout_tween:
		_blackout_tween.kill()
		_blackout_tween = null
	if _blackout_rect:
		_blackout_rect.visible = false

	if _bg_tween:
		_bg_tween.kill()
		_bg_tween = null
	if _bg_material:
		_bg_restore_colors = _bg_base_colors.duplicate()
		for uniform_name in BG_COLOR_UNIFORMS:
			_bg_material.set_shader_parameter(uniform_name, _bg_base_colors[uniform_name])

	_shake_active = false
	_shake_strength = 0.0
	_apply_shake_offset(Vector2.ZERO, 0.0)


func recolor_background(target: Color, fade_time: float, remember: bool = true) -> void:
	if _bg_material == null:
		return

	var target_colors: Dictionary = {}
	for uniform_name in BG_COLOR_UNIFORMS:
		var base: Color = _bg_base_colors[uniform_name]
		target_colors[uniform_name] = Color.from_hsv(
			target.h,
			lerpf(base.s, target.s, bg_saturation_blend),
			lerpf(base.v, target.v, bg_value_blend),
			base.a
		)

	if remember:
		_bg_restore_colors = target_colors.duplicate()

	if _bg_tween:
		_bg_tween.kill()

	if fade_time <= 0.01:
		for uniform_name in BG_COLOR_UNIFORMS:
			_bg_material.set_shader_parameter(uniform_name, target_colors[uniform_name])
		return

	var from_colors: Dictionary = {}
	for uniform_name in BG_COLOR_UNIFORMS:
		from_colors[uniform_name] = _bg_material.get_shader_parameter(uniform_name)

	_bg_tween = _sw.animate(self)
	_bg_tween.tween_method(
		func(t: float) -> void:
			for uniform_name in BG_COLOR_UNIFORMS:
				var blended: Color = from_colors[uniform_name].lerp(target_colors[uniform_name], t)
				_bg_material.set_shader_parameter(uniform_name, blended),
		0.0, 1.0, fade_time
	)


func restore_background(fade_time: float) -> void:
	if _bg_material == null:
		return
	if _bg_tween:
		_bg_tween.kill()

	if fade_time <= 0.01:
		for uniform_name in BG_COLOR_UNIFORMS:
			_bg_material.set_shader_parameter(uniform_name, _bg_restore_colors[uniform_name])
		return

	var from_colors: Dictionary = {}
	for uniform_name in BG_COLOR_UNIFORMS:
		from_colors[uniform_name] = _bg_material.get_shader_parameter(uniform_name)

	_bg_tween = _sw.animate(self)
	_bg_tween.tween_method(
		func(t: float) -> void:
			for uniform_name in BG_COLOR_UNIFORMS:
				var blended: Color = from_colors[uniform_name].lerp(_bg_restore_colors[uniform_name], t)
				_bg_material.set_shader_parameter(uniform_name, blended),
		0.0, 1.0, fade_time
	)
