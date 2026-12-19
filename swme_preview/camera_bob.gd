extends Camera2D

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

@export var bob_amplitude_px: float = 14.0   ## амплитуда покачивания по X, px
@export var bob_rotation_deg: float = 2.5    ## амплитуда наклона, градусы
@export var bob_zoom_amount: float = 0.05    ## доп. "пульс" зумом на бите, 0 = выкл
@export var bob_pulse_sharpness: float = 3.0 ## резкость пульса (как beat_pulse у фона)

@export var blend_time: float = 0.25

@export var push_distance_px: float = 34.0  ## сдвиг на ноту UP/DOWN, px
@export var push_side_distance_px: float = 22.0 ## сдвиг вбок на ноту LEFT/RIGHT, px
@export var push_tilt_deg: float = 3.0      ## наклон на ноту LEFT/RIGHT, градусы

@export var push_attack_time: float = 0.12  ## за сколько доезжает до пика
@export var push_hold_time: float = 0.1     ## сколько держится на пике
@export var push_release_time: float = 0.75 ## за сколько стекает обратно в ноль

@export var push_follow_paths: Array[NodePath] = []

@export var push_tilt_path: NodePath
@export var push_tilt_pivot_path: NodePath

var _active: bool = false
var _blend: float = 0.0  # 0 = боб полностью выключен, 1 = полностью включён

var _push_enabled: bool = false
var _push_offset: Vector2 = Vector2.ZERO
var _push_rotation: float = 0.0
var _push_target_offset: Vector2 = Vector2.ZERO
var _push_target_rotation: float = 0.0
var _push_hold_until_ms: int = 0

var _push_followers: Array = []

var _push_tilt_node: Node2D = null
var _push_tilt_pivot: Node2D = null
var _push_tilt_prev_offset: Vector2 = Vector2.ZERO
var _push_tilt_prev_rotation: float = 0.0

var current_offset: Vector2 = Vector2.ZERO
var current_rotation: float = 0.0
var current_zoom_scale: float = 1.0

var shake_offset: Vector2 = Vector2.ZERO
var shake_rotation: float = 0.0


func _ready() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	position = Vector2.ZERO
	make_current()

	for path in push_follow_paths:
		var node := get_node_or_null(path)
		if node != null and (node is Node2D or node is Control):
			if node is Control:
				node.pivot_offset = node.size / 2.0
			_push_followers.append({
				"node": node,
				"prev_offset": Vector2.ZERO,
				"prev_rotation": 0.0,
			})

	_push_tilt_node = get_node_or_null(push_tilt_path) as Node2D
	_push_tilt_pivot = get_node_or_null(push_tilt_pivot_path) as Node2D


func set_active(value: bool) -> void:
	_active = value


func set_push_enabled(value: bool) -> void:
	_push_enabled = value


func push(direction: Vector2, strength: float = 1.0) -> void:
	if not _push_enabled or direction == Vector2.ZERO:
		return

	if is_zero_approx(direction.x):
		_push_target_offset = Vector2(0.0, -signf(direction.y) * push_distance_px * strength)
		_push_target_rotation = 0.0
	else:
		var side: float = signf(direction.x)
		_push_target_offset = Vector2(-side * push_side_distance_px * strength, 0.0)
		_push_target_rotation = deg_to_rad(-side * push_tilt_deg * strength)

	_push_hold_until_ms = _sw.ticks() + int((push_attack_time + push_hold_time) * 1000.0)


func _preview_tick(delta: float) -> void:
	var target_blend: float = 1.0 if _active else 0.0
	_blend = move_toward(_blend, target_blend, delta / max(blend_time, 0.001))

	if _sw.ticks() >= _push_hold_until_ms:
		_push_target_offset = Vector2.ZERO
		_push_target_rotation = 0.0

	var reaching_peak: bool = _push_target_offset != Vector2.ZERO or not is_zero_approx(_push_target_rotation)
	var push_time: float = push_attack_time if reaching_peak else push_release_time
	var push_weight: float = 1.0 - exp(-delta * 4.0 / max(push_time, 0.01))
	_push_offset = _push_offset.lerp(_push_target_offset, push_weight)
	_push_rotation = lerpf(_push_rotation, _push_target_rotation, push_weight)
	if not reaching_peak:
		if _push_offset.length() < 0.2:
			_push_offset = Vector2.ZERO
		if absf(_push_rotation) < 0.0002:
			_push_rotation = 0.0

	if _blend <= 0.0 or not _sw.is_playing():
		current_offset = Vector2.ZERO
		current_rotation = 0.0
		current_zoom_scale = 1.0
	else:
		var t: float = _sw.get_raw_playback_position()

		var phase: float = _sw.get_beat_phase(t)
		var pulse: float = pow(1.0 - phase, bob_pulse_sharpness)

		var sway: float = sin(PI * _sw.get_beat_count_at(t))

		current_offset = Vector2(sway * bob_amplitude_px * _blend, 0.0)
		current_rotation = deg_to_rad(sway * bob_rotation_deg * _blend)
		current_zoom_scale = 1.0 + pulse * bob_zoom_amount * _blend

	current_offset += _push_offset
	current_rotation += _push_rotation

	offset = current_offset + shake_offset
	rotation = current_rotation + shake_rotation
	zoom = Vector2.ONE * current_zoom_scale

	for follower in _push_followers:
		var node = follower["node"]
		if not is_instance_valid(node):
			continue
		var want_offset: Vector2 = -_push_offset
		var want_rotation: float = -_push_rotation
		node.position += want_offset - follower["prev_offset"]
		node.rotation += want_rotation - follower["prev_rotation"]
		follower["prev_offset"] = want_offset
		follower["prev_rotation"] = want_rotation

	_apply_conveyor_tilt()


func _apply_conveyor_tilt() -> void:
	if not is_instance_valid(_push_tilt_node):
		return

	var angle: float = -_push_rotation
	var pivot := Vector2(get_viewport_rect().size.x * 0.5, 0.0)
	if is_instance_valid(_push_tilt_pivot):
		pivot.y = _push_tilt_pivot.position.y
	var tilt_offset: Vector2 = pivot - pivot.rotated(angle)

	_push_tilt_node.position += tilt_offset - _push_tilt_prev_offset
	_push_tilt_node.rotation += angle - _push_tilt_prev_rotation
	_push_tilt_prev_offset = tilt_offset
	_push_tilt_prev_rotation = angle
