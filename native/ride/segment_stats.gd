extends RefCounted
## One bounded row per checkpoint. Only the authority advances these counters.
const Crank = preload("res://physics/crank.gd")
const STALL_TICKS := 90
const PROGRESS_M := 0.5
var rows: Array[Dictionary] = []
var first_pair := 0
var _last_misses := 0
var _anchor := 0.0
var _slow_ticks := 0

func _row(cp: int) -> Dictionary:
	while rows.size() <= cp:
		rows.append({"ticks":0, "misses":0, "retries":0, "causes":{}, "last_m":0,
			"stall_ticks":0, "stall_m":0, "gate_wait":0, "windows":0, "unlocks":0})
		_slow_ticks = 0
	return rows[cp]

func step(cp: int, tick: int, s: float, crank: Crank, waiting_at_gate: bool) -> void:
	var row := _row(cp)
	row.ticks += 1
	row.misses += crank.misses - _last_misses
	_last_misses = crank.misses
	if first_pair == 0 and crank.streak >= 2:
		first_pair = tick
	if waiting_at_gate:
		row.gate_wait += 1
		_slow_ticks = 0
		return
	if _slow_ticks == 0 or absf(s - _anchor) >= PROGRESS_M:
		_anchor = s
		_slow_ticks = 0
	_slow_ticks += 1
	if _slow_ticks >= STALL_TICKS and _slow_ticks > row.stall_ticks:
		row.stall_ticks = _slow_ticks
		row.stall_m = roundi(_anchor)

func retry(cp: int, cause: String, s: float) -> void:
	_row(cp).retries += 1
	record_cause(cp, cause, s)

func record_cause(cp: int, cause: String, s: float) -> void:
	var row := _row(cp)
	row.causes[cause] = row.causes.get(cause,0) + 1
	row.last_m = roundi(s)
	_last_misses = 0
	_slow_ticks = 0

func summary() -> Dictionary:
	return {"first_pair":first_pair, "segments":rows.duplicate(true)}
