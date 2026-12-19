class_name SWMEPreviewState
extends Node
## Instance-local replacement for the platform services used by Swipetava.
## The editor owns the transport. No global pause, settings or audio device.
signal settings_changed
const COMBO_THRESHOLDS := [25, 50, 100]
const NOTE_COLOR_DIRECTIONS = {"red":"UP","orange":"UP_RIGHT","yellow":"RIGHT","green":"LEFT","cyan":"DOWN_RIGHT","blue":"DOWN","magenta":"DOWN_LEFT","pink":"UP_LEFT"}
const TINT_GROUP = "swme_preview_tint"
var autoplay_enabled := true
var note_shimmer_enabled := true
var note_color_mode := "multicolor"
var gesture_field_lift := 0.0
var note_lane_drop := 0.0
var background_dim := 0
var background_quality := 3
var background_shrink := 1
var field_character_enabled := true
var tutorial_speed_scale := 1.0
var bpm := 120.0
var note_travel_time := 2.0
var _timing_points: Array = []
var data: Dictionary
var background: Texture2D
var position_seconds := 0.0
var _tweens: Array[Tween] = []
var _notes: Node

static func find_for(n: Node) -> SWMEPreviewState:
	var p := n.get_parent()
	while p != null and not p is SWMEPreviewState:
		p = p.get_parent()
	return p as SWMEPreviewState

func color() -> Color: return Color.WHITE
func has_custom_color() -> bool: return false
func get_raw_playback_position() -> float: return position_seconds
func get_playback_position() -> float: return position_seconds
func get_player_time(_player: AudioStreamPlayer) -> float: return position_seconds
func get_calibration_offset_ms() -> float: return 0.0
func is_playing() -> bool: return position_seconds >= 0.0
func is_in_lead_in() -> bool: return position_seconds < 0.0
func is_in_audio_tail() -> bool: return false
func ticks() -> int: return 100000 + int(position_seconds * 1000.0)

func live_notes() -> Array:
	var result := []
	if _notes:
		for n in _notes.get_children():
			if n.is_in_group("active_notes") and not n.is_queued_for_deletion() and not n.is_finished:
				result.append(n)
	return result

func animate(owner: Node) -> Tween:
	var t := owner.create_tween()
	t.pause()
	_tweens.append(t)
	return t

func advance_animations(dt: float) -> void:
	for i in range(_tweens.size()-1, -1, -1):
		var t := _tweens[i]
		if not t.is_valid() or not t.custom_step(dt):
			if t.is_valid(): t.kill()
			_tweens.remove_at(i)

func clear_animations() -> void:
	for t in _tweens:
		if t.is_valid(): t.kill()
	_tweens.clear()

func load_track_info(chart: Dictionary) -> void:
	bpm = chart.get("bpm",120.0)
	note_travel_time = float(chart.get("noteTravelTime",2000)) / 1000.0
	_load_timing_points(chart)

# Timing segments and combo multipliers from Swipetava's Rhythm service.
func _load_timing_points(data: Dictionary) -> void:
	var points: Array = []
	var raw_timing = data.get("timing", null)
	if raw_timing is Array:
		for p in raw_timing:
			if not (p is Dictionary) or not p.has("time") or not p.has("bpm"):
				push_warning("Чарт: точка сетки пропущена — нет time/bpm: " + str(p))
				continue
			points.append({
				"time": maxf(float(p["time"]), 0.0),
				"bpm": maxf(float(p["bpm"]), 0.001),
			})
		points.sort_custom(func(a, b): return a["time"] < b["time"])
	if points.is_empty():
		points.append({"time": maxf(float(data.get("gridOffset", 0.0)), 0.0), "bpm": maxf(bpm, 0.001)})
	_timing_points = points
	bpm = float(_timing_points[0]["bpm"])


func get_beat_count_at(t: float) -> float:
	var first_time: float = float(_timing_points[0]["time"])
	if t <= first_time:
		return (t - first_time) / _point_beat_duration(0)
	var beats: float = 0.0
	for i in _timing_points.size():
		var seg_start: float = float(_timing_points[i]["time"])
		var seg_end: float = INF
		if i + 1 < _timing_points.size():
			seg_end = float(_timing_points[i + 1]["time"])
		if t <= seg_start:
			break
		beats += (minf(t, seg_end) - seg_start) / _point_beat_duration(i)
		if t <= seg_end:
			break
	return beats


func get_beat_phase(t: float, cycle_beats: float = 1.0) -> float:
	return fposmod(get_beat_count_at(t) / maxf(cycle_beats, 0.001), 1.0)


func get_beat_cycle_index(t: float, cycle_beats: float = 1.0) -> int:
	return int(floor(get_beat_count_at(t) / maxf(cycle_beats, 0.001)))


func _point_beat_duration(index: int) -> float:
	return 60.0 / maxf(float(_timing_points[index]["bpm"]), 0.001)


func get_combo_multiplier(current_combo: int) -> int:
	var multiplier := 1
	for threshold in COMBO_THRESHOLDS:
		if current_combo < threshold:
			break
		multiplier += 1
	return multiplier


func get_perfect_score(note_count: int, score_per_note: int) -> int:
	# A hit uses the combo before that hit increments the counter.
	var units := maxi(note_count, 0)
	for threshold in COMBO_THRESHOLDS:
		units += maxi(note_count - threshold, 0)
	return units * score_per_note


func get_bpm() -> float:
	return bpm


func get_beat_duration() -> float:
	return 60.0 / max(bpm, 0.001)


func get_note_travel_time() -> float:
	return note_travel_time
