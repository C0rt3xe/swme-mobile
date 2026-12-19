extends Control

@export var camera_bob_path: NodePath
@onready var _camera_bob = get_node_or_null(camera_bob_path)

var intro_offset: Vector2 = Vector2.ZERO


func _preview_tick(_delta: float) -> void:
	if _camera_bob == null:
		position = intro_offset
		return

	position = -_camera_bob.current_offset + intro_offset
	rotation = -_camera_bob.current_rotation
	scale = Vector2.ONE * _camera_bob.current_zoom_scale
