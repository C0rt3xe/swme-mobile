extends Sprite2D

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

const REACTIONS: Array[Texture2D] = [
	preload("res://swme_preview/sprite/ignat/perfect.res"),
	preload("res://swme_preview/sprite/ignat/great.res"),
	preload("res://swme_preview/sprite/ignat/good.res"),
	preload("res://swme_preview/sprite/ignat/ok.res"),
	preload("res://swme_preview/sprite/ignat/miss.res"),
]
const DEFAULT_REACTION := 2
const BEAT_SQUASH := 0.055
const IDLE_BPM := 120.0
const SPRING_DECAY := 8.0
const SPRING_FREQUENCY := 22.0
const SPRING_IMPULSE := 5.5
const MAX_STRETCH := 1.10
const SWAY_DECAY := 7.5
const SWAY_FREQUENCY := 18.0
const SWAY_IMPULSE := 26.0
const SWAY_TRAVEL := Vector2(0.045, 0.028)
const SWAY_LEAN := 0.06981317 # 4°: верх тела поддаётся сильнее ног.
const MAX_MOTION_HEIGHT := MAX_STRETCH + SWAY_TRAVEL.y
const CONTENT_RECT := Rect2(336.0 / 2600.0, 166.0 / 2600.0, 1546.0 / 2600.0, 2189.0 / 2600.0)

@export var field_frame_path: NodePath
@export var conveyor_path: NodePath
@export var preferred_height: float = 620.0
@export var minimum_height: float = 280.0
@export var conveyor_clearance: float = 28.0
@export var reaction_duration: float = 0.7

@onready var _field: Sprite2D = get_node_or_null(field_frame_path)
@onready var _conveyor: Sprite2D = get_node_or_null(conveyor_path)

var reaction_index: int = DEFAULT_REACTION
var _reaction_left: float = 0.0
var _has_room := false
var _beat_phase: float = 0.0
var _spring_offset: float = 0.0
var _spring_velocity: float = 0.0
var _animation_scale := Vector2.ONE
var _sway_offset := Vector2.ZERO
var _sway_velocity := Vector2.ZERO
var _layout_captured := false
var _rest_field_anchor_y: float = 1.0
var _rest_field_offset_y: float = 0.0
var _rest_lane_bottom: float = 0.0
var _base_height: float = 0.0


func _ready() -> void:
	centered = false
	region_enabled = true
	get_viewport().size_changed.connect(_refresh_capacity)
	_sw.settings_changed.connect(_apply_character_setting)
	reset_reaction()
	_refresh_capacity()
	_apply_character_setting()


func _apply_character_setting() -> void:
	set_process(_sw.field_character_enabled)
	if not _sw.field_character_enabled:
		reset_reaction()
	update_layout()


func capture_rest_layout() -> void:
	_field = get_node_or_null(field_frame_path)
	_conveyor = get_node_or_null(conveyor_path)
	var field_anchor := get_parent() as Control
	if _field == null or _conveyor == null or field_anchor == null:
		return
	var field_rect := _field.get_rect()
	var field_top := _field.transform * Vector2(field_rect.get_center().x, field_rect.position.y + field_rect.size.y * 0.05)
	_rest_field_anchor_y = field_anchor.anchor_top
	_rest_field_offset_y = field_anchor.offset_top + field_top.y
	_rest_lane_bottom = -INF
	var lane_rect := _conveyor.get_rect()
	for point in [lane_rect.position, Vector2(lane_rect.end.x, lane_rect.position.y),
			lane_rect.end, Vector2(lane_rect.position.x, lane_rect.end.y)]:
		_rest_lane_bottom = maxf(_rest_lane_bottom, (_conveyor.global_transform * point).y)
	_layout_captured = true
	_refresh_capacity()


func _refresh_capacity() -> void:
	if _layout_captured:
		var field_y := get_viewport_rect().size.y * _rest_field_anchor_y + _rest_field_offset_y
		var available := field_y - _rest_lane_bottom - conveyor_clearance
		_has_room = available >= minimum_height * MAX_MOTION_HEIGHT
		_base_height = minf(preferred_height, maxf(0.0, available) / MAX_MOTION_HEIGHT)
	if is_node_ready():
		update_layout()


func show_reaction(tier_index: int, direction: Vector2 = Vector2.ZERO) -> void:
	if not _sw.field_character_enabled or tier_index < 0 or tier_index >= REACTIONS.size():
		return
	_set_expression(tier_index)
	_reaction_left = reaction_duration
	_spring_velocity = maxf(_spring_velocity - SPRING_IMPULSE, -SPRING_IMPULSE)
	if not direction.is_zero_approx():
		_sway_velocity = (_sway_velocity + direction.normalized() * SWAY_IMPULSE).limit_length(SWAY_IMPULSE)


func reset_reaction() -> void:
	_set_expression(DEFAULT_REACTION)
	_reaction_left = 0.0
	_spring_offset = 0.0
	_spring_velocity = 0.0
	_sway_offset = Vector2.ZERO
	_sway_velocity = Vector2.ZERO
	skew = 0.0
	_apply_animation_scale()


func _set_expression(tier_index: int) -> void:
	reaction_index = tier_index
	texture = REACTIONS[tier_index]
	_update_region()


func _update_region() -> void:
	var dimensions := texture.get_size()
	region_rect = Rect2(CONTENT_RECT.position * dimensions, CONTENT_RECT.size * dimensions)
	var drawn_size := get_rect().size
	offset = Vector2(-drawn_size.x * 0.5, -drawn_size.y)


func _preview_tick(delta: float) -> void:
	if _reaction_left > 0.0:
		_reaction_left = maxf(0.0, _reaction_left - delta)
		if _reaction_left == 0.0:
			_set_expression(DEFAULT_REACTION)
	if _sw.is_playing() or _sw.is_in_lead_in() or _sw.is_in_audio_tail():
		_beat_phase = _sw.get_beat_phase(_sw.get_raw_playback_position())
	else:
		_beat_phase = fposmod(_beat_phase + delta * IDLE_BPM / 60.0, 1.0)
	_advance_spring(delta)
	_advance_sway(delta)
	_apply_animation_scale()
	update_layout()


func _advance_spring(delta: float) -> void:
	var decay := exp(-SPRING_DECAY * delta)
	var angle := SPRING_FREQUENCY * delta
	var wave := (_spring_velocity + SPRING_DECAY * _spring_offset) / SPRING_FREQUENCY
	var displacement := _spring_offset * cos(angle) + wave * sin(angle)
	var velocity := SPRING_FREQUENCY * (wave * cos(angle) - _spring_offset * sin(angle))
	_spring_offset = decay * displacement
	_spring_velocity = decay * (velocity - SPRING_DECAY * displacement)
	if _spring_offset < -0.20:
		_spring_offset = -0.20
		_spring_velocity = maxf(0.0, _spring_velocity)
	elif _spring_offset > MAX_STRETCH - 1.0:
		_spring_offset = MAX_STRETCH - 1.0
		_spring_velocity = minf(0.0, _spring_velocity)


func _apply_animation_scale() -> void:
	var beat_pulse := pow((1.0 + cos(TAU * _beat_phase)) * 0.5, 2.0)
	var stretch := clampf(1.0 - BEAT_SQUASH * beat_pulse + _spring_offset, 0.78, MAX_STRETCH)
	_animation_scale = Vector2(1.0 / sqrt(stretch), stretch)


func _advance_sway(delta: float) -> void:
	var decay := exp(-SWAY_DECAY * delta)
	var angle := SWAY_FREQUENCY * delta
	var wave := (_sway_velocity + SWAY_DECAY * _sway_offset) / SWAY_FREQUENCY
	var displacement := _sway_offset * cos(angle) + wave * sin(angle)
	var velocity := SWAY_FREQUENCY * (wave * cos(angle) - _sway_offset * sin(angle))
	_sway_offset = decay * displacement
	_sway_velocity = decay * (velocity - SWAY_DECAY * displacement)
	if _sway_offset.length_squared() > 1.0:
		_sway_offset = _sway_offset.normalized()
		var outward := _sway_velocity.dot(_sway_offset)
		if outward > 0.0:
			_sway_velocity -= _sway_offset * outward


func update_layout() -> void:
	if not _layout_captured or _field == null or texture == null:
		hide()
		return
	var parent_canvas := get_parent() as CanvasItem
	var canvas_to_parent := parent_canvas.get_global_transform_with_canvas().affine_inverse()
	var field_transform := canvas_to_parent * _field.get_global_transform_with_canvas()
	var field_rect := _field.get_rect()
	var anchor := field_transform * Vector2(field_rect.get_center().x, field_rect.position.y + field_rect.size.y * 0.05)

	scale = _animation_scale * _base_height / region_rect.size.y
	position = anchor + _sway_offset * SWAY_TRAVEL * _base_height
	skew = _sway_offset.x * SWAY_LEAN
	visible = _sw.field_character_enabled and _has_room
