extends Sprite2D

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

@export_group("Tilt Settings")
@export var max_tilt: float = 0.8 # Угол наклона от пальца
@export var tilt_speed: float = 5.0 # Скорость наклона, пока палец зажат
@export var release_speed: float = 2.2 # Мягкий, вальяжный возврат в центр после отпускания
@export var invert_tilt: bool = true # Эффект продавливания

@export_group("Axis Tweaks")
@export var invert_x: bool = false
@export var invert_y: bool = false

@export_group("Kick Settings")
@export var kick_decay_speed: float = 4.0 # Чем меньше — тем дольше толчок "стекает" обратно
@export var kick_hold_time: float = 0.12  # Сколько секунд держится почти на пике перед спадом

var target_tilt: Vector2 = Vector2.ZERO
var current_tilt: Vector2 = Vector2.ZERO
var kick_velocity: Vector2 = Vector2.ZERO # Отдельный импульс от попадания — не зависит от пальца
var _kick_target: Vector2 = Vector2.ZERO
var _kick_hold_until_ms: int = 0
var _is_pressed: bool = false


func _preview_tick(delta: float) -> void:
	var current_speed: float = tilt_speed if _is_pressed else release_speed
	current_tilt = current_tilt.lerp(target_tilt, current_speed * delta)

	if _sw.ticks() < _kick_hold_until_ms:
		kick_velocity = kick_velocity.lerp(_kick_target, 30.0 * delta) # долетает до пика почти мгновенно
	else:
		kick_velocity = kick_velocity.lerp(Vector2.ZERO, kick_decay_speed * delta)

	if material != null:
		var combined_tilt: Vector2 = current_tilt + kick_velocity
		material.set_shader_parameter("tilt", combined_tilt)


func _unused_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventMouseButton:
		var is_touch_down: bool = event.pressed if event is InputEventScreenTouch else (event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed())

		if is_touch_down:
			var local_pos := to_local(event.position)
			if get_rect().has_point(local_pos):
				_is_pressed = true
				_update_tilt(local_pos)
		else:
			_stop_tilt()
	elif event is InputEventScreenDrag or event is InputEventMouseMotion:
		if _is_pressed:
			var local_pos := to_local(event.position)
			_update_tilt(local_pos)


func _update_tilt(local_pos: Vector2) -> void:
	var rect := get_rect()
	_apply_tilt_offset(local_pos / (rect.size / 2.0))


func _apply_tilt_offset(offset: Vector2) -> void:
	var center_offset := offset

	if center_offset.length() > 1.0:
		center_offset = center_offset.limit_length(1.0)

	if invert_tilt:
		center_offset = -center_offset
	if invert_x:
		center_offset.x = -center_offset.x
	if invert_y:
		center_offset.y = -center_offset.y

	target_tilt = center_offset * max_tilt


func _stop_tilt() -> void:
	_is_pressed = false
	target_tilt = Vector2.ZERO


func tilt_from_offset(offset: Vector2) -> void:
	_is_pressed = true
	_apply_tilt_offset(offset)


func release_tilt() -> void:
	_stop_tilt()


func kick(direction: Vector2, strength: float = 1.0) -> void:
	_kick_target = direction.normalized() * max_tilt * strength
	_kick_hold_until_ms = _sw.ticks() + int(kick_hold_time * 1000.0)
