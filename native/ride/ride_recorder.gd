extends RefCounted
## One profile per local Session. The receiver owns event ordering, while only
## its confirmed summaries may advance totals or award a finish.
signal warning(message: String)
const RideReceiver = preload("res://net/ride_receiver.gd")
const Profile = preload("res://ride/player_profile.gd")
const Store = preload("res://ride/profile_store.gd")
const PERIOD := 15000
const META := ["config","route","route_version","practice","mode","seats","assist"]
const DATA := ["rescue","buffered","source","reason","relay","down","from","meters","air_ticks","falls","passed"]

var clock := Time.get_ticks_msec
var profile := Profile.new()
var store := Store.new()
var saved_revision := 0
var path := []
var _receiver: RideReceiver
var _seats := []
var _leg := -1
var _head := {}
var _opening := {}
var _events := []
var _track := []
var _gaps := []
var _checkpoint := 0
var _dirty := false
var _deadline := 0
var _guest_pending := false
var _expired_guest := {}
var _next_save := 0
var _retry_at := 0

static func storage_path() -> String:
	if OS.has_environment("BB_QA_DIR"):
		var qa := OS.get_environment("BB_QA_DIR").replace("\\","/")
		if not qa.is_absolute_path() or "://" in qa or ".." in qa.split("/"):
			return ""
		return qa.path_join("ride-foundation")
	var args := OS.get_cmdline_args()
	if "--bb-field" in OS.get_cmdline_user_args() or "--bb-test" in OS.get_cmdline_user_args() or "--script" in args or "-s" in args \
			or Engine.get_main_loop().get_script() != null:
		return ""
	return "user://"

func attach(receiver: RideReceiver, root_path: String) -> Error:
	if _receiver:
		return ERR_ALREADY_IN_USE
	var allowed := storage_path()
	if allowed.is_empty():
		return ERR_INVALID_PARAMETER
	if allowed != "user://":
		var folder := root_path.replace("\\","/")
		if not folder.begins_with(allowed.get_base_dir() + "/") or ".." in folder.split("/"):
			return ERR_INVALID_PARAMETER
	var err := store.open_root(root_path)
	if err != OK:
		return err
	var doc := store.load_latest()
	err = profile.restore(doc)
	if err != OK:
		store.close()
		return err
	saved_revision = doc.revision
	store.saved.connect(_saved)
	_receiver = receiver
	receiver.accepted.connect(_accepted)
	receiver.updated.connect(_updated)
	receiver.sampled.connect(_sampled)
	receiver.gap.connect(_gap)
	# The previous process cannot reclaim its seat. Use its committed history,
	# not a reconstructed summary made out of this player's personal counters.
	if profile.close_incomplete():
		doc = profile.snapshot()
		store.enqueue(doc,{"run_id":doc.cursor.run_id,"revision":doc.revision,"summary":{}})
	return OK

func bind_seat(index: int, seats: Array) -> void:
	_seats = seats.duplicate()
	_leg = seats[index] - 1 if index in [0,1] and seats in [[1,2],[2,1]] else -1

func has_active_run() -> bool:
	return not _head.is_empty()

# Copy only scalar business fields. Add receiver-validated arrays separately.
static func _fields(value: Dictionary, keys: Array) -> Dictionary:
	var result := {}
	for key in keys:
		if value.has(key) and typeof(value[key]) in [TYPE_INT,TYPE_BOOL,TYPE_FLOAT,TYPE_STRING,TYPE_STRING_NAME]:
			result[key] = value[key]
	return result

func _accepted(row: Dictionary) -> void:
	var event := _fields(row,["run_id","seq","tick","kind","leg","segment","cp"])
	if row.has("pos"):
		event.pos = row.pos
	event.data = _fields(row.data,DATA)
	if event.kind == "start":
		# accepted(start) precedes updated(open). Keep it outside the old batch.
		_opening = event
	elif event.run_id == _head.get("run_id"):
		_events.append(event)
		if event.kind == "checkpoint":
			_checkpoint = event.seq
		_dirty = true

func _updated(head: Dictionary) -> void:
	var opening: bool = head.run_id == _opening.get("run_id")
	if opening:
		close_incomplete()
		# The next guest motion may arrive after a pause or even a close.
		# Do not clear the old path until its own last batch has been queued.
		path = []
	if _leg < 0 or head.meta.get("seats") != _seats or not profile.apply_summary(head,_leg):
		_opening = {}
		return
	if opening:
		_events.append(_opening)
		_opening = {}
		_next_save = clock.call() + PERIOD
	var checkpoint: bool = _checkpoint > 0 and head.seq >= _checkpoint
	if not opening and head.splits.size() > _head.splits.size():
		checkpoint = true
	_head = _fields(head,["run_id","seq","tick","mm","streak","best","retries","falls","status"])
	for key in ["valid","rescues","splits"]:
		_head[key] = head[key]
	_head.meta = _fields(head.meta,META)
	_head.meta.seats = _seats
	_dirty = true
	if head.status != "active":
		_deadline = 0
		_guest_pending = false
		flush("terminal")
		_head = {}
		_checkpoint = 0
	elif checkpoint:
		_checkpoint = 0
		flush("checkpoint")

func _sampled(point: Dictionary) -> void:
	if point.run_id != _head.get("run_id"):
		return
	var item := _fields(point,["run_id","tick","speed","heading","pitch","roll","surface","segment","cut"])
	item.pos = point.pos
	item.combo = null
	item.sync = null
	_track.append(item)
	_dirty = true

func _gap(first: int, last: int, track: bool) -> void:
	if not _head.is_empty():
		_gaps.append({"first":first,"last":last,"track":track})
		_dirty = true

func tick(now_ms: int) -> void:
	if _deadline and now_ms >= _deadline:
		# A guest's timer estimates the host's deadline. Persist incomplete now,
		# but allow a matching host restoration in this process only.
		var candidate := {}
		if _guest_pending:
			var doc := profile.snapshot()
			candidate = {"head":_head.duplicate(),"revision":doc.revision + 1,"last_closed":doc.last_closed}
		close_incomplete()
		_expired_guest = candidate
	if not _head.is_empty() and now_ms >= _next_save:
		_next_save = now_ms + PERIOD
		flush("periodic")
	if _retry_at and now_ms >= _retry_at:
		_retry_at = 0
		# Wake the retained FIFO even after the ride ended, without a new batch.
		store.enqueue(store.load_latest(),{})

func suspend_run(deadline_ms: int, guest_pending := false) -> void:
	if _head.is_empty():
		return
	if deadline_ms > 0 and not _deadline:
		_deadline = deadline_ms
		_guest_pending = guest_pending
		_dirty = true
	flush("pause")

func resume_run(id: String, guest_authorized := false) -> void:
	if not _expired_guest.is_empty():
		if not guest_authorized:
			return
		var candidate := _expired_guest
		_expired_guest = {}
		var doc := profile.snapshot()
		if candidate.head.run_id != id or candidate.head.meta.seats != _seats \
				or doc.revision != candidate.revision or doc.cursor.run_id != id \
				or doc.cursor.status != "incomplete" or doc.cursor.local_leg != _leg:
			return
		# Keep current totals and cursor values. Only the provisional close is
		# superseded, with a strictly newer revision through the same write queue.
		doc.revision += 1
		doc.last_closed = candidate.last_closed
		doc.cursor.status = "active"
		if profile.restore(doc) != OK:
			return
		_head = candidate.head
		_dirty = true
		flush("resume")
		return
	if _deadline and _head.get("run_id") == id:
		if _guest_pending and (not guest_authorized or _head.meta.seats != _seats):
			return
		_deadline = 0
		_guest_pending = false
		_dirty = true
		flush("resume")

func close_incomplete() -> void:
	_guest_pending = false
	_expired_guest = {}
	if not profile.close_incomplete():
		return
	_head.status = "incomplete"
	_deadline = 0
	_dirty = true
	flush("incomplete")
	_head = {}
	_checkpoint = 0

func flush(_reason: String) -> void:
	if not _dirty:
		return
	var doc := profile.snapshot()
	store.enqueue(doc,{"run_id":_head.run_id,"revision":doc.revision,"summary":_head,
		"events":_events,"track":_track,"gaps":_gaps,"reserved":_deadline > 0,"path":path})
	_events.clear()
	_track.clear()
	_gaps.clear()
	_dirty = false

func _saved(revision: int, error: int, _elapsed_usec: int) -> void:
	if error == OK:
		saved_revision = maxi(saved_revision,revision)
		_retry_at = 0
	elif error == ERR_UNAVAILABLE:
		warning.emit("骑行档案版本较新，已停止写入")
	else:
		_retry_at = clock.call() + PERIOD
		warning.emit("骑行档案保存失败，将稍后重试")

func shutdown() -> Error:
	if not _receiver:
		return OK
	_receiver.accepted.disconnect(_accepted)
	_receiver.updated.disconnect(_updated)
	_receiver.sampled.disconnect(_sampled)
	_receiver.gap.disconnect(_gap)
	_receiver = null
	close_incomplete()
	var err := store.drain()
	if err != OK and _retry_at:
		store.enqueue(store.load_latest(),{})
		err = store.drain()
	store.close()
	store.saved.disconnect(_saved)
	return err
