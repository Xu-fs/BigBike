extends RefCounted
## Apply only RideReceiver.updated summaries. The receiver authenticates the
## start and rejects previously seen run IDs. Rows and samples never add credit.
const VERSION := 1
const MAX_INTEGER := 9007199254740991 # Exact through Godot's JSON number parser.
const ADDITIVE := ["ticks","mm","valid","rescues"]
const STATUSES := ["active","finished","drill","incomplete"]

var _revision := 0
var _totals := {"ticks":0, "mm":0, "valid":0, "rescues":0, "best":0, "finishes":0}
var _cursor := {}
var _last_closed := ""

func apply_summary(head: Dictionary, local_leg: int) -> bool:
	if local_leg not in [0,1] or not _valid_id(head.get("run_id")) or head.run_id == _last_closed:
		return false
	if head.get("status") not in STATUSES or _revision == MAX_INTEGER:
		return false
	for key in ["seq","tick","mm","best"]:
		if not _count(head.get(key)):
			return false
	for key in ["valid","rescues"]:
		var pair: Variant = head.get(key)
		if not pair is Array or pair.size() != 2 or not _count(pair[0]) or not _count(pair[1]):
			return false
	for leg in 2:
		if head.rescues[leg] > head.valid[leg]:
			return false
	if head.best > head.valid[0] + head.valid[1]:
		return false

	var next := {"run_id":head.run_id, "local_leg":local_leg, "seq":head.seq,
		"ticks":head.tick, "mm":head.mm, "valid":head.valid[local_leg],
		"rescues":head.rescues[local_leg], "best":head.best, "status":head.status}
	if _cursor.get("status") != "active":
		if head.status != "active" or head.seq != 1 or head.tick != 0 or head.mm != 0 or head.valid != [0,0]:
			return false
	else:
		if head.run_id != _cursor.run_id or local_leg != _cursor.local_leg:
			return false
		if head.seq < _cursor.seq or head.best < _cursor.best:
			return false
		if head.seq == _cursor.seq and head.tick == _cursor.ticks and head.status == "active":
			return false
		for key in ADDITIVE:
			var delta: int = next[key] - _cursor[key]
			if delta < 0 or _totals[key] + delta > MAX_INTEGER:
				return false
		if head.status == "finished" and _totals.finishes == MAX_INTEGER:
			return false
		for key in ADDITIVE:
			_totals[key] += next[key] - _cursor[key]
		_totals.best = maxi(_totals.best, head.best)
		if head.status == "finished":
			_totals.finishes += 1
		if head.status != "active":
			_last_closed = head.run_id
	_cursor = next
	_revision += 1
	return true

## Exit, recovery expiry or a crash followed by a fresh launch. This closes
## exactly the last confirmed progress, without fabricating a team summary.
func close_incomplete() -> bool:
	if _cursor.get("status") != "active" or _revision == MAX_INTEGER:
		return false
	_cursor.status = "incomplete"
	_last_closed = _cursor.run_id
	_revision += 1
	return true

func snapshot() -> Dictionary:
	return {"version":VERSION, "revision":_revision, "totals":_totals.duplicate(),
		"cursor":_cursor.duplicate(), "last_closed":_last_closed}

func restore(doc: Dictionary) -> Error:
	var version: Variant = doc.get("version")
	if not version is float and not version is int:
		return ERR_INVALID_DATA
	if version > VERSION:
		return ERR_UNAVAILABLE
	if version != VERSION or doc.size() != 5 or not doc.get("last_closed") is String:
		return ERR_INVALID_DATA
	if not doc.get("totals") is Dictionary or not doc.get("cursor") is Dictionary:
		return ERR_INVALID_DATA
	# Validate copies before replacing any live state. JSON numbers arrive as floats.
	var data := doc.duplicate()
	var totals: Dictionary = doc.totals.duplicate()
	var cursor: Dictionary = doc.cursor.duplicate()
	if not _normalize(data, ["revision"]) or totals.size() != _totals.size() or not _normalize(totals, _totals.keys()):
		return ERR_INVALID_DATA
	if totals.rescues > totals.valid or (doc.last_closed != "" and not _valid_id(doc.last_closed)):
		return ERR_INVALID_DATA
	if cursor.is_empty():
		if doc.last_closed != "" or data.revision != 0 or totals.values().max() != 0:
			return ERR_INVALID_DATA
	else:
		if data.revision == 0 or not _valid_cursor(cursor, totals, doc.last_closed):
			return ERR_INVALID_DATA
	_totals = totals
	_cursor = cursor
	_last_closed = doc.last_closed
	_revision = data.revision
	return OK

func _valid_cursor(cursor: Dictionary, totals: Dictionary, last_closed: String) -> bool:
	if cursor.size() != 9 or not _valid_id(cursor.get("run_id")) or cursor.get("status") not in STATUSES:
		return false
	if not _normalize(cursor, ADDITIVE + ["seq","local_leg","best"]):
		return false
	if cursor.seq == 0 or cursor.local_leg > 1 or cursor.rescues > cursor.valid or cursor.best > totals.best:
		return false
	for key in ADDITIVE:
		if cursor[key] > totals[key]:
			return false
		if last_closed.is_empty() and cursor[key] != totals[key]:
			return false
	if last_closed.is_empty() and (totals.best != cursor.best or totals.finishes != 0):
		return false
	if totals.rescues - cursor.rescues > totals.valid - cursor.valid:
		return false
	if cursor.status == "finished" and totals.finishes == 0:
		return false
	return (cursor.status != "active") == (cursor.run_id == last_closed)

func _normalize(fields: Dictionary, keys: Array) -> bool:
	for key in keys:
		var value: Variant = fields.get(key)
		if value is float and value >= 0 and value <= MAX_INTEGER and floorf(value) == value:
			fields[key] = int(value)
		elif not _count(value):
			return false
	return true

func _count(value: Variant) -> bool:
	return value is int and value >= 0 and value <= MAX_INTEGER

func _valid_id(value: Variant) -> bool:
	return value is String and value.length() == 32 and value[0] not in ["+","-"] and value.is_valid_hex_number(false)
