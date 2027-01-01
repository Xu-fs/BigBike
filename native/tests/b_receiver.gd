extends SceneTree
const Events = preload("res://ride/ride_events.gd")
const Receiver = preload("res://net/ride_receiver.gd")
var failed := false
var receiver: Receiver
var events: Events
var applied := []
var requests := []
var updates := []
var gaps := []
var trace_gaps := []
var samples := []

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check(test_gap_reconcile_and_terminal(), "gap fixture")
	check(test_update_and_repair(), "update fixture")
	check(test_overflow_and_validation(), "overflow fixture")
	check(test_split_resend(), "resend fixture")
	check(test_recovered_overflow(), "overflow catch-up fixture")
	check(test_stale_buffered_row(), "stale buffered row fixture")
	if not failed:
		print("PASS b_receiver")
	quit(int(failed))

func setup() -> void:
	applied.clear()
	requests.clear()
	updates.clear()
	gaps.clear()
	trace_gaps.clear()
	samples.clear()
	receiver = Receiver.new()
	receiver.accepted.connect(func(row): applied.append(row.seq))
	receiver.missing.connect(func(_id, after): requests.append(after))
	receiver.updated.connect(func(head): updates.append(head))
	receiver.gap.connect(func(a,b,track): (trace_gaps if track else gaps).append([a,b]))
	receiver.sampled.connect(func(point): samples.append(point.tick))
	new_run()

func new_run() -> void:
	events = Events.new()
	events.locate("park", 0, Vector3(9,0,0))
	var start := {}
	events.recorded.connect(func(row): start.merge(row), CONNECT_ONE_SHOT)
	events.begin({"seats":[1,2]})
	var open: Dictionary = events.summary()
	open.start = start
	check(receiver.open_run(open, false), "confirmed start")
	check(not receiver.open_run(open, false), "duplicate open")

func point(tick: int) -> Dictionary:
	return {"run_id":events.summary().run_id, "tick":tick, "pos":[1,2,3], "speed":2.0,
		"heading":0, "pitch":0, "roll":0, "surface":0, "segment":"park", "cut":0,
		"combo":null, "sync":null}

func test_gap_reconcile_and_terminal() -> bool:
	setup()
	var old: Dictionary = events.summary()
	var two: Dictionary = events.append(1, "stroke", 0, {})
	var three: Dictionary = events.append(1, "stroke", 1, {})
	for row in [three,three,two]:
		receiver.push_batch([row])
	check(applied == [1,2,3] and requests == [1], "buffer and dedupe")
	for n in range(4,10):
		events.append(n, "release", 1, {})
	check(receiver.reconcile(events.summary()), "repair")
	var ten: Dictionary = events.append(10, "miss", 0, {})
	check(receiver.push_batch([ten]) == 10 and gaps == [[4,9]], "resume at next seq")
	receiver.push_trace([point(12),point(12),point(17),point(48),point(24)])
	check(trace_gaps == [[24,36]] and samples == [12,48], "missing samples stay missing")
	var splits: Array[int] = [12]
	events.update_run(60, 800, 0, splits)
	check(receiver.update(events.summary()), "real totals")
	var final: Dictionary = events.summary()
	final.status = "finished"
	var count := updates.size()
	check(receiver.reconcile(final) and not receiver.reconcile(final), "first terminal same tick")
	receiver.push_trace([point(60)])
	check(updates.size() == count+1 and updates[-1].status == "finished"
		and trace_gaps == [[24,36],[60,60]] and samples == [12,48], "close once")
	new_run()
	check(not receiver.open_run(old,false) and not receiver.open_run(old,true)
		and not receiver.reconcile(final) and receiver.push_batch([two]) == 1,
		"reject old run and late rows")
	check(applied == [1,2,3,10,1], "no invented events")
	return true

func test_update_and_repair() -> bool:
	setup()
	var two: Dictionary = events.append(1, "stroke", 0, {"rescue":true})
	var three: Dictionary = events.append(1, "stroke", 1, {})
	var head: Dictionary = events.summary()
	check(not receiver.update(head) and updates.size() == 1, "hold ahead update")
	head.valid.clear()
	receiver.push_batch([three,two])
	check(requests == [1] and updates[-1].valid == [1,1] and updates[-1].rescues == [1,0],
		"apply detached update after repair")
	var splits: Array[int] = []
	events.update_run(60, 1000, 0, splits)
	check(receiver.open_run(events.summary(),true) and updates[-1].mm == 1000, "coast on resume")
	var stale: Dictionary = events.summary()
	receiver.push_batch([events.append(61, "miss", 1, {})])
	check(receiver.update(events.summary()) and updates[-1].streak == 0 and updates[-1].best == 2,
		"miss resets current streak")
	check(not receiver.reconcile(stale), "no stale summary")
	events.append(62, "release", 0, {})
	var six: Dictionary = events.append(63, "release", 1, {})
	events.append(64, "release", 0, {})
	var repair: Dictionary = events.summary()
	var eight: Dictionary = events.append(65, "release", 1, {})
	receiver.push_batch([eight,six])
	check(receiver.reconcile(repair) and applied == [1,2,3,4,6,8] and gaps == [[5,5],[7,7]],
		"only missing ranges, keep tail")
	events.append(66, "drill", -1, {"passed":false})
	check(receiver.reconcile(events.summary()) and gaps[-1] == [9,9] and updates[-1].status == "drill",
		"terminal before rows")
	check(receiver.push_batch([eight]) == 9, "closed cursor")
	return true

func test_overflow_and_validation() -> bool:
	setup()
	var two: Dictionary = events.append(1, "stroke", 0, {})
	for leg in [-1,2,"1"]:
		var bad := two.duplicate(true)
		bad.leg = leg
		check(receiver.push_batch([bad]) == 1, "reject bad leg")
	for field in ["tick","mm","falls","best","seq","retries"]:
		var invalid: Dictionary = events.summary()
		invalid[field] = -1
		check(not receiver.reconcile(invalid), "negative " + field)
	for pair in [[1],[1,0,0],[1,-1]]:
		var head: Dictionary = events.summary()
		head.valid = pair
		check(not receiver.reconcile(head), "bad counters")
	check(updates.size() == 1 and applied == [1], "invalid inputs do not reach archive")
	for n in range(3,68):
		receiver.push_batch([events.append(n, "release", 0, {})])
	check(requests == [1,-1] and receiver.push_batch([]) == 1, "bounded backlog and full repair")
	check(receiver.reconcile(events.summary()) and gaps == [[2,2],[67,67]]
		and applied.size() == 65, "64 retained and overflow marked")
	var lower: Dictionary = events.summary()
	lower.tick += 1
	lower.valid = [0,0]
	lower.best = 0
	lower.streak = 0
	check(not receiver.update(lower) and updates[-1].valid == [1,0], "no counter rollback")
	return true

func test_split_resend() -> bool:
	setup()
	var two := events.append(1, "stroke", 0, {})
	var three := events.append(2, "release", 0, {})
	var four := events.append(3, "stroke", 1, {})
	var five := events.append(4, "release", 1, {})
	receiver.push_batch([five])
	receiver.update(events.summary())
	for row in [two,three,four]:
		receiver.push_batch([row])
	check(requests == [1] and updates[-1].seq == 5, "one request during split resend")
	var old := events.summary()
	var stale := old.duplicate(true)
	stale.seq += 1
	stale.tick -= 1
	check(not receiver.reconcile(stale) and updates[-1] == old, "higher seq cannot roll back tick")
	var id := events.begin({})
	var foreign := point(12)
	foreign.run_id = "wrong"
	var invalid := point(12)
	invalid.pos = [1,2]
	receiver.push_trace([foreign,invalid])
	check(samples.is_empty(), "no malformed or foreign traces")
	var next := Events.new()
	next.begin({})
	check(not receiver.open_run(next.summary(),true) and not receiver.update(next.summary())
		and updates[-1].run_id == id, "cannot switch on resume or update")
	check(receiver.open_run(next.summary(),false) and applied[-1] == 1, "head only start")
	return true

func test_recovered_overflow() -> bool:
	setup()
	var two := events.append(2, "stroke", 0, {})
	var last := {}
	for n in range(3,68):
		last = events.append(n, "release", 0, {})
		receiver.push_batch([last])
	check(requests == [1,-1] and receiver.push_batch([two,last]) == 67, "catch up before repair")
	var head := events.summary()
	check(receiver.update(head) and not receiver.reconcile(head) and updates.size() == 2,
		"ignore identical repair after ordinary update")
	var lost := events.append(68, "stroke", 1, {})
	var tail := events.append(69, "release", 1, {})
	receiver.push_batch([tail,tail])
	check(requests == [1,-1,67], "request new gap after overflow caught up")
	check(receiver.push_batch([lost]) == 69 and gaps.is_empty(), "lossless after overflow")
	return true

func test_stale_buffered_row() -> bool:
	for summary_first in [false,true]:
		setup()
		var two := events.append(2, "stroke", 0, {})
		var three := events.append(3, "release", 0, {})
		var stale := three.duplicate(true)
		stale.tick = 1
		var four := events.append(4, "stroke", 1, {})
		receiver.push_batch([stale])
		receiver.push_batch([two])
		if summary_first:
			receiver.update(events.summary())
		else:
			receiver.push_batch([four])
		check(requests == [1,2] and applied == [1,2], "retry stale buffered row after " +
			("summary" if summary_first else "later row"))
		receiver.push_batch([three,four])
		check(applied == [1,2,3,4] and requests == [1,2], "accept replacement once")
	return true
