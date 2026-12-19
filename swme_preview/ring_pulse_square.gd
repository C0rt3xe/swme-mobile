extends Node2D

@export var square_size: Vector2 = Vector2(100.0, 100.0)
@export var line_width: float = 12.0
@export var glow_color: Color = Color(0.4, 1.0, 1.0) # неоновый циан, как след свайпа

func _draw() -> void:
	var rect := Rect2(-square_size / 2.0, square_size)
	draw_rect(rect, Color(glow_color.r, glow_color.g, glow_color.b, 0.25), false, line_width * 3.0)
	draw_rect(rect, Color(glow_color.r, glow_color.g, glow_color.b, 0.5), false, line_width * 1.8)
	draw_rect(rect, Color.WHITE, false, line_width * 0.6)
