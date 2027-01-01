extends RefCounted
## One receiver survives reconnects and rematches. Only authoritative summaries
## advance the profile. Accepted rows are details, never another source of totals.
signal missing(run_id: String, after_seq: int)
signal accepted(row: Dictionary)
signal updated(head: Dictionary)
signal gap(first: int, last: int, track: bool)
signal sampled(point: Dictionary)

const INTERVAL = preload("res://ride/ride_history.gd").INTERVAL
const LIMIT := 64
const FULL_REPAIR := -1
const PERSONAL := ["stroke","release","miss","danger","lean","brake","crouch"]
const TEAM := ["overlap","checkpoint","branch","merge","takeoff","landing","retry","finish","drill"]

var _seen := {}
var _head := {}
var _seq := 0
var _tick := 0
var _sample_tick := 0
var _pending := {}
var _deferred := {}
var _requested_through := 0
var _repair_through := 0

func open_run(head: Dictionary, resume: bool) -> bool:
	if resume:
		return update(head)
	if not _valid_head(head) or head.status != "active" or head.seq != 1 or head.tick != 0 or _seen.has(head.run_id):
		return false
	if head.mm or head.best or head.retries or head.falls or head.valid != [0,0] or not head.splits.is_empty():
		return false
	# B01 summaries omit the bike position. Prefer the original row whenever
	# available. A summary alone establishes the start without inventing a pose.
	var start := {"run_id":head.run_id, "seq":1, "tick":0, "kind":"start", "leg":-1, "data":{}}
	if head.has("start"):
		if not head.start is Dictionary or not _valid_row(head.start, head.run_id) or head.start.seq != 1:
			return false
		start = head.start.duplicate(true)
	_seen[head.run_id] = true
	_pending.clear()
	_deferred.clear()
	_requested_through = 0
	_repair_through = 0
	_sample_tick = 0
	_head = head.duplicate(true)
	_head.erase("start")
	_accept(start)
	updated.emit(_head.duplicate(true))
	return true

func push_batch(rows: Array) -> int:
	if not _active():
		return _seq
	for row in rows:
		if not row is Dictionary or not _valid_row(row, _head.run_id):
			continue
		if row.seq <= _seq or row.tick < _tick or _pending.has(row.seq):
			continue
		if row.seq == _seq + 1:
			_accept(row.duplicate(true))
			_drain()
		elif _pending.size() < LIMIT:
			_pending[row.seq] = row.duplicate(true)
		elif _seq >= _repair_through:
			# Resent rows can catch up before the repair arrives. Limit suppression
			# to the overflow that triggered it, even if the repair is a duplicate.
			_repair_through = row.seq
			_requested_through = 0
			missing.emit(_head.run_id, FULL_REPAIR)
	_request_gap()
	return _seq

func _accept(row: Dictionary) -> void:
	_seq = row.seq
	_tick = row.tick
	accepted.emit(row)

func _drain() -> void:
	while true:
		if not _deferred.is_empty() and _deferred.seq <= _seq:
			var due := _deferred
			_deferred = {}
			if _current(due):
				_install(due)
		if not _pending.has(_seq + 1):
			break
		var next: Dictionary = _pending[_seq + 1]
		_pending.erase(next.seq)
		if next.tick < _tick:
			# The old request assumed this buffered row was usable.
			_requested_through = 0
			break
		_accept(next)

func _request_gap() -> void:
	# A single reliable resend can span many batches. Do not request the same
	# range again each time the first missing sequence advances by one.
	if _seq < _repair_through or _seq < _requested_through:
		return
	if _pending.is_empty() and _deferred.is_empty():
		return
	_requested_through = _deferred.get("seq", 0)
	if not _pending.is_empty():
		_requested_through = maxi(_requested_through, _pending.keys().max())
	missing.emit(_head.run_id, _seq)

## Ordinary update/resume never skips rows. False includes a queued update.
func update(head: Dictionary) -> bool:
	if not _current(head) or head.status != "active":
		return false
	if head.seq > _seq:
		if _deferred.is_empty() or _advances(head, _deferred):
			_deferred = head.duplicate(true)
		_request_gap()
		return false
	_install(head)
	return true

## Only an explicit repair or terminal summary may cover missing rows.
func reconcile(head: Dictionary) -> bool:
	if not _current(head):
		return false
	var keys := _pending.keys()
	keys.sort()
	for seq in keys:
		if seq > head.seq:
			break
		var row: Dictionary = _pending[seq]
		_pending.erase(seq)
		if row.tick < _tick or row.tick > head.tick:
			continue
		if seq > _seq + 1:
			gap.emit(_seq + 1, seq - 1, false)
		_accept(row)
	if head.seq > _seq:
		gap.emit(_seq + 1, head.seq, false)
	_requested_through = 0
	_repair_through = 0
	if head.status != "active":
		_pending.clear()
		_deferred.clear()
		var last: int = head.tick - head.tick % INTERVAL
		if last > _sample_tick:
			gap.emit(_sample_tick + INTERVAL, last, true)
	_install(head)
	_drain()
	_request_gap()
	return true

func _install(head: Dictionary) -> void:
	_head = head.duplicate(true)
	_seq = head.seq
	_tick = head.tick
	updated.emit(_head.duplicate(true))

func push_trace(points: Array) -> void:
	if not _active():
		return
	for point in points:
		if not point is Dictionary or point.get("run_id") != _head.run_id or not _valid_point(point):
			continue
		if point.tick <= _sample_tick:
			continue
		if point.tick > _sample_tick + INTERVAL:
			gap.emit(_sample_tick + INTERVAL, point.tick - INTERVAL, true)
		_sample_tick = point.tick
		sampled.emit(point.duplicate(true))

func _active() -> bool:
	return _head.get("status") == "active"

func _current(head: Dictionary) -> bool:
	return _active() and _valid_head(head) and head.run_id == _head.run_id and head.meta == _head.meta \
		and head.seq >= _seq and head.tick >= _tick and _advances(head, _head)

func _advances(head: Dictionary, old: Dictionary) -> bool:
	for key in ["seq","tick","mm","best","retries","falls"]:
		if head[key] < old[key]:
			return false
	for leg in 2:
		if head.valid[leg] < old.valid[leg] or head.rescues[leg] < old.rescues[leg]:
			return false
	if head.splits.slice(0, old.splits.size()) != old.splits:
		return false
	return head.seq > old.seq or head.tick > old.tick or head.status != "active"

func _natural(value: Variant) -> bool:
	return value is int and value >= 0

func _finite(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(value)

func _position(pos: Variant) -> bool:
	return pos is Array and pos.size() == 3 and _finite(pos[0]) and _finite(pos[1]) and _finite(pos[2])

func _valid_head(head: Dictionary) -> bool:
	var id: Variant = head.get("run_id")
	if not id is String or id.length() != 32 or id[0] in ["+","-"] or not id.is_valid_hex_number(false):
		return false
	if not head.get("meta") is Dictionary or head.get("status") not in ["active","finished","drill","incomplete"]:
		return false
	if head.meta.has("seats") and head.meta.seats not in [[1,2],[2,1]]:
		return false
	for key in ["seq","tick","mm","streak","best","retries","falls"]:
		if not _natural(head.get(key)):
			return false
	for key in ["valid","rescues"]:
		var counts: Variant = head.get(key)
		if not counts is Array or counts.size() != 2 or not _natural(counts[0]) or not _natural(counts[1]):
			return false
	for leg in 2:
		if head.rescues[leg] > head.valid[leg]:
			return false
	if not head.get("splits") is Array:
		return false
	var previous := 0
	for split in head.splits:
		if not _natural(split) or split <= previous or split > head.tick:
			return false
		previous = split
	return head.seq > 0 and head.streak <= head.best and head.best <= head.valid[0] + head.valid[1]

func _valid_row(row: Dictionary, id: String) -> bool:
	if row.get("run_id") != id or not _natural(row.get("seq")) or not _natural(row.get("tick")):
		return false
	if not row.get("leg") is int or not row.get("data") is Dictionary or not row.get("segment") is String \
			or not _natural(row.get("cp")) or not _position(row.get("pos")):
		return false
	if row.seq == 1:
		return row.get("kind") == "start" and row.tick == 0 and row.leg == -1
	return (row.get("kind") in PERSONAL and row.leg in [0,1]) or (row.get("kind") in TEAM and row.leg == -1)

func _valid_point(point: Dictionary) -> bool:
	for key in ["speed","heading","pitch","roll"]:
		if not _finite(point.get(key)):
			return false
	return _natural(point.get("tick")) and point.tick % INTERVAL == 0 and _position(point.get("pos")) \
		and point.get("segment") is String and _natural(point.get("cut")) and _natural(point.get("surface"))
