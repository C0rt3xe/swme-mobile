extends Control

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)


signal gesture_detected(direction: String, stroke_id: int)
signal manual_stroke_ended(stroke_id: int)

@export var min_swipe_distance: float = 60.0

@export var same_direction_cooldown: float = 0.08

@export var trail_color: Color = Color(0.0, 1.0, 1.0) # неоновый циан
@export var trail_width: float = 66.0

@export var trail_max_age: float = 0.28

@export var burnout_time: float = 0.35

@export var fade_in_time: float = 0.12

const MOUSE_TOUCH_INDEX := -1

class _TouchTrail:
	var trail_glow: Line2D
	var trail_core: Line2D
	var sparkles: CPUParticles2D
	var points: Array = []
	var segment_start: Vector2 = Vector2.ZERO
	var is_dragging: bool = false
	var burnout_tween: Tween
	var fade_in_tween: Tween  # отвечает за плавное появление при касании
	var last_direction: String = ""     # направление последнего ЗАСЧИТАННОГО жеста
	var last_gesture_at: float = -1000.0  # его время (сек, Time.get_ticks_msec)
	var stroke_id: int = 0              # номер текущего касания (см. signal gesture_detected)
	var manual: bool = false

var _touches: Dictionary = {}

var _stroke_counter: int = 0
var _controller_cursors: Dictionary = {}

class _ControllerCursor extends Node2D:
	var color := Color.WHITE
	func _draw() -> void:
		draw_circle(Vector2.ZERO, 31.0, Color(color, 0.12))
		draw_arc(Vector2.ZERO, 22.0, 0, TAU, 40, Color(color, 0.65), 2.0, true)
		draw_circle(Vector2.ZERO, 13.0, color)


class _ReleaseWatcher extends Node:
	var area: Control
	func _unused_input(event: InputEvent) -> void:
		var index: int
		if event is InputEventScreenTouch and not event.pressed:
			index = event.index
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
				and not event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
			index = MOUSE_TOUCH_INDEX
		else:
			return
		var touch = area._touches.get(index)
		if touch != null and touch.manual and touch.is_dragging:
			area._release_manual_stroke.call_deferred(index, touch.stroke_id)
	func _notification(what: int) -> void:
		if is_instance_valid(area) and what in [NOTIFICATION_APPLICATION_FOCUS_OUT,
				NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
			area._cancel_manual_strokes()


func _ready() -> void:
	add_to_group("controller_gesture")
	var watcher := _ReleaseWatcher.new()
	watcher.area = self
	watcher.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(watcher)


func get_manual_stroke_ids() -> Array[int]:
	var ids: Array[int] = []
	for touch: _TouchTrail in _touches.values():
		if touch.manual and touch.is_dragging:
			ids.append(touch.stroke_id)
	return ids


func _release_manual_stroke(index: int, stroke_id: int) -> void:
	var touch: _TouchTrail = _touches.get(index)
	if touch != null and touch.manual and touch.stroke_id == stroke_id:
		_stop_dragging(index)


func _cancel_manual_strokes() -> void:
	for index in _touches.keys():
		if _touches[index].manual:
			_stop_dragging(index)


func controller_swipe(_stick: int, direction: Vector2) -> void:
	if direction.is_zero_approx():
		return
	_stroke_counter += 1
	gesture_detected.emit(_direction_from_vector(direction), _stroke_counter)


func controller_motion(stick: int, value: Vector2) -> void:
	var index := -2000 - stick
	var center := size * 0.5
	var deflection := value.limit_length() if value.length() > 0.12 else Vector2.ZERO
	if deflection == Vector2.ZERO:
		if _controller_cursors.has(stick):
			_controller_cursors[stick].hide()
		var released: _TouchTrail = _touches.get(index)
		if released != null and released.is_dragging:
			_stop_dragging(index)
		return
	var point := center + deflection * size * 0.42
	if not _controller_cursors.has(stick):
		var cursor := _ControllerCursor.new()
		cursor.color = trail_color
		cursor.z_index = 12
		add_child(cursor)
		_controller_cursors[stick] = cursor
	var cursor: Node2D = _controller_cursors[stick]
	if not _touches.has(index) or not _touches[index].is_dragging:
		_start_dragging(index, center)
		cursor.position = center
	var touch: _TouchTrail = _touches[index]
	var moving := cursor.position.distance_to(point) > 1.0
	cursor.position = point
	cursor.show()
	_add_point(index, point)
	touch.sparkles.emitting = moving
	if touch.fade_in_tween:
		touch.fade_in_tween.kill()
	touch.trail_glow.modulate.a = 1.0
	touch.trail_core.modulate.a = 1.0
	_refresh_trail(touch)


func controller_clear_visuals() -> void:
	for stick: int in _controller_cursors:
		_controller_cursors[stick].queue_free()
		_stop_dragging(-2000 - stick)
	_controller_cursors.clear()


func _make_trail_line(width: float, color: Color, alpha: float) -> Line2D:
	var line := Line2D.new()
	line.width = width
	line.default_color = Color(color.r, color.g, color.b, alpha)
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_NONE  # старый тонкий конец — и так острый
	line.end_cap_mode = Line2D.LINE_CAP_ROUND   # "голова" следа — закруглена, без обрубленного края
	line.z_index = 10

	var gradient := Gradient.new()
	gradient.set_color(0, Color(color.r, color.g, color.b, 0.0))
	gradient.set_color(1, Color(color.r, color.g, color.b, alpha))
	line.gradient = gradient

	var width_curve := Curve.new()
	width_curve.add_point(Vector2(0.0, 0.1))
	width_curve.add_point(Vector2(1.0, 1.0))
	line.width_curve = width_curve

	add_child(line)
	return line


func _make_sparkles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.amount = 40
	p.lifetime = 0.45
	p.local_coords = false # уже вылетевшие искры не дёргаются, если эмиттер двигается
	p.direction = Vector2.UP
	p.spread = 180.0
	p.gravity = Vector2(0, 250)
	p.initial_velocity_min = 25.0
	p.initial_velocity_max = 100.0
	p.scale_amount_min = 1.8
	p.scale_amount_max = 3.6
	p.z_index = 11

	var ramp := Gradient.new()
	ramp.set_color(0, Color(trail_color.r, trail_color.g, trail_color.b, 1.0))
	ramp.set_color(1, Color(trail_color.r, trail_color.g, trail_color.b, 0.0))
	p.color_ramp = ramp

	add_child(p)
	return p


func _unused_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			_start_dragging(e.index, e.position, true)
		else:
			var touch: _TouchTrail = _touches.get(e.index)
			if touch and touch.is_dragging and not e.canceled:
				_check_segment(e.index, e.position) # финальный кусочек движения перед отпусканием
			_stop_dragging(e.index)

	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if _touches.has(e.index):
			_add_point(e.index, e.position)
			_check_segment(e.index, e.position)

	elif event is InputEventMouseButton:
		var e := event as InputEventMouseButton
		if e.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if e.button_index != MOUSE_BUTTON_LEFT:
			return # чтобы правая кнопка/колёсико не запускали жест
		if e.pressed:
			_start_dragging(MOUSE_TOUCH_INDEX, e.position, true)
		else:
			var touch: _TouchTrail = _touches.get(MOUSE_TOUCH_INDEX)
			if touch and touch.is_dragging:
				_check_segment(MOUSE_TOUCH_INDEX, e.position)
			_stop_dragging(MOUSE_TOUCH_INDEX)

	elif event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _touches.has(MOUSE_TOUCH_INDEX):
			_add_point(MOUSE_TOUCH_INDEX, event.position)
			_check_segment(MOUSE_TOUCH_INDEX, event.position)


func external_touch_down(index: int, pos: Vector2) -> void:
	_start_dragging(index, pos)


func external_touch_move(index: int, pos: Vector2) -> void:
	if not _touches.has(index):
		return
	_add_point(index, pos)
	_check_segment(index, pos)


func external_touch_up(index: int, pos: Vector2) -> void:
	var touch: _TouchTrail = _touches.get(index)
	if touch and touch.is_dragging:
		_check_segment(index, pos)
	_stop_dragging(index)


func _check_segment(index: int, pos: Vector2) -> void:
	var touch: _TouchTrail = _touches.get(index)
	if touch == null or not touch.is_dragging:
		return

	var delta: Vector2 = pos - touch.segment_start
	if delta.length() < min_swipe_distance:
		return

	var direction: String = _direction_from_vector(delta)

	var now: float = _sw.ticks() / 1000.0
	if direction == touch.last_direction and now - touch.last_gesture_at < same_direction_cooldown:
		touch.segment_start = pos
		return

	gesture_detected.emit(direction, touch.stroke_id)
	touch.last_direction = direction
	touch.last_gesture_at = now

	touch.segment_start = pos


func _start_dragging(index: int, pos: Vector2, manual: bool = false) -> void:
	var touch: _TouchTrail = _touches.get(index)
	if touch != null and touch.is_dragging:
		_stop_dragging(index)

	if touch == null:
		touch = _TouchTrail.new()
		touch.trail_glow = _make_trail_line(trail_width * 2.2, trail_color, 0.35)
		touch.trail_core = _make_trail_line(trail_width, trail_color.lightened(0.5), 0.9)
		touch.sparkles = _make_sparkles()
		_touches[index] = touch
	else:
		if touch.burnout_tween:
			touch.burnout_tween.kill()
		if touch.fade_in_tween:
			touch.fade_in_tween.kill()

	touch.segment_start = pos
	touch.is_dragging = true
	touch.manual = manual
	touch.last_direction = ""
	touch.last_gesture_at = -1000.0
	_stroke_counter += 1
	touch.stroke_id = _stroke_counter

	touch.trail_glow.modulate.a = 0.0
	touch.trail_core.modulate.a = 0.0
	touch.fade_in_tween = _sw.animate(self)
	touch.fade_in_tween.set_trans(Tween.TRANS_SINE)
	touch.fade_in_tween.set_ease(Tween.EASE_OUT)
	touch.fade_in_tween.set_parallel(true)
	touch.fade_in_tween.tween_property(touch.trail_glow, "modulate:a", 1.0, fade_in_time)
	touch.fade_in_tween.tween_property(touch.trail_core, "modulate:a", 1.0, fade_in_time)

	touch.points.clear()
	_add_point(index, pos)
	touch.sparkles.emitting = true


func _add_point(index: int, pos: Vector2) -> void:
	var touch: _TouchTrail = _touches.get(index)
	if touch == null:
		return

	if touch.points.size() > 0 and pos.distance_to(touch.points[-1]["pos"]) < 4.0:
		touch.sparkles.position = pos
		return

	touch.points.append({"pos": pos, "t": _sw.ticks() / 1000.0})
	touch.sparkles.position = pos


func _stop_dragging(index: int) -> void:
	var touch: _TouchTrail = _touches.get(index)
	if touch == null or not touch.is_dragging:
		return

	if touch.fade_in_tween:
		touch.fade_in_tween.kill()

	touch.is_dragging = false
	if touch.manual:
		manual_stroke_ended.emit(touch.stroke_id)
	touch.sparkles.emitting = false

	touch.burnout_tween = _sw.animate(self)
	touch.burnout_tween.set_trans(Tween.TRANS_EXPO)
	touch.burnout_tween.set_ease(Tween.EASE_OUT)
	touch.burnout_tween.set_parallel(true)
	touch.burnout_tween.tween_property(touch.trail_glow, "modulate:a", 0.0, burnout_time)
	touch.burnout_tween.tween_property(touch.trail_core, "modulate:a", 0.0, burnout_time)
	touch.burnout_tween.chain().tween_callback(func():
		_touches.erase(index)
		if is_instance_valid(touch.trail_glow):
			touch.trail_glow.queue_free()
		if is_instance_valid(touch.trail_core):
			touch.trail_core.queue_free()
		if is_instance_valid(touch.sparkles):
			touch.sparkles.queue_free()
	)


func _preview_tick(_delta: float) -> void:
	var now: float = _sw.ticks() / 1000.0

	for index in _touches.keys():
		var touch: _TouchTrail = _touches[index]
		if not touch.is_dragging:
			continue # во время угасания форму не трогаем — её анимирует tween выше
		if touch.points.is_empty():
			continue

		while touch.points.size() > 0 and now - touch.points[0]["t"] > trail_max_age:
			touch.points.pop_front()

		_refresh_trail(touch)


func _refresh_trail(touch: _TouchTrail) -> void:
	touch.trail_glow.clear_points()
	touch.trail_core.clear_points()
	for point in touch.points:
		touch.trail_glow.add_point(point["pos"])
		touch.trail_core.add_point(point["pos"])


func _direction_from_vector(delta: Vector2) -> String:
	var angle_deg: float = rad_to_deg(delta.angle())

	if angle_deg < 0:
		angle_deg += 360.0

	if angle_deg >= 337.5 or angle_deg < 22.5:
		return "RIGHT"
	elif angle_deg < 67.5:
		return "DOWN_RIGHT"
	elif angle_deg < 112.5:
		return "DOWN"
	elif angle_deg < 157.5:
		return "DOWN_LEFT"
	elif angle_deg < 202.5:
		return "LEFT"
	elif angle_deg < 247.5:
		return "UP_LEFT"
	elif angle_deg < 292.5:
		return "UP"
	else:
		return "UP_RIGHT"
