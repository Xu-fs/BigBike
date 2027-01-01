extends SceneTree
const Receiver = preload("res://net/ride_receiver.gd")
const Events = preload("res://ride/ride_events.gd")
const Profile = preload("res://ride/player_profile.gd")
var failed := false
var profile: Profile
var receiver: Receiver

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check(test_restore_and_swap(), "restore fixture")
	check(test_rejections_and_expiry(), "rejections fixture")
	check(test_restore_validation(), "validation fixture")
	check(test_post_restore_delta(), "delta fixture")
	if not failed:
		print("PASS b_profile")
	quit(int(failed))

func setup() -> void:
	profile = Profile.new()
	receiver = Receiver.new()
	receiver.updated.connect(func(head):
		check(profile.apply_summary(head, head.meta.seats[0] - 1), "book confirmed summary"))

func start(seat: int) -> Dictionary:
	var events := Events.new()
	events.begin({"seats":[seat,3-seat]})
	return events.summary()

func ride(head: Dictionary) -> Dictionary:
	var next := head.duplicate(true)
	next.merge({"seq":14, "tick":600, "mm":20000, "valid":[8,5], "rescues":[2,1], "best":9}, true)
	return next

func reload() -> void:
	var saved: Dictionary = profile.snapshot()
	var doc: Dictionary = JSON.parse_string(JSON.stringify(saved))
	profile = Profile.new()
	check(doc.revision is float and profile.restore(doc) == OK, "reload actual JSON")
	doc.totals.valid = 99
	var restored: Dictionary = profile.snapshot()
	check(restored == saved and restored.revision is int and restored.cursor.seq is int
		and restored.totals.ticks is int, "integer fields and no alias")

func test_restore_and_swap() -> bool:
	setup()
	var open := start(2)
	check(receiver.open_run(open, false), "confirmed right seat")
	var head := ride(open)
	check(receiver.reconcile(head), "repair missing rows")
	var first: Dictionary = profile.snapshot().totals
	check(first.valid == 5 and first.rescues == 1, "own leg")
	first.valid = 80
	reload()
	check(not profile.apply_summary(head, 1), "ignore replay after reload")
	head.tick = 660
	head.mm = 21000
	check(receiver.open_run(head, true), "resume while coasting")
	var coast: Dictionary = profile.snapshot().totals
	check(coast.ticks == 660 and coast.mm == 21000, "same seq 20000 to 21000")
	var revision: int = profile.snapshot().revision
	head.status = "finished"
	check(receiver.reconcile(head), "same tick same seq finish")
	var doc: Dictionary = profile.snapshot()
	var closed: Dictionary = doc.totals
	check(doc.last_closed == head.run_id and doc.cursor.status == "finished"
		and doc.revision == revision + 1, "one atomic close")
	reload()
	check(not profile.apply_summary(head, 1) and not profile.apply_summary(open, 1)
		and profile.snapshot() == doc, "closed stays closed")
	var ai := start(1)
	check(receiver.open_run(ai, false), "swap to left")
	ai.merge({"seq":9, "tick":120, "mm":3300, "valid":[3,4], "best":7, "status":"drill"}, true)
	check(receiver.reconcile(ai), "terminal first")
	var after: Dictionary = profile.snapshot().totals
	check(after.valid == 8 and after.rescues == 1, "AI excluded")
	check(after.ticks == 780 and after.mm == 24300 and after.best == 9 and after.finishes == 1,
		"shared distance, max streak, drill")
	setup()
	check(receiver.open_run(open, false), "new incomplete fixture")
	head.status = "incomplete"
	check(receiver.reconcile(head), "authority closed incomplete")
	var incomplete: Dictionary = profile.snapshot().totals
	check(closed.finishes == 1 and incomplete.finishes == 0, "full course only")
	check(incomplete.valid == 5 and incomplete.mm == 21000, "incomplete retains progress")
	return true

func test_rejections_and_expiry() -> bool:
	setup()
	var open := start(2)
	var head := ride(open)
	check(not profile.apply_summary(head, 1), "no mid-run open")
	check(receiver.open_run(open, false) and receiver.reconcile(head), "open for expiry")
	var before: Dictionary = profile.snapshot()
	var other := start(1)
	check(not profile.apply_summary(other, 0), "close before switch")
	head.tick += 1
	for leg in [-1,0,2]:
		check(not profile.apply_summary(head, leg), "invalid or changed leg")
	for patch in [{"tick":599},{"seq":13},{"mm":19999},{"best":8},{"valid":[8,4]},
			{"rescues":[2,0]},{"valid":[]},{"status":"unknown"}]:
		check(not profile.apply_summary(head.merged(patch, true), 1), "bad update " + str(patch))
	check(profile.snapshot() == before, "invalid update atomic")
	reload()
	check(profile.close_incomplete() and not profile.close_incomplete(), "expire only once")
	var expired: Dictionary = profile.snapshot()
	check(expired.totals == before.totals and expired.cursor.status == "incomplete"
		and expired.revision == before.revision + 1, "no unconfirmed finish")
	check(receiver.open_run(other, false), "new run after expiry")
	check(not profile.apply_summary(head, 1), "reject old run")
	return true

func test_restore_validation() -> bool:
	setup()
	check(profile.restore(profile.snapshot()) == OK, "empty v1")
	check(receiver.open_run(start(1), false), "validation start")
	var doc: Dictionary = profile.snapshot()
	check(profile.restore({"version":2.0}) == ERR_UNAVAILABLE, "do not downgrade")
	for key in doc:
		var bad := doc.duplicate(true)
		bad.erase(key)
		check(profile.restore(bad) == ERR_INVALID_DATA, "missing " + key)
	for patch in [{"version":"1"},{"version":true},{"revision":1.5},{"totals":null},{"last_closed":doc.cursor.run_id},
			{"cursor":doc.cursor.merged({"local_leg":2}, true)},
			{"cursor":doc.cursor.merged({"ticks":1}, true)},
			{"totals":doc.totals.merged({"valid":-1}, true)},
			{"totals":doc.totals.merged({"mm":"0"}, true)}]:
		check(profile.restore(doc.merged(patch, true)) == ERR_INVALID_DATA, "invalid " + str(patch))
	check(profile.snapshot() == doc, "invalid restore atomic")
	return true

func test_post_restore_delta() -> bool:
	setup()
	var open := start(2)
	var head := ride(open)
	check(receiver.open_run(open, false) and receiver.reconcile(head), "first confirmed repair")
	reload()
	var doc := profile.snapshot()
	var bad := doc.duplicate(true)
	bad.cursor.valid -= 1
	check(profile.restore(bad) == ERR_INVALID_DATA and profile.snapshot() == doc, "avoid duplicate after corrupt cursor")
	head.merge({"seq":16, "tick":700, "mm":22000, "valid":[9,6], "rescues":[3,2], "best":11}, true)
	check(receiver.reconcile(head), "resume with new personal stroke")
	var next := profile.snapshot()
	check(next.revision == doc.revision + 1 and next.totals.valid == 6 and next.totals.rescues == 2
		and next.totals.best == 11 and next.totals.mm == 22000, "add only new stroke and rescue")
	return true
