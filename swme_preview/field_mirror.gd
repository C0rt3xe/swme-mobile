extends Node2D

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)

@export var spawn_point_path: NodePath
@export var target_zone_path: NodePath
@export var palc_path: NodePath
@export var beat_indicator_path: NodePath  ## Sprite2D с tocha.gd (пульс под бит)

@export var transition_time: float = 0.45
@export_range(0.1, 0.5, 0.01) var indicator_fade_fraction: float = 0.35

@export var spawn_edge_margin: float = 80.0

@export var reverse_swoosh_count: int = 6
@export var reverse_swoosh_scale: float = 0.5
@export var reverse_swoosh_stagger: float = 0.05
@export var reverse_swoosh_spread_y: float = 50.0
@export var reverse_swoosh_fly_time: float = 0.35

const NoteVisuals := preload("res://swme_preview/note.gd")

@onready var _spawn_point: Node2D = get_node(spawn_point_path)
@onready var _target_zone: Node2D = get_node(target_zone_path)
@onready var _palc: Sprite2D = get_node(palc_path)
@onready var _beat_indicator = get_node_or_null(beat_indicator_path)

var _mirrored: bool = false

var _spawn_original_x: float
var _target_original_x: float
var _palc_original_x: float
var _indicator_original_x: float

var _tween: Tween
var _indicator_tween: Tween


func _ready() -> void:
	_align_target_zone_to_indicator()

	_target_original_x = _target_zone.position.x
	_palc_original_x = _palc.position.x
	if _beat_indicator:
		_indicator_original_x = _beat_indicator.position.x

	get_viewport().size_changed.connect(_update_spawn_edge_position)
	_update_spawn_edge_position()


func _align_target_zone_to_indicator() -> void:
	if _beat_indicator == null or not (_beat_indicator is Sprite2D):
		return
	var sprite: Sprite2D = _beat_indicator
	if sprite.texture == null:
		return

	var center_local: Vector2 = sprite.offset
	if not sprite.centered:
		center_local += sprite.texture.get_size() * 0.5
	_target_zone.position = to_local(sprite.global_transform * center_local)

	var shape_node: CollisionShape2D = _target_zone.get_node_or_null("CollisionShape2D")
	if shape_node == null or not (shape_node.shape is RectangleShape2D):
		return
	var rect: RectangleShape2D = (shape_node.shape as RectangleShape2D).duplicate()
	var indicator_scale: Vector2 = sprite.global_scale / global_scale
	rect.size = sprite.texture.get_size() * indicator_scale.abs()
	shape_node.shape = rect
	shape_node.position = Vector2.ZERO


func _update_spawn_edge_position() -> void:
	if not is_inside_tree():
		return
	var vw: float = get_viewport_rect().size.x
	_spawn_original_x = vw + spawn_edge_margin
	_spawn_point.position.x = _mirror(_spawn_original_x, vw)


func set_mirrored(value: bool) -> void:
	if value == _mirrored:
		return
	_mirrored = value

	var vw: float = get_viewport_rect().size.x

	_spawn_point.position.x = _mirror(_spawn_original_x, vw)
	_target_zone.position.x = _mirror(_target_original_x, vw)

	if _tween:
		_tween.kill()
	_tween = _sw.animate(self)
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_palc, "position:x", _mirror(_palc_original_x, vw), transition_time)

	_palc.flip_h = _mirrored

	if _beat_indicator:
		_animate_beat_indicator(vw)

	_mirror_active_notes(vw)
	_spawn_direction_swoosh()


func _spawn_direction_swoosh() -> void:
	var direction_type: String = "RIGHT" if _mirrored else "LEFT"
	var texture: Texture2D = NoteVisuals.TEXTURES[direction_type]
	var rotation_deg: float = NoteVisuals.ROTATIONS[direction_type]
	var from_x: float = _spawn_point.position.x
	var to_x: float = _target_zone.position.x
	var lane_y: float = _target_zone.position.y

	for i in reverse_swoosh_count:
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.rotation_degrees = rotation_deg
		sprite.scale = Vector2.ONE * reverse_swoosh_scale
		sprite.modulate.a = 0.0
		sprite.z_as_relative = false
		sprite.z_index = 25
		sprite.position = Vector2(from_x, lane_y + randf_range(-reverse_swoosh_spread_y, reverse_swoosh_spread_y))
		add_child(sprite)

		var tw := _sw.animate(self)
		tw.tween_interval(i * reverse_swoosh_stagger)
		tw.set_parallel(true)
		tw.tween_property(sprite, "position:x", to_x, reverse_swoosh_fly_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(sprite, "modulate:a", 0.9, reverse_swoosh_fly_time * 0.25)
		tw.tween_property(sprite, "modulate:a", 0.0, reverse_swoosh_fly_time * 0.35) \
			.set_delay(reverse_swoosh_fly_time * 0.65)
		tw.chain().tween_callback(sprite.queue_free)


func _mirror_active_notes(viewport_width: float) -> void:
	for note in _sw.live_notes():
		note.mirror_x(viewport_width)


func _mirror(original_x: float, viewport_width: float) -> float:
	return original_x if not _mirrored else viewport_width - original_x


func _animate_beat_indicator(viewport_width: float) -> void:
	var target_x: float = _mirror(_indicator_original_x, viewport_width)
	var fade_time: float = transition_time * indicator_fade_fraction

	if _indicator_tween:
		_indicator_tween.kill()

	_beat_indicator.suppress_pulse = true
	_beat_indicator.flip_h = _mirrored

	_indicator_tween = _sw.animate(self)
	_indicator_tween.tween_property(_beat_indicator, "modulate:a", 0.0, fade_time)
	_indicator_tween.tween_callback(func(): _beat_indicator.position.x = target_x)
	_indicator_tween.tween_property(_beat_indicator, "modulate:a", 1.0, fade_time)
	_indicator_tween.tween_callback(func(): _beat_indicator.suppress_pulse = false)
