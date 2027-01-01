extends RefCounted
## Authority only. Track sections change at respawns, never at pauses.
signal sampled(point: Dictionary)
const INTERVAL := 12
var _meters := 0.0
var _cut := 0
var _last_cut := -1

func cut(tick: int) -> void:
	if tick > _last_cut:
		_last_cut = tick
		_cut += 1

func mm() -> int:
	return roundi(_meters * 1000.0)

func step(tick: int, frame: Dictionary, segment: String) -> Dictionary:
	_meters += absf(frame.speed) / 60.0
	if tick % INTERVAL != 0:
		return {}
	var p: Vector3 = frame.position
	var point := {"tick":tick, "pos":[p.x,p.y,p.z], "speed":frame.speed,
		"heading":frame.heading, "pitch":frame.pitch, "roll":frame.roll,
		"surface":frame.surface, "segment":segment, "cut":_cut, "combo":null, "sync":null}
	sampled.emit(point.duplicate(true))
	return point
