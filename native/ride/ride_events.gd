extends RefCounted
## One instance per CourseRun. Vehicle respawns never reset this sequence.
signal recorded(row: Dictionary)

var _total := {
	"run_id":"", "meta":{}, "seq":0, "tick":0, "mm":0, "valid":[0,0], "rescues":[0,0],
	"streak":0, "best":0, "retries":0, "falls":0, "splits":[], "status":"incomplete"
}
var _segment := ""
var _cp := 0
var _pos := Vector3.ZERO
var _last_leg := -1

func locate(segment: String, cp: int, pos: Vector3) -> void:
	_segment = segment
	_cp = cp
	_pos = pos

func begin(meta: Dictionary) -> String:
	if _total.run_id.is_empty() and _pos.is_finite():
		_total.run_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_total.meta = meta.duplicate(true)
		_total.status = "active"
		append(0, "start", -1, {})
	return _total.run_id

func append(tick: int, kind: String, leg: int, data: Dictionary) -> Dictionary:
	if _total.status != "active" or tick < _total.tick or leg not in [-1,0,1] or not _pos.is_finite():
		return {}
	if kind == "stroke" and leg == -1:
		return {}
	_total.seq += 1
	_total.tick = tick
	match kind:
		"stroke":
			_total.valid[leg] += 1
			if data.get("rescue", false):
				_total.rescues[leg] += 1
			_total.streak = 1 if _last_leg == leg else _total.streak + 1
			_last_leg = leg
			_total.best = maxi(_total.best, _total.streak)
		"miss", "retry":
			if kind == "retry":
				_total.retries += 1
			_total.streak = 0
			_last_leg = -1
		"finish":
			_total.status = "finished"
		"drill":
			_total.status = "drill"
	var row := {"run_id":_total.run_id, "seq":_total.seq, "tick":tick, "kind":kind, "leg":leg,
		"segment":_segment, "cp":_cp, "pos":[_pos.x,_pos.y,_pos.z], "data":data.duplicate(true)}
	recorded.emit(row.duplicate(true))
	return row

func update_run(tick: int, mm: int, falls: int, splits: Array[int]) -> void:
	if _total.status != "active" or tick < _total.tick:
		return
	_total.tick = tick
	_total.mm = mm
	_total.falls = falls
	if splits.size() != _total.splits.size():
		_total.splits = splits.duplicate()

func summary() -> Dictionary:
	return _total.duplicate(true)
