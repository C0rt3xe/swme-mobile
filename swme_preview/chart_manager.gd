extends Node

@onready var _sw: SWMEPreviewState = SWMEPreviewState.find_for(self)



@export var chart_path: String = "res://swme_preview/charts/заглушка/song1"
@export var note_scene: PackedScene

signal hud_landing_started

@export var spawn_point_path: NodePath
@export var target_zone_path: NodePath
@export var note_container_path: NodePath
@export var music_player_path: NodePath
@export var gesture_area_path: NodePath
@export var score_label_path: NodePath
@export var combo_label_path: NodePath
@export var judgment_label_path: NodePath  ## Label для всплывающей надписи "ИДЕАЛЬНО!" и т.д.
@export var mascot_path: NodePath  ## Игнат над полем ввода.
@export var tilt_card_path: NodePath       ## Sprite2D с твоим скриптом наклона карточки
@export var camera_bob_path: NodePath      ## Camera2D со скриптом camera_bob.gd — управляется ивентами чарта
@export var field_mirror_path: NodePath    ## Conveyor со скриптом field_mirror.gd — управляется ивентами чарта
@export var fx_controller_path: NodePath   ## FxLayer со скриптом fx_controller.gd — триггеры-эффекты чарта (шейдеры/тряска/вспышка/цвет фона)

@export_group("Кастомный фон карты")
@export var background_shader_rect_path: NodePath
@export var background_scale_container_path: NodePath
@export var background_dim: float = 0.55

@export_group("Диско (ивент DISCO)")
const DISCO_NOTE_COLORS := {
	"UP": Color("e33f2f"),           # красная
	"UP_RIGHT": Color("ff8839"),     # оранжевая
	"RIGHT": Color("ffc427"),        # жёлтая
	"DOWN_RIGHT": Color("59c6fe"),   # голубая
	"DOWN": Color("4673e2"),         # синяя
	"DOWN_LEFT": Color("a945cd"),    # сиреневая
	"LEFT": Color("74ed69"),         # зелёная
	"UP_LEFT": Color("e94c7a"),      # розовая
	"REVERSE": Color("e44231"),
	"REVERSE_BACK": Color("76ee6d"),
}
@export var disco_color_fade: float = 0.1
@export_range(0.0, 1.0) var disco_flash_alpha: float = 0.32
@export_range(0.0, 1.0) var disco_photo_tint: float = 0.55
@export var disco_release_time: float = 0.8

@export_group("Прогрев шейдеров при старте")
@export var boot_warmup_cover_path: NodePath
@export var boot_warmup_time: float = 0.5
@export var boot_warmup_fade_time: float = 0.2
@export var boot_warmup_flash_time: float = 0.12

@export_group("Приземление HUD после вспышки")
@export var hud_drop_height: float = 400.0 ## насколько выше/левее/правее экрана прячутся элементы перед приземлением
@export var hud_drop_time: float = 0.9 ## длительность посадки
@export var hud_drop_stagger: float = 0.1
@export var song_start_delay_after_landing: float = 1.0 ## пауза ПОСЛЕ приземления, перед стартом музыки

@export var debug_error_label_path: NodePath

@export var perfect_count_label_path: NodePath  ## счётчик "ИДЕАЛЬНО!"
@export var great_count_label_path: NodePath    ## счётчик "ОТЛИЧНО!"
@export var good_count_label_path: NodePath     ## счётчик "ХОРОШО"
@export var ok_count_label_path: NodePath       ## счётчик "НОРМ"
@export var miss_count_label_path: NodePath     ## счётчик "МИМО" (плохо)

@export_group("Тайминги попаданий (в миллисекундах)")
@export var perfect_window_ms: float = 50.0
@export var great_window_ms: float = 90.0
@export var good_window_ms: float = 140.0
@export var ok_window_ms: float = 220.0

@export_group("Защита от паразитного второго жеста")
@export var same_stroke_hit_lock: float = 0.08

@export var same_direction_hit_lock: float = 0.08

@export_group("Визуал слабого попадания")
@export var ok_tier_falls_down: bool = true

@export_group("Вибрация при попадании (только Android/iOS — в редакторе не почувствовать)")
@export var perfect_vibrate_ms: int = 60
@export var great_vibrate_ms: int = 40

@export_group("Пульс рамки поля на отличном/идеальном попадании")
@export var ring_pulse_scale_multiplier: float = 1.12 ## во сколько раз контур увеличивается к концу анимации
@export var ring_pulse_time: float = 0.4 ## сколько длится рост + угасание
@export var ring_pulse_start_alpha: float = 0.9 ## прозрачность контура в момент появления
@export var ring_pulse_frame_path: NodePath

@export_group("Пульс квадрата-индикатора бита на отличном/идеальном попадании")
@export var ring_pulse_beat_frame_path: NodePath
@export var ring_pulse_beat_scale_multiplier: float = 1.15
@export var ring_pulse_beat_time: float = 0.35
@export var ring_pulse_beat_start_alpha: float = 1.0
@export var ring_pulse_beat_line_width: float = 12.0 ## толщина ЯДРА контура (гало вокруг него ещё шире, см. ring_pulse_square.gd), px

@export_group("Двойные стрелки (ноты с одинаковым time)")
@export var double_note_spacing: float = 150.0

@export_group("Автоплей (_sw.autoplay_enabled)")
@export var autoplay_swipe_lead: float = 0.10
@export var autoplay_swipe_time: float = 0.13
@export var autoplay_swipe_length: float = 430.0

@export_range(0.0, 0.6) var autoplay_swipe_variation: float = 0.22
@export var autoplay_swipe_angle_jitter_deg: float = 7.0
@export_range(0.0, 0.25) var autoplay_swipe_curve: float = 0.07
@export var autoplay_swipe_wobble: float = 5.0
@export var autoplay_swipe_center_jitter: float = 70.0

@export_group("Отладка")
@export var show_timing_debug: bool = false

@export_group("Индикатор точности (шкала tocnost / указатель ukazatel)")
@export var accuracy_bar_path: NodePath
@export var accuracy_indicator_path: NodePath
@export var accuracy_percent_label_path: NodePath

@export var accuracy_indicator_move_time: float = 0.12
@export var accuracy_shadow_hold_time: float = 5.0
@export var accuracy_shadow_fade_time: float = 1.0
@export var accuracy_shadow_alpha: float = 0.35

@export_range(0.01, 1.0, 0.01) var accuracy_indicator_reactivity: float = 0.2

const MISS_COLOR := Color(1.0, 0.2, 0.3)
const COMBO_BREAK_COLOR := Color(1.0, 0.2, 0.3) # красный, когда комбо сбивается

var JUDGMENTS: Array = []

@export var judgment_slide_distance: float = 50.0 ## на сколько px уезжает вверх
@export var judgment_hold_time: float = 0.25       ## сколько держится на месте перед угасанием
@export var judgment_fade_time: float = 0.25       ## сколько длится само угасание
@export var event_text_pop_time: float = 0.18

@export var score_count_time: float = 0.18 ## сколько длится "перебегание" цифр к новому значению

@export var combo_pump_time_in: float = 0.06   ## как быстро увеличивается при росте
@export var combo_pump_time_out: float = 0.14  ## как быстро возвращается к размеру
@export var combo_pump_scale: float = 1.3      ## во сколько раз "пухнет" при росте
@export var combo_break_time: float = 0.22     ## сколько длится обнуление при сбросе
@export var combo_recolor_time: float = 0.18   ## сколько длится возврат из красного в белый

@export var hud_hide_fade_time: float = 0.6

@export var restart_rollback_time: float = 0.5    ## за сколько цифры доезжают до нуля / 100%
@export var restart_counter_stagger: float = 0.07 ## сдвиг между хлопками соседних счётчиков

var notes_data: Array = []

var _spawn_queue: Array = []
var next_note_index: int = 0 # индекс в _spawn_queue

const NOTE_SPEED_MIN := 0.25
const NOTE_SPEED_MAX := 4.0
const NOTE_MOTION := preload("res://swme_preview/note_motion.gd")
var _tutorial: Node = null

const GESTURE_ALIAS := {
	"REVERSE": "RIGHT",
	"REVERSE_BACK": "LEFT",
}

var events_data: Array = []
var next_event_index: int = 0

var _bounce_active: bool = false

var _disco_active: bool = false
var _disco_tween: Tween
var _disco_bg_tween: Tween

var _event_text_active: bool = false
var _event_text_tween: Tween

var score: int = 0
var combo: int = 0
var max_combo: int = 0

var _stroke_hits: Dictionary = {}

var _direction_hits: Dictionary = {}

var _one_breath_started := false
var _one_breath_finished := false
var _one_breath_completed := false
var _one_breath_candidates: Array[int] = []

var _autoplay_active: bool = false

var _autoplay_stroke_id: int = 0

var _autoplay_swipes: Array = []

const AUTOPLAY_TOUCH_INDEX_BASE := 20

var _autoplay_rng := RandomNumberGenerator.new()

var judgment_counts: Array = [0, 0, 0, 0]
var misses: int = 0
var first_miss_position: float = -1.0

var accuracy_percent: float = 100.0

var song_rank: String = ""

@onready var _spawn_point: Node2D = get_node(spawn_point_path)
@onready var _target_zone: Node2D = get_node(target_zone_path)
@onready var _note_container: Node2D = get_node(note_container_path)
@onready var _music_player: AudioStreamPlayer = get_node(music_player_path)
@onready var _gesture_area = get_node(gesture_area_path)
@onready var _score_label: Label = get_node(score_label_path)
@onready var _combo_label: Label = get_node(combo_label_path)
@onready var _judgment_label: Label = get_node(judgment_label_path)
@onready var _mascot = get_node_or_null(mascot_path)
@onready var _tilt_card = get_node_or_null(tilt_card_path)
@onready var _ring_pulse_frame: Sprite2D = get_node_or_null(ring_pulse_frame_path)
@onready var _ring_pulse_beat_frame: Sprite2D = get_node_or_null(ring_pulse_beat_frame_path)
@onready var _boot_warmup_cover: ColorRect = get_node_or_null(boot_warmup_cover_path)
@onready var _debug_error_label: Label = get_node_or_null(debug_error_label_path)
@onready var _camera_bob = get_node_or_null(camera_bob_path)
@onready var _field_mirror = get_node_or_null(field_mirror_path)
@onready var _fx_controller = get_node_or_null(fx_controller_path)

@onready var _perfect_count_label: Label = get_node(perfect_count_label_path)
@onready var _great_count_label: Label = get_node(great_count_label_path)
@onready var _good_count_label: Label = get_node(good_count_label_path)
@onready var _ok_count_label: Label = get_node(ok_count_label_path)
@onready var _miss_count_label: Label = get_node(miss_count_label_path)

@onready var _accuracy_bar: Sprite2D = get_node_or_null(accuracy_bar_path)
@onready var _accuracy_indicator: Sprite2D = get_node_or_null(accuracy_indicator_path)
@onready var _accuracy_percent_label: Label = get_node_or_null(accuracy_percent_label_path)

var _judgment_count_labels: Array = []

var _judgment_tween: Tween
var _judgment_base_position: Vector2
var _judgment_shimmer_material: ShaderMaterial

var _shimmer_phase: float = 0.0

var _score_tween: Tween
var _displayed_score: float = 0.0 # текущее отображаемое (анимируемое) значение очков

var _combo_tween: Tween
var _combo_font_size: int = 50

var _count_pulse_tweens: Array = [null, null, null, null, null]
const MISS_PULSE_SLOT := 4


var _accuracy_indicator_tween: Tween

var _accuracy_label_tween: Tween

var _accuracy_bar_center_x: float = 0.0
var _accuracy_bar_half_width: float = 0.0

var _accuracy_points_earned: float = 0.0
var _accuracy_notes_total: int = 0

var _accuracy_avg_signed_diff: float = 0.0
var _accuracy_judged_count: int = 0

const ACCURACY_SHADOW_POOL_SIZE := 16
var _accuracy_shadow_pool: Array = []
var _accuracy_shadow_tweens: Array = []
var _accuracy_shadow_pool_index: int = 0

class _RingPulseSet:
	var frame: Sprite2D           # чей position/scale/текстуру повторяют кольца — сам НЕ анимируется и НЕ виден
	var base_scale: Vector2 = Vector2.ONE
	var pool: Array = []
	var tweens: Array = []
	var pool_index: int = 0
	var scale_multiplier: float = 1.2
	var anim_time: float = 0.4
	var start_alpha: float = 0.9
	var alpha_ease: Tween.EaseType = Tween.EASE_OUT

const RING_PULSE_POOL_SIZE := 4
var _ring_pulse_field: _RingPulseSet
var _ring_pulse_beat: _RingPulseSet

var _intro_active: bool = false
var _intro_from_below: Array = []
var _intro_offset_v: Dictionary = {} # Control -> Vector2(offset_top, offset_bottom), домашнее значение
var _intro_from_side: Array = []
var _intro_offset_h: Dictionary = {} # Control -> Vector2(offset_left, offset_right), домашнее значение
var _intro_judgment_group: Control # JudgmentHudBobGroup — комбо + счётчики попаданий, едет сверху
var _intro_palc: Sprite2D
var _intro_palc_home_x: float = 0.0


func _palc_hidden_x(vw: float) -> float:
	if _intro_palc == null or _intro_palc.texture == null:
		return _intro_palc_home_x + vw
	var left_px: float = _intro_palc.offset.x
	if _intro_palc.centered:
		left_px -= _intro_palc.texture.get_size().x * 0.5
	return vw - left_px * absf(_intro_palc.scale.x)
var _beat_indicator: Node2D # Sprite2D с tocha.gd (пульс под бит у TargetZone) — нужен и в play_outro()
var _beat_indicator_home_x: float = 0.0 ## его "домашний" X — уезжает/приезжает вместе с конвейером, см. _palc_hidden_x

var _hud_hidden: bool = false
var _hud_hide_targets: Array = []
var _hud_hide_tween: Tween



func prepare() -> void:
	_autoplay_active = _sw.autoplay_enabled
	_autoplay_rng.seed = 721

	var hud_layer: Node = _score_label.get_parent()
	var conveyor: Node2D = _field_mirror
	_beat_indicator = conveyor.get_node("../Sprite2D")

	var field_rect: Control = conveyor.get_node("ColorRect")
	var accuracy_group: Control = hud_layer.get_node("CenterAnchor")
	var score_bg: Control = hud_layer.get_node("BottomLeftAnchor")

	var field_lift: float = _sw.gesture_field_lift
	if field_lift != 0.0:
		for field_node: Control in [accuracy_group, _gesture_area]:
			field_node.offset_top -= field_lift
			field_node.offset_bottom -= field_lift

	var lane_drop: float = _sw.note_lane_drop
	if lane_drop != 0.0:
		conveyor.position.y += lane_drop
		if _beat_indicator:
			_beat_indicator.position.y += lane_drop
		_judgment_label.offset_top += lane_drop
		_judgment_label.offset_bottom += lane_drop

	if _mascot:
		_mascot.capture_rest_layout()

	_apply_background_shrink()

	_intro_from_below = [field_rect, accuracy_group]
	_intro_from_side = [score_bg, _score_label]
	for node in _intro_from_below:
		_intro_offset_v[node] = Vector2(node.offset_top, node.offset_bottom)
	for node in _intro_from_side:
		_intro_offset_h[node] = Vector2(node.offset_left, node.offset_right)
	_intro_palc = conveyor.get_node("Palc")
	_intro_palc_home_x = _intro_palc.position.x
	if _beat_indicator:
		_beat_indicator_home_x = _beat_indicator.position.x

	_intro_judgment_group = _combo_label.get_parent()

	_hud_hide_targets = [score_bg, _score_label, _intro_judgment_group, _accuracy_bar, _accuracy_indicator]
	if _mascot:
		_hud_hide_targets.append(_mascot)

	_boot_warmup_cover.visible = false
	_build_judgments()
	_apply_chart_data(_sw.data.duplicate(true), "SWME")
	_bg_image_texture = _sw.background
	_setup_custom_background()  # фон читается в _load_chart — строго ПОСЛЕ него
	_setup_accuracy_bar()  # знает размер notes_data — вызывается ПОСЛЕ _load_chart()
	_ring_pulse_field = _build_ring_pulse_set(_ring_pulse_frame, ring_pulse_scale_multiplier, ring_pulse_time, ring_pulse_start_alpha, Tween.EASE_OUT)
	_ring_pulse_beat = _build_ring_pulse_set(_ring_pulse_beat_frame, ring_pulse_beat_scale_multiplier, ring_pulse_beat_time, ring_pulse_beat_start_alpha, Tween.EASE_IN, null, ring_pulse_beat_line_width)

	_gesture_area.gesture_detected.connect(_on_gesture_detected)
	_gesture_area.manual_stroke_ended.connect(_on_manual_stroke_ended)

	_judgment_count_labels = [
		_perfect_count_label,
		_great_count_label,
		_good_count_label,
		_ok_count_label,
	]

	_judgment_label.modulate.a = 0.0
	_judgment_base_position = _judgment_label.position

	var judgment_shimmer := ShaderMaterial.new()
	judgment_shimmer.shader = load("res://swme_preview/judgment_shimmer.gdshader")
	_judgment_shimmer_material = judgment_shimmer
	_sw.settings_changed.connect(_apply_judgment_shimmer)
	_apply_judgment_shimmer()

	_score_label.text = "0"
	if _combo_label.label_settings != null:
		_combo_label.label_settings = _combo_label.label_settings.duplicate()
		_combo_font_size = _combo_label.label_settings.font_size
	_combo_label.text = "0"
	_combo_label.modulate = Color.WHITE
	_miss_count_label.text = "0"
	for label in _judgment_count_labels:
		label.text = "0"

	_update_accuracy_label()  # стартовые 100.00%

	_center_pivot(_judgment_label)
	_center_pivot(_combo_label)
	_center_pivot(_miss_count_label)
	for label in _judgment_count_labels:
		_center_pivot(label)

	hud_landing_started.emit()
func _apply_intro_hidden_state() -> void:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var vh: float = viewport_size.y + hud_drop_height
	var vw: float = viewport_size.x + hud_drop_height

	for node in _intro_from_below:
		var home: Vector2 = _intro_offset_v[node]
		node.offset_top = home.x + vh
		node.offset_bottom = home.y + vh
	for node in _intro_from_side:
		var home: Vector2 = _intro_offset_h[node]
		node.offset_left = home.x - vw
		node.offset_right = home.y - vw
	if _intro_palc:
		_intro_palc.position.x = _palc_hidden_x(vw)
		if _beat_indicator:
			_beat_indicator.position.x = _beat_indicator_home_x + _palc_hidden_x(vw) - _intro_palc_home_x
	if _intro_judgment_group:
		_intro_judgment_group.intro_offset = Vector2(0.0, -vh)


func _land_vertical(t: Tween, node: Control, home: Vector2, delay: float) -> void:
	t.tween_property(node, "offset_top", home.x, hud_drop_time).set_delay(delay)
	t.tween_property(node, "offset_bottom", home.y, hud_drop_time).set_delay(delay)


func _land_horizontal(t: Tween, node: Control, home: Vector2, delay: float) -> void:
	t.tween_property(node, "offset_left", home.x, hud_drop_time).set_delay(delay)
	t.tween_property(node, "offset_right", home.y, hud_drop_time).set_delay(delay)


func _build_judgments() -> void:
	JUDGMENTS = [
		{"name": "ИДЕАЛЬНО!", "window": perfect_window_ms / 1000.0, "score": 300, "color": Color(0.4, 1.0, 1.0), "kick": 1.0, "is_bad_hit": false, "vibrate_ms": perfect_vibrate_ms},
		{"name": "ОТЛИЧНО!",   "window": great_window_ms / 1000.0,   "score": 200, "color": Color(0.4, 1.0, 0.4), "kick": 0.9, "is_bad_hit": false, "vibrate_ms": great_vibrate_ms},
		{"name": "ХОРОШО",    "window": good_window_ms / 1000.0,    "score": 100, "color": Color(1.0, 1.0, 0.3), "kick": 0.8, "is_bad_hit": false, "vibrate_ms": 0},
		{"name": "НОРМ",      "window": ok_window_ms / 1000.0,      "score": 50,  "color": Color(1.0, 0.6, 0.2), "kick": 0.7, "is_bad_hit": ok_tier_falls_down, "vibrate_ms": 0},
	]


var _bg_image_texture: Texture2D = null
var _bg_video_stream: VideoStream = null
var _bg_video_player: VideoStreamPlayer = null
var _bg_texture_rect: TextureRect = null
func _background_scale_container() -> SubViewportContainer:
	return get_node_or_null(background_scale_container_path) as SubViewportContainer


func _background_viewport() -> SubViewport:
	var container: SubViewportContainer = _background_scale_container()
	if container == null:
		return null
	for child in container.get_children():
		if child is SubViewport:
			return child
	return null


func _apply_background_shrink() -> void:
	var container: SubViewportContainer = _background_scale_container()
	if container == null:
		return
	container.stretch_shrink = maxi(1, _sw.background_shrink)


func _setup_custom_background() -> void:
	if _bg_image_texture == null and _bg_video_stream == null:
		return

	var shader_rect: CanvasItem = get_node_or_null(background_shader_rect_path)
	if shader_rect == null:
		push_warning("У карты есть кастомный фон, но background_shader_rect_path не подключен в сцене")
		return

	shader_rect.visible = false
	shader_rect.set_process(false)

	var scale_container: SubViewportContainer = _background_scale_container()
	if scale_container:
		scale_container.visible = false
		var viewport: SubViewport = _background_viewport()
		if viewport:
			viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

	var bg_parent: Node = scale_container.get_parent() if scale_container else shader_rect.get_parent()

	_bg_texture_rect = TextureRect.new()
	_bg_texture_rect.name = "CustomBackground"
	_bg_texture_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_texture_rect.modulate = Color(background_dim, background_dim, background_dim)
	bg_parent.add_child(_bg_texture_rect)
	bg_parent.move_child(_bg_texture_rect, 0)

	_bg_texture_rect.texture = _bg_image_texture
func _apply_chart_data(data: Dictionary, source_path: String) -> void:
	_sw.load_track_info(data)

	notes_data = _validate_notes(data.get("notes", []))
	# A second, unstable sort can scramble the editor's top-to-bottom arrow order.
	for i in range(1, notes_data.size()):
		if notes_data[i]["time"] < notes_data[i - 1]["time"]:
			notes_data.sort_custom(func(a, b): return a["time"] < b["time"])
			break
	_mark_double_notes(notes_data)
	_accuracy_notes_total = notes_data.size()

	events_data = _validate_events(data.get("events", [])) if data.get("events") is Array else []
	events_data.sort_custom(func(a, b): return a["time"] < b["time"])
	_heal_missing_reverse_events()

	_build_spawn_queue()
func _build_spawn_queue() -> void:
	var base_travel: float = _sw.get_note_travel_time()

	var speed_points: Array = []
	for ev in events_data:
		if str(ev.get("type", "")) != "NOTE_SPEED":
			continue
		var speed: float = float(ev.get("speed", 0.0))
		if speed <= 0.0:
			push_warning("Чарт: NOTE_SPEED без положительного поля speed пропущен: " + str(ev))
			continue
		speed_points.append({
			"time": float(ev["time"]),
			"speed": clampf(speed, NOTE_SPEED_MIN, NOTE_SPEED_MAX),
		})

	for note_info in notes_data:
		var speed: float = 1.0
		for point in speed_points:
			if point["time"] <= float(note_info["time"]) + 0.001:
				speed = point["speed"]
			else:
				break
		note_info["travel_time"] = base_travel / speed
		note_info["spawn_at"] = float(note_info["time"]) - note_info["travel_time"]

	NOTE_MOTION.assign_notes(notes_data, events_data)
	_spawn_queue = notes_data.duplicate()
	_spawn_queue.sort_custom(func(a, b): return a["spawn_at"] < b["spawn_at"])


func _lead_in_duration() -> float:
	var lead_in: float = song_start_delay_after_landing
	if not _spawn_queue.is_empty():
		lead_in = maxf(lead_in, -float(_spawn_queue[0]["spawn_at"]))
	return lead_in
func _validate_events(raw_events: Array) -> Array:
	var valid_events: Array = []
	for i in raw_events.size():
		var ev = raw_events[i]
		if not (ev is Dictionary) or not ev.has("time") or not ev.has("type"):
			push_warning("Чарт: ивент #%d пропущен — нет обязательных полей time/type: %s" % [i, str(ev)])
			continue
		if not (ev["time"] is float or ev["time"] is int):
			push_warning("Чарт: ивент #%d пропущен — time не число: %s" % [i, str(ev)])
			continue
		ev["time"] = float(ev["time"])
		if ev.has("duration"):
			ev["duration"] = float(ev["duration"])
		valid_events.append(ev)
	return valid_events


const REVERSE_EVENT_PAIR := {
	"REVERSE": "NOTES_FLOW_RIGHT",
	"REVERSE_BACK": "NOTES_FLOW_LEFT",
}
const REVERSE_PAIR_TOLERANCE_SEC := 0.05

func _heal_missing_reverse_events() -> void:
	var healed_any: bool = false
	for note in notes_data:
		var pair_type = REVERSE_EVENT_PAIR.get(str(note["type"]))
		if pair_type == null:
			continue
		var note_time: float = float(note["time"])
		var has_pair: bool = false
		for ev in events_data:
			if str(ev["type"]) == pair_type and absf(float(ev["time"]) - note_time) <= REVERSE_PAIR_TOLERANCE_SEC:
				has_pair = true
				break
		if not has_pair:
			push_warning("Чарт: у реверс-ноты (%.3f, %s) нет парного ивента %s — достроен автоматически" % [note_time, str(note["type"]), pair_type])
			events_data.append({"time": note_time, "type": pair_type})
			healed_any = true
	if healed_any:
		events_data.sort_custom(func(a, b): return a["time"] < b["time"])


func _validate_notes(raw_notes: Array) -> Array:
	var valid_notes: Array = []
	for i in raw_notes.size():
		var note_info = raw_notes[i]
		if not (note_info is Dictionary) or not note_info.has("time") or not note_info.has("type"):
			push_warning("Чарт: нота #%d пропущена — нет обязательных полей time/type: %s" % [i, str(note_info)])
			continue
		if not (note_info["time"] is float or note_info["time"] is int):
			push_warning("Чарт: нота #%d пропущена — time не число: %s" % [i, str(note_info)])
			continue
		note_info["time"] = float(note_info["time"])
		valid_notes.append(note_info)
	return valid_notes


func _mark_double_notes(notes: Array) -> void:
	var i := 0
	while i < notes.size():
		var j := i + 1
		while j < notes.size() and is_equal_approx(float(notes[j]["time"]), float(notes[i]["time"])):
			j += 1
		var group_size: int = j - i
		if group_size > 1:
			for k in range(i, j):
				notes[k]["is_double"] = true
				notes[k]["double_slot"] = k - i
				notes[k]["double_group_size"] = group_size
		i = j


func _apply_judgment_shimmer() -> void:
	_judgment_label.material = _judgment_shimmer_material if _sw.note_shimmer_enabled else null


func _preview_tick(delta: float) -> void:
	if _intro_active:
		_apply_intro_hidden_state()

	if _bg_video_player != null and _bg_texture_rect != null:
		var video_texture: Texture2D = _bg_video_player.get_video_texture()
		if video_texture != _bg_texture_rect.texture:
			_bg_texture_rect.texture = video_texture

	if _judgment_shimmer_material == null:
		return

	if _sw.note_shimmer_enabled:
		var shimmer_speed = _judgment_shimmer_material.get_shader_parameter("shimmer_speed")
		if shimmer_speed == null:
			shimmer_speed = 2.2
		_shimmer_phase = fposmod(_shimmer_phase + delta * _sw.tutorial_speed_scale * shimmer_speed, 1.0)
		_judgment_shimmer_material.set_shader_parameter("shimmer_phase", _shimmer_phase)

	if not _sw.is_playing() and not _sw.is_in_lead_in() and not _sw.is_in_audio_tail():
		return


	var current_time: float = _sw.get_raw_playback_position()

	while next_note_index < _spawn_queue.size():
		var note_info: Dictionary = _spawn_queue[next_note_index]
		if current_time >= float(note_info["spawn_at"]):
			_spawn_note(note_info, float(note_info["travel_time"]))
			next_note_index += 1
		else:
			break

	while next_event_index < events_data.size():
		if _early_applied_events.has(next_event_index):
			next_event_index += 1
			continue
		var event_info: Dictionary = events_data[next_event_index]
		if current_time >= float(event_info["time"]):
			if _tutorial != null and _tutorial.blocks_event(event_info):
				break
			_apply_event(event_info)
			next_event_index += 1
		else:
			break

	if _autoplay_active:
		_autoplay_tick()


const EARLY_EVENT_WINDOW := 1.0

const DEFERRED_EARLY_EVENT_TYPES := ["TEXT"]

var _early_applied_events: Dictionary = {}

func _apply_early_events() -> void:
	_early_applied_events.clear()
	next_event_index = 0
	for i in events_data.size():
		var event_info: Dictionary = events_data[i]
		if float(event_info.get("time", 0.0)) > EARLY_EVENT_WINDOW:
			break
		var adjusted_type := str(event_info.get("type", ""))
		if adjusted_type in DEFERRED_EARLY_EVENT_TYPES:
			continue
		if _tutorial != null and _tutorial.blocks_event(event_info):
			continue
		var adjusted: Dictionary = event_info.duplicate()
		if adjusted_type.begins_with("FX_") or adjusted_type == "BLACKOUT":
			adjusted["duration"] = float(adjusted.get("duration", 2.0)) \
				+ _lead_in_duration() + float(event_info.get("time", 0.0))
		_apply_event(adjusted)
		_early_applied_events[i] = true
	while _early_applied_events.has(next_event_index):
		next_event_index += 1


func _apply_event(event_info: Dictionary) -> void:
	var event_type: String = str(event_info.get("type", ""))

	if event_type.begins_with("FX_"):
		if _fx_controller:
			_fx_controller.start_effect(event_type, float(event_info.get("duration", 2.0)))
		return

	match event_type:
		"CAMERA_BOB_ON":
			if _camera_bob:
				_camera_bob.set_active(true)
		"CAMERA_BOB_OFF":
			if _camera_bob:
				_camera_bob.set_active(false)
		"NOTE_PUSH_ON":
			if _camera_bob:
				_camera_bob.set_push_enabled(true)
		"NOTE_PUSH_OFF":
			if _camera_bob:
				_camera_bob.set_push_enabled(false)
		"NOTES_FLOW_RIGHT":
			if _field_mirror:
				_field_mirror.set_mirrored(true)
		"NOTES_FLOW_LEFT":
			if _field_mirror:
				_field_mirror.set_mirrored(false)
		"NOTES_BOUNCE_ON":
			_bounce_active = true
		"NOTES_BOUNCE_OFF":
			_bounce_active = false
		"NOTES_WAVE_ON", "NOTES_WAVE_OFF", "NOTES_SPIN_ON", "NOTES_SPIN_OFF":
			pass
		"HUD_HIDE":
			_set_hud_hidden(true)
		"HUD_SHOW":
			_set_hud_hidden(false)
		"BG_COLOR":
			if _fx_controller:
				var target := Color.from_string(str(event_info.get("color", "")), Color.WHITE)
				_fx_controller.recolor_background(target, float(event_info.get("duration", 0.0)))
		"DISCO":
			_start_disco(float(event_info.get("duration", 4.0)))
		"TEXT":
			_show_event_text(
				str(event_info.get("text", "")),
				Color.from_string(str(event_info.get("color", "")), Color.WHITE),
				float(event_info.get("duration", 2.0))
			)
		"SHAKE":
			if _fx_controller:
				_fx_controller.shake()
		"NOTE_SPEED":
			pass
		"FLASH":
			if _fx_controller:
				var ramp: float = float(event_info.get("duration", 0.0))
				if ramp > 0.0:
					_fx_controller.flash_ramp(ramp)
				else:
					_fx_controller.flash()
		"BLACKOUT":
			if _fx_controller:
				_fx_controller.blackout(float(event_info.get("duration", 2.0)))
		_:
			push_warning("Чарт: неизвестный тип ивента: " + str(event_info.get("type", "")))



func _start_disco(duration: float) -> void:
	_disco_active = true
	if _disco_tween:
		_disco_tween.kill()
	_disco_tween = _sw.animate(self)
	_disco_tween.tween_interval(maxf(duration, 0.2))
	_disco_tween.tween_callback(func() -> void:
		_disco_active = false
		if _fx_controller:
			_fx_controller.restore_background(disco_release_time)
		_tint_photo_background(Color.WHITE, disco_release_time, 0.0)
	)


func _disco_pulse(note_type: String) -> void:
	if not _disco_active:
		return
	var color: Color = DISCO_NOTE_COLORS.get(note_type, Color.WHITE)
	if _fx_controller:
		_fx_controller.recolor_background(color, disco_color_fade, false)
		_fx_controller.flash_colored(color, disco_flash_alpha)
	_tint_photo_background(color, disco_color_fade, disco_photo_tint)


func _tint_photo_background(color: Color, fade_time: float, strength: float) -> void:
	if _bg_texture_rect == null:
		return
	var plain := Color(background_dim, background_dim, background_dim)
	var target: Color = plain.lerp(Color(color.r, color.g, color.b) * background_dim, clampf(strength, 0.0, 1.0))
	if _disco_bg_tween:
		_disco_bg_tween.kill()
	if fade_time <= 0.01:
		_bg_texture_rect.modulate = target
		return
	_disco_bg_tween = _sw.animate(self)
	_disco_bg_tween.tween_property(_bg_texture_rect, "modulate", target, fade_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_hud_hidden(hidden: bool) -> void:
	if hidden == _hud_hidden:
		return
	_hud_hidden = hidden

	if _hud_hide_tween:
		_hud_hide_tween.kill()
	_hud_hide_tween = _sw.animate(self)
	_hud_hide_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_hud_hide_tween.set_parallel(true)

	var target_alpha: float = 0.0 if hidden else 1.0
	for item in _hud_hide_targets:
		if item:
			_hud_hide_tween.tween_property(item, "modulate:a", target_alpha, hud_hide_fade_time) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	if hidden:
		if _judgment_tween:
			_judgment_tween.kill()
		_hud_hide_tween.tween_property(_judgment_label, "modulate:a", 0.0, hud_hide_fade_time)
		for shadow in _accuracy_shadow_pool:
			shadow.visible = false


func _spawn_note(note_info: Dictionary, note_travel_time: float) -> void:
	var note = note_scene.instantiate()
	_note_container.add_child(note)

	var offset: Vector2 = Vector2.ZERO
	if note_info.get("is_double", false):
		offset = _double_note_offset(note_info["double_slot"], note_info["double_group_size"])

	note.setup(
		note_info["type"],
		float(note_info["time"]),
		note_travel_time,
		_spawn_point.position + offset,
		_target_zone.position + offset,
		_music_player,
		note_info.get("is_double", false),
		_bounce_active,
		ok_window_ms / 1000.0,
		note_info.get("wave", false),
		note_info.get("spin", false)
	)
	note.missed.connect(_on_note_missed)
	if _tutorial != null and _tutorial.protects_note(note):
		note.tutorial_protected = true


func _double_note_offset(slot: int, group_size: int) -> Vector2:
	if group_size <= 1:
		return Vector2.ZERO
	var centered: float = float(slot) - float(group_size - 1) / 2.0
	return Vector2(0.0, centered * double_note_spacing)


func _on_note_missed(note) -> void:
	_track_one_breath()
	_disco_pulse(str(note.note_type))
	_break_combo()
	_bump_miss_count()
	_show_judgment("МИМО", MISS_COLOR, 0.0)
	if _mascot:
		_mascot.show_reaction(4)
	var outer_window: float = JUDGMENTS[JUDGMENTS.size() - 1]["window"]
	_register_accuracy_sample(outer_window)
	_add_accuracy_progress(0.0)


func _on_gesture_detected(direction: String, stroke_id: int) -> void:
	if _autoplay_active:
		return
	if _tutorial != null and _tutorial.consume_gesture(direction, stroke_id):
		return

	var current_time: float = _sw.get_playback_position()

	var outer_window: float = JUDGMENTS[JUDGMENTS.size() - 1]["window"]
	var best_note = null
	var best_diff: float = outer_window
	var best_signed_diff: float = 0.0

	var earliest_hittable: float = INF
	for note in _sw.live_notes():
		if abs(current_time - note.hit_time) <= outer_window and note.hit_time < earliest_hittable:
			earliest_hittable = note.hit_time

	for note in _sw.live_notes():
		if note.hit_time > earliest_hittable + 0.001:
			continue # очередь этой ноты ещё не пришла — сначала более ранняя
		var required_direction: String = GESTURE_ALIAS.get(note.note_type, note.note_type)
		if required_direction != direction:
			continue
		var signed_diff: float = current_time - note.hit_time # >0 = свайпнул позже ноты, <0 = раньше
		var diff: float = abs(signed_diff)
		if diff <= best_diff:
			best_note = note
			best_diff = diff
			best_signed_diff = signed_diff

	if best_note:
		if _tutorial != null and _tutorial.protects_note(best_note):
			return
		var now: float = _sw.ticks() / 1000.0
		var prev_hit = _stroke_hits.get(stroke_id)
		if prev_hit != null and now - prev_hit["at"] < same_stroke_hit_lock \
				and best_note.hit_time > prev_hit["note_time"] + 0.001:
			return
		var prev_dir_hit = _direction_hits.get(direction)
		if prev_dir_hit != null and now - prev_dir_hit["at"] < same_direction_hit_lock \
				and best_note.hit_time > prev_dir_hit["note_time"] + 0.001:
			return
		for old_id in _stroke_hits.keys():
			if now - _stroke_hits[old_id]["at"] > 1.0:
				_stroke_hits.erase(old_id)
		_stroke_hits[stroke_id] = {"at": now, "note_time": best_note.hit_time}
		_direction_hits[direction] = {"at": now, "note_time": best_note.hit_time}

		_register_hit_on(best_note, direction, best_signed_diff, stroke_id)


func _register_hit_on(note, direction: String, signed_diff: float, stroke_id: int = -1) -> void:
	_track_one_breath(stroke_id, true)
	var tier_index: int = _judge(absf(signed_diff))
	var judgment: Dictionary = JUDGMENTS[tier_index]
	var dir_vector: Vector2 = note.DIRECTION_VECTORS.get(direction, Vector2.ZERO)

	note.register_hit(judgment["color"], judgment["is_bad_hit"])


	_add_score(judgment["score"])
	_add_combo()
	_bump_judgment_count(tier_index)
	_show_judgment(judgment["name"], judgment["color"], signed_diff)
	if _mascot:
		_mascot.show_reaction(tier_index, dir_vector)
	_register_accuracy_sample(signed_diff)
	_add_accuracy_progress(judgment["score"])


	if _tilt_card and _tilt_card.has_method("kick"):
		_tilt_card.kick(dir_vector, judgment["kick"])

	if _camera_bob:
		_camera_bob.push(dir_vector, judgment["kick"])

	_disco_pulse(str(note.note_type))

	if tier_index <= 1:
		_spawn_ring_pulse(_ring_pulse_field)
		_spawn_ring_pulse(_ring_pulse_beat)



func _autoplay_tick() -> void:
	var current_time: float = _sw.get_playback_position()
	for note in _sw.live_notes():
		var direction: String = GESTURE_ALIAS.get(note.note_type, note.note_type)

		if not note.has_meta("autoplay_swiped") and note.hit_time - current_time <= autoplay_swipe_lead:
			note.set_meta("autoplay_swiped", true)
			_autoplay_begin_swipe(direction)

		if current_time < note.hit_time:
			continue
		_autoplay_stroke_id += 1
		_register_hit_on(note, direction, 0.0)

	_autoplay_update_swipes()


func _autoplay_begin_swipe(direction: String) -> void:
	if _gesture_area == null:
		return
	var dir: Vector2 = _autoplay_direction_vector(direction)
	if dir == Vector2.ZERO:
		return

	var vary: float = autoplay_swipe_variation
	var angle: float = deg_to_rad(_autoplay_rng.randf_range(
		-autoplay_swipe_angle_jitter_deg, autoplay_swipe_angle_jitter_deg))
	_autoplay_swipes.append({
		"dir": dir.rotated(angle),
		"start_ms": _sw.ticks(),
		"index": AUTOPLAY_TOUCH_INDEX_BASE + (_autoplay_stroke_id % 8),
		"started": false,
		"last_pos": Vector2.ZERO,
		"length": autoplay_swipe_length * _autoplay_rng.randf_range(1.0 - vary, 1.0 + vary),
		"duration_ms": maxf(1.0, autoplay_swipe_time * 1000.0
			* _autoplay_rng.randf_range(1.0 - vary, 1.0 + vary)),
		"origin": Vector2(
			_autoplay_rng.randf_range(-1.0, 1.0),
			_autoplay_rng.randf_range(-1.0, 1.0)) * autoplay_swipe_center_jitter,
		"curve": autoplay_swipe_curve * _autoplay_rng.randf_range(0.35, 1.0)
			* (1.0 if _autoplay_rng.randf() < 0.5 else -1.0),
		"wobble_phase": _autoplay_rng.randf() * TAU,
		"wobble_freq": _autoplay_rng.randf_range(1.5, 3.0),
		"smooth": _autoplay_rng.randf_range(0.35, 1.0),
	})


func _autoplay_direction_vector(direction: String) -> Vector2:
	match direction:
		"UP": return Vector2(0, -1)
		"DOWN": return Vector2(0, 1)
		"LEFT": return Vector2(-1, 0)
		"RIGHT": return Vector2(1, 0)
		"UP_LEFT": return Vector2(-0.70710678, -0.70710678)
		"UP_RIGHT": return Vector2(0.70710678, -0.70710678)
		"DOWN_LEFT": return Vector2(-0.70710678, 0.70710678)
		"DOWN_RIGHT": return Vector2(0.70710678, 0.70710678)
	return Vector2.ZERO


func _autoplay_update_swipes() -> void:
	if _autoplay_swipes.is_empty():
		return
	var now_ms: int = _sw.ticks()
	var half_size: Vector2 = _gesture_area.size / 2.0 if _gesture_area != null else Vector2.ONE
	var center: Vector2 = half_size

	var still_alive: Array = []
	for swipe in _autoplay_swipes:
		var t: float = clampf(float(now_ms - int(swipe["start_ms"])) / float(swipe["duration_ms"]), 0.0, 1.0)
		var dir: Vector2 = swipe["dir"]
		var index: int = swipe["index"]

		var eased: float = lerpf(t, smoothstep(0.0, 1.0, t), float(swipe["smooth"]))
		var along: float = (eased - 0.5) * float(swipe["length"])
		var side: float = sin(PI * t) * float(swipe["curve"]) * float(swipe["length"]) \
			+ sin(t * float(swipe["wobble_freq"]) * TAU + float(swipe["wobble_phase"])) * autoplay_swipe_wobble
		var perp: Vector2 = Vector2(-dir.y, dir.x)
		var pos: Vector2 = center + swipe["origin"] + dir * along + perp * side

		if _gesture_area != null and _gesture_area.has_method("external_touch_down"):
			if not swipe["started"]:
				_gesture_area.external_touch_down(index, pos)
			elif t >= 1.0:
				_gesture_area.external_touch_up(index, pos)
			else:
				_gesture_area.external_touch_move(index, pos)

		if _ring_pulse_frame != null and _ring_pulse_frame.has_method("tilt_from_offset"):
			if t >= 1.0:
				_ring_pulse_frame.release_tilt()
			else:
				_ring_pulse_frame.tilt_from_offset((pos - center) / maxf(1.0, half_size.length() * 0.7071))

		swipe["started"] = true
		swipe["last_pos"] = pos
		if t < 1.0:
			still_alive.append(swipe)

	_autoplay_swipes = still_alive


func _autoplay_release_swipes() -> void:
	for swipe in _autoplay_swipes:
		if not swipe["started"]:
			continue
		if _gesture_area != null and _gesture_area.has_method("external_touch_up"):
			_gesture_area.external_touch_up(swipe["index"], swipe["last_pos"])
	if _ring_pulse_frame != null and _ring_pulse_frame.has_method("release_tilt"):
		_ring_pulse_frame.release_tilt()
	_autoplay_swipes.clear()


func _judge(diff: float) -> int:
	for i in JUDGMENTS.size():
		if diff <= JUDGMENTS[i]["window"]:
			return i
	return JUDGMENTS.size() - 1


func _center_pivot(label: Label) -> void:
	label.pivot_offset = label.size / 2.0



func _show_judgment(text: String, color: Color, signed_diff_seconds: float) -> void:
	if _hud_hidden:
		return # интерфейс спрятан ивентом HUD_HIDE — попапы тоже молчат
	if _event_text_active:
		return
	if _judgment_tween:
		_judgment_tween.kill()

	var display_text: String = text
	if show_timing_debug and text != "МИМО":
		var ms: int = int(round(signed_diff_seconds * 1000.0))
		var sign_str: String = "+" if ms >= 0 else ""
		display_text = "%s\n%s%dms" % [text, sign_str, ms]

	_judgment_label.text = display_text
	_center_pivot(_judgment_label)  # текст сменился — пересчитываем центр
	_judgment_label.modulate = Color(color.r, color.g, color.b, 1.0)
	_judgment_label.scale = Vector2(1.3, 1.3)
	_judgment_label.position.y = _judgment_base_position.y

	var total_time: float = judgment_hold_time + judgment_fade_time

	_judgment_tween = _sw.animate(self)
	_judgment_tween.set_parallel(true)

	_judgment_tween.tween_property(_judgment_label, "scale", Vector2(1.0, 1.0), 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	_judgment_tween.tween_property(
		_judgment_label, "position:y",
		_judgment_base_position.y - judgment_slide_distance,
		total_time
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_judgment_tween.tween_property(_judgment_label, "modulate:a", 0.0, judgment_fade_time) \
		.set_delay(judgment_hold_time)



func _show_event_text(text: String, color: Color, duration: float) -> void:
	if text.is_empty():
		return
	if _judgment_tween:
		_judgment_tween.kill()
	if _event_text_tween:
		_event_text_tween.kill()

	_event_text_active = true
	_judgment_label.text = text
	_center_pivot(_judgment_label)  # текст сменился — пересчитываем центр
	_judgment_label.modulate = Color(color.r, color.g, color.b, 0.0)
	_judgment_label.scale = Vector2(1.3, 1.3)
	_judgment_label.position.y = _judgment_base_position.y

	var total: float = maxf(duration, 0.2)
	var appear: float = minf(event_text_pop_time, total * 0.35)
	var leave: float = minf(judgment_fade_time, total * 0.35)
	var hold: float = maxf(total - appear - leave, 0.0)

	_event_text_tween = _sw.animate(self)
	_event_text_tween.set_parallel(true)
	_event_text_tween.tween_property(_judgment_label, "scale", Vector2.ONE, appear) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_event_text_tween.tween_property(_judgment_label, "modulate:a", 1.0, appear * 0.7)
	_event_text_tween.tween_property(
		_judgment_label, "position:y",
		_judgment_base_position.y - judgment_slide_distance, leave
	).set_delay(appear + hold).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_event_text_tween.tween_property(_judgment_label, "modulate:a", 0.0, leave) \
		.set_delay(appear + hold)
	_event_text_tween.tween_callback(func() -> void: _event_text_active = false) \
		.set_delay(appear + hold + leave)



func _add_score(amount: int) -> void:
	score += amount * _sw.get_combo_multiplier(combo)

	if _score_tween:
		_score_tween.kill()

	var start_value: float = _displayed_score
	_score_tween = _sw.animate(self)
	_score_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_score_tween.tween_method(_set_displayed_score, start_value, float(score), score_count_time)


func _set_displayed_score(value: float) -> void:
	_displayed_score = value
	_score_label.text = "%d" % int(round(value))



func _add_combo() -> void:
	combo += 1
	max_combo = maxi(max_combo, combo)

	if _combo_tween:
		_combo_tween.kill()

	_combo_label.modulate = Color.WHITE
	_combo_label.text = _combo_text(combo)
	_fit_combo_label()
	_center_pivot(_combo_label)  # текст сменился (число цифр могло вырасти) — пересчитываем

	_combo_tween = _sw.animate(self)
	_combo_tween.tween_property(_combo_label, "scale", Vector2(combo_pump_scale, combo_pump_scale), combo_pump_time_in) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_combo_tween.tween_property(_combo_label, "scale", Vector2(1.0, 1.0), combo_pump_time_out) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _combo_text(value: int) -> String:
	var multiplier: int = _sw.get_combo_multiplier(value)
	if multiplier <= 1:
		return "%d" % value
	return "%d x%d" % [value, multiplier]


func _fit_combo_label() -> void:
	var settings: LabelSettings = _combo_label.label_settings
	var available: float = _combo_label.size.x
	if settings == null or settings.font == null or available <= 0.0:
		return
	var needed: float = settings.font.get_string_size(
		_combo_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _combo_font_size).x
	var fitted: int = _combo_font_size
	if needed > available:
		fitted = maxi(int(floor(float(_combo_font_size) * available / needed)), 1)
	settings.font_size = fitted


func _break_combo() -> void:
	if combo == 0:
		return # уже ноль — анимировать нечего

	if _combo_tween:
		_combo_tween.kill()

	var start_combo: float = float(combo)
	combo = 0
	_combo_label.modulate = COMBO_BREAK_COLOR
	_combo_label.scale = Vector2.ONE  # на случай, если сбило прямо во время "пуха"

	_combo_tween = _sw.animate(self)
	_combo_tween.tween_method(_set_combo_display, start_combo, 0.0, combo_break_time) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_combo_tween.tween_property(_combo_label, "modulate", Color.WHITE, combo_recolor_time)


func _set_combo_display(value: float) -> void:
	_combo_label.text = _combo_text(int(round(value)))
	_fit_combo_label()
	_center_pivot(_combo_label)



func _bump_judgment_count(tier_index: int) -> void:
	judgment_counts[tier_index] += 1
	var label: Label = _judgment_count_labels[tier_index]
	label.text = "%d" % judgment_counts[tier_index]
	_center_pivot(label)  # текст сменился — пересчитываем центр
	_pulse_count_label(label, tier_index)


func _bump_miss_count() -> void:
	if misses == 0 and _accuracy_notes_total > 0:
		first_miss_position = float(_accuracy_judged_count) / float(_accuracy_notes_total)
	misses += 1
	_miss_count_label.text = "%d" % misses
	_center_pivot(_miss_count_label)  # текст сменился — пересчитываем центр
	_pulse_count_label(_miss_count_label, MISS_PULSE_SLOT)


func _pulse_count_label(label: Label, slot: int) -> void:
	if _count_pulse_tweens[slot]:
		_count_pulse_tweens[slot].kill()
		label.scale = Vector2.ONE

	var tween := _sw.animate(self)
	tween.tween_property(label, "scale", Vector2(1.25, 1.25), 0.07) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2(1.0, 1.0), 0.12) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_count_pulse_tweens[slot] = tween



func _setup_accuracy_bar() -> void:
	if _accuracy_bar == null or _accuracy_indicator == null:
		return # шкала не подключена в этой сцене — фича просто выключена

	var texture_width: float = 0.0
	if _accuracy_bar.texture:
		texture_width = _accuracy_bar.texture.get_width()

	_accuracy_bar_half_width = (texture_width * _accuracy_bar.scale.x) / 2.0
	_accuracy_bar_center_x = _accuracy_bar.position.x

	_accuracy_indicator.position.x = _accuracy_bar_center_x

	_build_accuracy_shadow_pool()


func _build_accuracy_shadow_pool() -> void:
	var parent: Node = _accuracy_indicator.get_parent()
	for i in ACCURACY_SHADOW_POOL_SIZE:
		var shadow := Sprite2D.new()
		shadow.texture = _accuracy_indicator.texture
		shadow.centered = _accuracy_indicator.centered
		shadow.scale = _accuracy_indicator.scale
		shadow.z_index = _accuracy_indicator.z_index - 1  # чтобы тени не перекрывали живой указатель
		shadow.modulate.a = 0.0
		shadow.visible = false
		shadow.add_to_group(_sw.TINT_GROUP)
		parent.add_child(shadow)
		_accuracy_shadow_pool.append(shadow)
		_accuracy_shadow_tweens.append(null)


func _register_accuracy_sample(signed_diff: float) -> void:
	if _accuracy_judged_count == 0:
		_accuracy_avg_signed_diff = signed_diff
	else:
		_accuracy_avg_signed_diff = lerp(_accuracy_avg_signed_diff, signed_diff, accuracy_indicator_reactivity)
	_accuracy_judged_count += 1

	_update_accuracy_indicator(_accuracy_avg_signed_diff)


func _update_accuracy_indicator(signed_diff: float) -> void:
	if _accuracy_indicator == null or _accuracy_bar_half_width <= 0.0:
		return

	var outer_window: float = JUDGMENTS[JUDGMENTS.size() - 1]["window"]
	var normalized: float = clamp(signed_diff / outer_window, -1.0, 1.0)
	var target_x: float = _accuracy_bar_center_x - normalized * _accuracy_bar_half_width

	_spawn_accuracy_shadow()  # тень оставляем на ТЕКУЩЕМ (ещё старом) месте

	if _accuracy_indicator_tween:
		_accuracy_indicator_tween.kill()

	_accuracy_indicator_tween = _sw.animate(self)
	_accuracy_indicator_tween.tween_property(_accuracy_indicator, "position:x", target_x, accuracy_indicator_move_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _spawn_accuracy_shadow() -> void:
	if _accuracy_shadow_pool.is_empty() or _hud_hidden:
		return

	var slot: int = _accuracy_shadow_pool_index
	_accuracy_shadow_pool_index = (_accuracy_shadow_pool_index + 1) % _accuracy_shadow_pool.size()

	var shadow: Sprite2D = _accuracy_shadow_pool[slot]
	var old_tween: Tween = _accuracy_shadow_tweens[slot]
	if old_tween:
		old_tween.kill()

	shadow.position = _accuracy_indicator.position
	shadow.modulate = Color(1.0, 1.0, 1.0, accuracy_shadow_alpha)
	shadow.visible = true

	var tween := _sw.animate(self)
	tween.tween_interval(accuracy_shadow_hold_time)
	tween.tween_property(shadow, "modulate:a", 0.0, accuracy_shadow_fade_time)
	tween.tween_callback(func(): shadow.visible = false)
	_accuracy_shadow_tweens[slot] = tween



const RING_PULSE_SQUARE_SCRIPT := preload("res://swme_preview/ring_pulse_square.gd")

func _build_ring_pulse_set(frame: Sprite2D, scale_multiplier: float, anim_time: float, start_alpha: float, alpha_ease: Tween.EaseType = Tween.EASE_OUT, texture_source: Sprite2D = null, outline_line_width: float = -1.0) -> _RingPulseSet:
	if frame == null or frame.texture == null:
		return null

	var frame_pixel_size: Vector2 = Vector2(frame.texture.get_size()) * frame.scale

	var pulse_set := _RingPulseSet.new()
	pulse_set.frame = frame
	pulse_set.scale_multiplier = scale_multiplier
	pulse_set.anim_time = anim_time
	pulse_set.start_alpha = start_alpha
	pulse_set.alpha_ease = alpha_ease
	var parent: Node = frame.get_parent()

	if outline_line_width >= 0.0:
		pulse_set.base_scale = Vector2.ONE
		for i in RING_PULSE_POOL_SIZE:
			var ring := Node2D.new()
			ring.set_script(RING_PULSE_SQUARE_SCRIPT)
			ring.set("square_size", frame_pixel_size)
			ring.set("line_width", outline_line_width)
			ring.position = frame.position
			ring.modulate.a = 0.0
			ring.visible = false
			parent.add_child(ring)
			pulse_set.pool.append(ring)
			pulse_set.tweens.append(null)
		return pulse_set

	if texture_source == null:
		texture_source = frame
	if texture_source.texture == null:
		return null

	var ring_texture_size: Vector2 = Vector2(texture_source.texture.get_size())
	pulse_set.base_scale = frame_pixel_size / ring_texture_size
	for i in RING_PULSE_POOL_SIZE:
		var ring := Sprite2D.new()
		ring.texture = texture_source.texture
		ring.centered = texture_source.centered
		ring.position = frame.position
		ring.scale = pulse_set.base_scale
		ring.modulate.a = 0.0
		ring.visible = false
		parent.add_child(ring)
		pulse_set.pool.append(ring)
		pulse_set.tweens.append(null)
	return pulse_set


func _spawn_ring_pulse(pulse_set: _RingPulseSet) -> void:
	if pulse_set == null or pulse_set.pool.is_empty() or _hud_hidden:
		return

	var slot: int = pulse_set.pool_index
	pulse_set.pool_index = (pulse_set.pool_index + 1) % pulse_set.pool.size()

	var ring: Node2D = pulse_set.pool[slot]
	var old_tween: Tween = pulse_set.tweens[slot]
	if old_tween:
		old_tween.kill()

	ring.position = pulse_set.frame.position
	ring.scale = pulse_set.base_scale
	ring.modulate = Color(1.0, 1.0, 1.0, pulse_set.start_alpha)
	ring.visible = true

	var tween := _sw.animate(self)
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", pulse_set.base_scale * pulse_set.scale_multiplier, pulse_set.anim_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "modulate:a", 0.0, pulse_set.anim_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(pulse_set.alpha_ease)
	tween.chain().tween_callback(func(): ring.visible = false)
	pulse_set.tweens[slot] = tween


func _add_accuracy_progress(points_for_note: float) -> void:
	_accuracy_points_earned += points_for_note
	if not _one_breath_finished and _accuracy_notes_total > 0 and _accuracy_judged_count >= _accuracy_notes_total:
		_one_breath_finished = true
		_one_breath_completed = not _autoplay_active and not _one_breath_candidates.is_empty()

	if _accuracy_notes_total > 0:
		var max_score_per_note: float = JUDGMENTS[0]["score"]  # 300 у "ИДЕАЛЬНО!"
		accuracy_percent = (_accuracy_points_earned / (_accuracy_notes_total * max_score_per_note)) * 100.0

	_update_accuracy_label()
	_update_song_rank()


const RANK_THRESHOLDS := [["S", 95.0], ["A", 90.0], ["B", 80.0], ["C", 70.0], ["D", 60.0]]

func _update_song_rank() -> void:
	if _accuracy_judged_count == 0:
		song_rank = ""
		return

	if misses == 0 and judgment_counts[0] == _accuracy_judged_count:
		song_rank = "SS"
		return

	for entry in RANK_THRESHOLDS:
		if accuracy_percent >= entry[1]:
			song_rank = entry[0]
			return

	song_rank = "F"


func _update_accuracy_label() -> void:
	if _accuracy_percent_label:
		_accuracy_percent_label.text = "%.2f%%" % accuracy_percent


func _set_accuracy_display(value: float) -> void:
	if _accuracy_percent_label:
		_accuracy_percent_label.text = "%.2f%%" % value


func get_accuracy_percent() -> float:
	return accuracy_percent


func get_song_rank() -> String:
	return song_rank


func has_unjudged_notes() -> bool:
	return _accuracy_judged_count < _accuracy_notes_total


func _track_one_breath(stroke_id: int = -1, hit: bool = false) -> void:
	if _autoplay_active or _one_breath_finished:
		return
	if not _one_breath_started:
		_one_breath_started = true
		_one_breath_candidates = _gesture_area.get_manual_stroke_ids()
	if hit:
		if stroke_id in _one_breath_candidates:
			_one_breath_candidates.assign([stroke_id])
		else:
			_one_breath_candidates.clear()


func _on_manual_stroke_ended(stroke_id: int) -> void:
	if not _one_breath_finished:
		_one_breath_candidates.erase(stroke_id)
