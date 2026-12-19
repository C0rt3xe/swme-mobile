class_name SWMEGamePreview
extends SWMEPreviewState
## Insert this scene under a portrait viewport. Drive it from the editor's song clock.
## Map data must be in game units: seconds for time/duration, ms for noteTravelTime.
const GAME := preload("res://swme_preview/node_2d.tscn")
var scene: Node
var manager
var _actors: Array[Node] = []
var _seek_requested := true
var _active := false
var _duration := 0.0
var rate := 1.0

func load_chart(chart: Dictionary, at_seconds: float = 0.0, picture: Texture2D = null) -> void:
	data = chart.duplicate(true)
	background = picture
	_seek_requested = true
	_active = false
	seek(at_seconds)

func set_playing(active: bool) -> void:
	_active = active

func _process(dt: float) -> void:
	if _active: sync_time(position_seconds + dt * rate)

func seek(at_seconds: float) -> void:
	if not is_finite(at_seconds): return
	var t := maxf(0.0, at_seconds)
	if _seek_requested or t < position_seconds or t > position_seconds + 0.65:
		_rebuild(t)
	_advance(t)

func sync_time(song_time: float) -> void:
	if not is_finite(song_time): return
	if song_time < position_seconds and position_seconds-song_time < 0.008: return
	seek(song_time)

func _rebuild(target: float) -> void:
	clear_animations()
	if is_instance_valid(scene):
		remove_child(scene)
		scene.free()
	_notes = null
	_actors.clear()
	scene = GAME.instantiate()
	# Apply the mobile budget before the nested render target first enters the tree.
	if background_shrink > 1:
		var bg := scene.get_node("BackgroundLayer/BgScale") as SubViewportContainer
		bg.stretch_shrink = background_shrink
		var viewport := bg.get_node("BgViewport") as SubViewport
		viewport.disable_3d = true
	add_child(scene)
	manager = scene.get_node("ChartManager")
	_notes = manager._note_container
	manager.prepare()
	if background_shrink > 1:
		var bg_view := manager._background_viewport() as SubViewport
		if bg_view and bg_view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			bg_view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
	_collect(scene)
	# Preserve scene order within equal process priorities.
	for i in range(1, _actors.size()):
		var j := i
		while j > 0 and _actors[j-1].process_priority > _actors[j].process_priority:
			var prior := _actors[j-1]
			_actors[j-1] = _actors[j]
			_actors[j] = prior
			j -= 1
	_seek_requested = false
	position_seconds = -manager._lead_in_duration()
	manager._apply_early_events()
	var start := maxf(position_seconds, target - 1.35)
	if start > position_seconds + 0.02:
		_prime_history(start)
	_step(0.00001)

func _collect(n: Node) -> void:
	if n.has_method("_preview_tick"): _actors.append(n)
	for child in n.get_children(): _collect(child)

func _prime_history(start: float) -> void:
	# Advance sustained effects in order instead of simulating the whole song.
	var m = manager
	while m.next_event_index < m.events_data.size():
		var e: Dictionary = m.events_data[m.next_event_index]
		if float(e.time) >= start: break
		m.next_event_index += 1
		if m._early_applied_events.has(m.next_event_index - 1): continue
		var to := maxf(position_seconds, float(e.time))
		_jump_effects(to)
		m._apply_event(e)
	_jump_effects(start)
	# Keep any long-flight notes and reconstruct the preceding perfect autoplay score.
	var count := 0
	while m.next_note_index < m._spawn_queue.size():
		var note: Dictionary = m._spawn_queue[m.next_note_index]
		if float(note.spawn_at) > start: break
		m.next_note_index += 1
		if float(note.time) >= start:
			m._spawn_note(note, float(note.travel_time))
		else:
			count += 1
	if count > 0:
		m.combo = count
		m.max_combo = count
		var total := get_perfect_score(count, 300)
		m.score = total
		m._set_displayed_score(total)
		m._set_combo_display(count)
		m.judgment_counts[0] = count
		m._judgment_count_labels[0].text = str(count)
		m._accuracy_judged_count = count
		m._add_accuracy_progress(300 * count)

func _jump_effects(to: float) -> void:
	var dt := to - position_seconds
	position_seconds = to
	if dt > 0.0:
		manager._fx_controller._preview_tick(dt)
		advance_animations(dt)

func _advance(target: float) -> void:
	# Bound the number of substeps during large jumps, even with pathological chart metadata.
	var elapsed := target - position_seconds
	if elapsed <= 0.000001: return
	var steps := clampi(ceili(elapsed * 60.0),1,100)
	var dt := elapsed / steps
	for i in steps:
		position_seconds = target - (steps - i - 1) * dt
		_step(dt)

func _step(dt: float) -> void:
	for actor in _actors:
		if is_instance_valid(actor) and not actor.is_queued_for_deletion():
			actor._preview_tick(dt)
	for note in _notes.get_children():
		if not note.is_queued_for_deletion() and not note.is_finished:
			note._preview_tick(dt)
	advance_animations(dt)

func snapshot() -> Dictionary:
	return {"time":position_seconds,"score":manager.score,"combo":manager.combo,
		"notes":live_notes().size(),"events":manager.next_event_index,
		"total":manager.notes_data.size(),"misses":manager.misses}

func _exit_tree() -> void:
	clear_animations()
