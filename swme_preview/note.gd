extends Node2D

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

signal missed(note: Node2D)

@onready var sprite: Sprite2D = $Sprite2D

var note_type: String = "UP"
var hit_time: float = 0.0        # момент в треке (сек), когда нота должна быть в TargetZone
var travel_time: float = 2.0     # сколько секунд нота летит от SpawnPoint до TargetZone

var miss_after_seconds: float = 0.25
var spawn_pos: Vector2
var target_pos: Vector2
var audio_player: AudioStreamPlayer
var was_hit: bool = false
var is_finished: bool = false

const SHIMMER_SHADER := preload("res://swme_preview/note_shimmer.gdshader")
@export var shimmer_speed: float = 1.6
@export var shimmer_band_width: float = 0.25
@export var shimmer_strength: float = 1.2
@export var shimmer_darken: float = 0.35
@export var shimmer_opacity: float = 0.95
var _shimmer_material: ShaderMaterial
var _shimmer_phase: float = 0.0

@export var hit_fly_distance: float = 90.0
@export var hit_anim_time: float = 0.16

@export var double_note_scale: float = 0.8

@export var reverse_note_scale: float = 0.8

@export var bad_hit_fall_distance: float = 100.0
@export var bad_hit_anim_time: float = 0.38
@export var bad_hit_tint: Color = Color(1.0, 0.75, 0.2, 1.0)

@export var miss_fall_distance: float = 140.0
@export var miss_anim_time: float = 0.45

@export var bounce_height_px: float = 40.0
@export var bounce_tilt_deg: float = 12.0
@export var bounce_beats_per_hop: float = 1.0
@export_range(0.0, 1.0, 0.01) var bounce_rise_fraction: float = 0.25
@export_range(0.0, 1.0, 0.01) var bounce_hold_fraction: float = 0.12

var is_bounce: bool = false
var tutorial_protected := false
var is_wave: bool = false
var is_spin: bool = false
const NOTE_MOTION := preload("res://swme_preview/note_motion.gd")

const ARROW_TEXTURE_SCALE := 1154.0 / 1470.0
const REVERSE_TEXTURE_SCALE := 1204.0 / 1331.0

const ROTATIONS := {
	"UP": 0.0,
	"UP_RIGHT": 45.0,
	"RIGHT": 90.0,
	"DOWN_RIGHT": 135.0,
	"DOWN": 180.0,
	"DOWN_LEFT": 225.0,
	"LEFT": 270.0,
	"UP_LEFT": 315.0,
}

const DIRECTION_VECTORS := {
	"UP": Vector2(0.0, -1.0),
	"UP_RIGHT": Vector2(0.70710678, -0.70710678),
	"RIGHT": Vector2(1.0, 0.0),
	"DOWN_RIGHT": Vector2(0.70710678, 0.70710678),
	"DOWN": Vector2(0.0, 1.0),
	"DOWN_LEFT": Vector2(-0.70710678, 0.70710678),
	"LEFT": Vector2(-1.0, 0.0),
	"UP_LEFT": Vector2(-0.70710678, -0.70710678),
	"REVERSE": Vector2(1.0, 0.0),
	"REVERSE_BACK": Vector2(-1.0, 0.0),
}

const TEXTURES := {
	"UP": preload("res://swme_preview/sprite/gui/strelki/red.res"),
	"UP_RIGHT": preload("res://swme_preview/sprite/gui/strelki/orange.res"),
	"RIGHT": preload("res://swme_preview/sprite/gui/strelki/yellow.res"),
	"DOWN_RIGHT": preload("res://swme_preview/sprite/gui/strelki/cyan.res"),
	"DOWN": preload("res://swme_preview/sprite/gui/strelki/blue.res"),
	"DOWN_LEFT": preload("res://swme_preview/sprite/gui/strelki/magenta.res"),
	"LEFT": preload("res://swme_preview/sprite/gui/strelki/green.res"),
	"UP_LEFT": preload("res://swme_preview/sprite/gui/strelki/pink.res"),
	"REVERSE": preload("res://swme_preview/sprite/gui/strelki/реверс.res"),
	"REVERSE_BACK": preload("res://swme_preview/sprite/gui/strelki/реверсназад.res"),
}


func _ready() -> void:
	sprite.z_as_relative = false
	sprite.z_index = 31

	_shimmer_material = ShaderMaterial.new()
	_shimmer_material.shader = SHIMMER_SHADER
	_shimmer_material.set_shader_parameter("band_width", shimmer_band_width)
	_shimmer_material.set_shader_parameter("shimmer_strength", shimmer_strength)
	_shimmer_material.set_shader_parameter("shimmer_darken", shimmer_darken)
	_shimmer_material.set_shader_parameter("shine_opacity", shimmer_opacity)
	_shimmer_phase = randf()
	_sw.settings_changed.connect(_apply_appearance)
	_apply_appearance()


func _apply_appearance() -> void:
	var texture_type: String = note_type
	if ROTATIONS.has(note_type) and _sw.note_color_mode != "multicolor":
		texture_type = _sw.NOTE_COLOR_DIRECTIONS.get(_sw.note_color_mode, note_type)
	sprite.texture = TEXTURES.get(texture_type, sprite.texture)
	sprite.material = _shimmer_material if _sw.note_shimmer_enabled else null


func setup(type: String, hit_at: float, travel_seconds: float, from_pos: Vector2, to_pos: Vector2, player: AudioStreamPlayer, is_double: bool = false, bounce: bool = false, miss_after: float = 0.25, wave: bool = false, spin: bool = false) -> void:
	note_type = type
	hit_time = hit_at
	travel_time = travel_seconds
	miss_after_seconds = miss_after
	spawn_pos = from_pos
	target_pos = to_pos
	audio_player = player
	position = spawn_pos
	_apply_appearance()
	sprite.rotation_degrees = ROTATIONS.get(type, 0.0)
	if type == "REVERSE" or type == "REVERSE_BACK":
		sprite.scale *= REVERSE_TEXTURE_SCALE * reverse_note_scale
	else:
		sprite.scale *= ARROW_TEXTURE_SCALE
	if is_double:
		sprite.scale *= double_note_scale
	is_bounce = bounce
	is_wave = wave
	is_spin = spin
	add_to_group("active_notes")


func _preview_tick(delta: float) -> void:
	if is_finished:
		return

	if _sw.note_shimmer_enabled:
		_shimmer_phase = fposmod(_shimmer_phase + delta * _sw.tutorial_speed_scale * shimmer_speed, 1.0)
		_shimmer_material.set_shader_parameter("shimmer_phase", _shimmer_phase)

	var current_time: float = _sw.get_raw_playback_position()
	var progress: float = 1.0 if travel_time <= 0.0 else 1.0 - (hit_time - current_time) / travel_time

	_update_flight_visuals(progress)

	var judge_time: float = current_time + _sw.get_calibration_offset_ms() / 1000.0
	if not tutorial_protected and judge_time - hit_time > miss_after_seconds and current_time >= hit_time:
		_on_missed()


func _update_flight_visuals(progress: float) -> void:
	var flight_pos: Vector2 = spawn_pos.lerp(target_pos, progress)
	if is_wave:
		flight_pos.y += NOTE_MOTION.wave_offset(progress)
	var spin_angle: float = NOTE_MOTION.spin_rotation(progress, travel_time, 0.80) if is_spin else 0.0
	sprite.rotation_degrees = ROTATIONS.get(note_type, 0.0) + spin_angle
	sprite.self_modulate.a = 1.0

	if is_bounce and _sw.is_playing():
		var beat_pos: float = _sw.get_raw_playback_position()
		var cycle_t: float = _sw.get_beat_phase(beat_pos, bounce_beats_per_hop)

		var rise_end: float = clamp(bounce_rise_fraction, 0.0, 1.0)
		var hold_end: float = clamp(rise_end + bounce_hold_fraction, rise_end, 1.0)

		var pulse: float
		if cycle_t < rise_end:
			pulse = _ease_in_out(cycle_t / max(rise_end, 0.0001))
		elif cycle_t < hold_end:
			pulse = 1.0
		else:
			var fall_span: float = max(1.0 - hold_end, 0.0001)
			pulse = 1.0 - _ease_in_out((cycle_t - hold_end) / fall_span)

		var cycle_index: int = _sw.get_beat_cycle_index(beat_pos, bounce_beats_per_hop)
		var dir: float = 1.0 if cycle_index % 2 == 0 else -1.0

		flight_pos.y -= bounce_height_px * pulse
		sprite.rotation_degrees += bounce_tilt_deg * pulse * dir

	position = flight_pos


func _ease_in_out(t: float) -> float:
	t = clamp(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func mirror_x(viewport_width: float) -> void:
	if is_finished:
		return
	spawn_pos.x = viewport_width - spawn_pos.x
	target_pos.x = viewport_width - target_pos.x


func _on_missed() -> void:
	if is_finished:
		return
	is_finished = true
	remove_from_group("active_notes")
	missed.emit(self)
	_play_miss_animation()


func register_hit(judgment_color: Color = Color(1.0, 1.0, 1.0), is_bad_hit: bool = false) -> void:
	if is_finished:
		return
	was_hit = true
	is_finished = true
	remove_from_group("active_notes")

	if is_bad_hit:
		_play_bad_hit_animation()
	else:
		_play_hit_animation(judgment_color)


func _play_hit_animation(color: Color) -> void:
	var dir: Vector2 = DIRECTION_VECTORS.get(note_type, Vector2.UP)
	var end_pos: Vector2 = position + dir * hit_fly_distance

	var tw := _sw.animate(self)
	tw.set_parallel(true)
	tw.tween_property(self, "position", end_pos, hit_anim_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate", Color(color.r, color.g, color.b, 1.0), hit_anim_time * 0.3)
	tw.tween_property(sprite, "modulate:a", 0.0, hit_anim_time * 0.7).set_delay(hit_anim_time * 0.3)
	tw.chain().tween_callback(queue_free)


func _play_bad_hit_animation() -> void:
	var end_pos: Vector2 = position + Vector2(0, bad_hit_fall_distance)
	var wobble: float = 25.0 if randf() < 0.5 else -25.0

	var tw := _sw.animate(self)
	tw.set_parallel(true)
	tw.tween_property(self, "position", end_pos, bad_hit_anim_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(sprite, "rotation_degrees", sprite.rotation_degrees + wobble, bad_hit_anim_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "modulate", bad_hit_tint, bad_hit_anim_time * 0.3)
	tw.tween_property(sprite, "modulate:a", 0.0, bad_hit_anim_time * 0.7).set_delay(bad_hit_anim_time * 0.3)
	tw.chain().tween_callback(queue_free)


func _play_miss_animation() -> void:
	var end_pos: Vector2 = position + Vector2(0, miss_fall_distance)
	var spin: float = 180.0 if randf() < 0.5 else -180.0

	var tw := _sw.animate(self)
	tw.set_parallel(true)
	tw.tween_property(self, "position", end_pos, miss_anim_time) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(sprite, "rotation_degrees", sprite.rotation_degrees + spin, miss_anim_time)
	tw.tween_property(sprite, "modulate", Color(1.0, 0.2, 0.25, 1.0), miss_anim_time * 0.3)
	tw.tween_property(sprite, "modulate:a", 0.0, miss_anim_time * 0.7).set_delay(miss_anim_time * 0.3)
	tw.chain().tween_callback(queue_free)
