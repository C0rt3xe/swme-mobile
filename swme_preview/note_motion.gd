extends RefCounted

const WAVE_HEIGHT := 72.0
const WAVE_CYCLES := 1.5
const WAVE_FADE_IN := 0.10
const WAVE_FADE_OUT := 0.22
const SPIN_TURNS := 2.0
const SPIN_REVEAL_PROGRESS := 0.80
const SPIN_REVEAL_SECONDS := 0.16
const EVENT_FLAGS := {
	"NOTES_WAVE_ON": ["wave", true],
	"NOTES_WAVE_OFF": ["wave", false],
	"NOTES_SPIN_ON": ["spin", true],
	"NOTES_SPIN_OFF": ["spin", false],
}


static func assign_notes(notes: Array, events: Array) -> void:
	var wave := false
	var spin := false
	var event_index := 0
	for note in notes:
		while event_index < events.size() and float(events[event_index]["time"]) <= float(note["time"]) + 1e-9:
			var flag: Array = EVENT_FLAGS.get(str(events[event_index]["type"]), [])
			if not flag.is_empty():
				if flag[0] == "wave":
					wave = flag[1]
				else:
					spin = flag[1]
			event_index += 1
		note["wave"] = wave
		note["spin"] = spin


static func wave_offset(progress: float) -> float:
	var p := clampf(progress, 0.0, 1.0)
	var envelope := smoothstep(0.0, WAVE_FADE_IN, p) * smoothstep(0.0, WAVE_FADE_OUT, 1.0 - p)
	return -WAVE_HEIGHT * sin(TAU * WAVE_CYCLES * p) * envelope


static func spin_rotation(progress: float, travel_seconds: float, reveal_progress: float = SPIN_REVEAL_PROGRESS) -> float:
	var end := maxf(0.25, minf(reveal_progress, 1.0 - SPIN_REVEAL_SECONDS / maxf(travel_seconds, 0.001)))
	var remaining := 1.0 - clampf(progress / end, 0.0, 1.0)
	return -360.0 * SPIN_TURNS * remaining * remaining
