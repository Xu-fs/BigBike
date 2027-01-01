extends SceneTree
const Receiver = preload("res://net/ride_receiver.gd")
const Events = preload("res://ride/ride_events.gd")
const Store = preload("res://ride/profile_store.gd")
const Room = preload("res://session.gd")
const LEGACY := ["progress.json","practice-v1.json","course-results-v1.json","presentation.cfg"]
const Recorder = preload("res://ride/ride_recorder.gd")
var failed := false
var now := 0
var base := ""
var saves := []

class BadDisk extends Store:
	var fail := true

	func _replace(temp: String, target: String) -> Error:
		if fail and target.ends_with("player-profile.json"):
			return ERR_FILE_CANT_WRITE
		return super._replace(temp,target)

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	base = OS.get_environment("BB_QA_DIR").replace("\\","/")
	if not base.is_absolute_path() or "://" in base:
		check(false,"requires isolated BB_QA_DIR")
	else:
		test_save_boundaries_and_rejoin()
		test_rematch_and_exit()
		test_restart_and_queue_failure()
		test_failed_close_then_rematch()
		test_guest_disconnect_during_open()
		test_guest_authority_timeout()
		test_expired_guest_not_recoverable()
		test_path_per_run()
		test_session_isolation()
	if not failed:
		print("PASS b_lifecycle")
	quit(int(failed))

func clock() -> int:
	return now

func index_at(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path.path_join("ride-history/index.json"))).runs

func start(rx: Receiver, seats := [2,1]) -> Events:
	var events := Events.new()
	events.begin({"seats":seats,"config":"test","mode":0,"practice":true,"assist":1,"key":"SECRET"})
	var head := events.summary()
	head.packet = "SECRET"
	check(rx.open_run(head,false),"accepted opening")
	return events

func test_save_boundaries_and_rejoin() -> void:
	var path := base.path_join("boundary")
	var rx := Receiver.new()
	var rec := Recorder.new()
	rec.clock = clock
	check(rec.attach(rx,path) == OK,"attach")
	rec.store.saved.connect(func(revision,err,_us): saves.append([revision,err]))
	now = 25000
	start(rx)
	check(rec.profile.snapshot().revision == 0,"seat required")
	rec.bind_seat(0,[2,1])
	var events := start(rx)
	var id: String = events.summary().run_id
	var row := events.append(1,"stroke",1,{"rescue":true,"ticket":"SECRET"})
	row.address = "SECRET"
	rx.push_batch([row])
	check(rec.profile.snapshot().totals.rescues == 0,"details alone give no credit")
	rx.update(events.summary())
	rec.tick(now+14999)
	rec.store.drain()
	check(saves.is_empty(),"no early flush")
	rec.tick(now+15000)
	rec.store.drain()
	check(saves == [[2,OK]],"15 s from opening")
	rec.tick(now+30000)
	rec.store.drain()
	check(saves.size() == 1,"unchanged interval")
	rx.push_batch([events.append(12,"checkpoint",-1,{})])
	rec.store.drain()
	check(saves.size() == 1,"checkpoint awaits confirmed total")
	rx.update(events.summary())
	rec.store.drain()
	check(saves.size() == 2 and saves.back() == [3,OK],"one checkpoint flush")
	var point := {"run_id":id,"tick":24,"pos":[1,2,3],"speed":1,"heading":0,"pitch":0,"roll":0,
		"segment":"park","surface":0,"cut":0,"packet":"SECRET"}
	rx.push_trace([point])
	rec.suspend_run(90000)
	rec.suspend_run(100000)
	rec.store.drain()
	var saved: Dictionary = index_at(path)[id]
	check(saved.reserved and saved.gaps.size() == 1 and saves.size() == 3,"pause once, late detail and gap")
	rec.tick(89999)
	rec.resume_run("wrong")
	check(rec.profile.snapshot().cursor.status == "active","one ms before expiry")
	rec.resume_run(id)
	rec.tick(90000)
	rx.open_run(events.summary(),true)
	var back: Dictionary = rec.profile.snapshot().cursor
	check(back.run_id == id and back.rescues == 1 and back.status == "active","same rescue")
	rec.suspend_run(120000)
	rec.suspend_run(130000)
	rec.tick(120000)
	var doc: Dictionary = rec.profile.snapshot()
	check(doc.cursor.status == "incomplete" and doc.totals.finishes == 0,"expiry")
	check(rec.shutdown() == OK and not index_at(path)[id].reserved,"exit drained")
	var dir := path.path_join("ride-history").path_join(id)
	for name in DirAccess.get_files_at(dir):
		check("SECRET" not in FileAccess.get_file_as_string(dir.path_join(name)),"no secrets "+name)

func test_rematch_and_exit() -> void:
	var path := base.path_join("rematch")
	var rx := Receiver.new()
	var rec := Recorder.new()
	check(rec.attach(rx,path) == OK,"rematch attach")
	rec.bind_seat(1,[2,1])
	var events := start(rx)
	var first := events.summary()
	rx.push_batch([events.append(1,"stroke",0,{}),events.append(2,"stroke",1,{"rescue":true})])
	rx.update(events.summary())
	var closed := events.summary()
	closed.status = "finished"
	rx.reconcile(closed)
	rx.reconcile(closed)
	var drill := start(rx)
	rx.push_batch([drill.append(20,"drill",-1,{"passed":false})])
	rx.reconcile(drill.summary())
	var old := start(rx)
	rx.push_batch([old.append(1,"release",0,{})])
	var next := start(rx)
	rec.shutdown()
	var data := index_at(path)
	check(data.size() == 4 and data[first.run_id].summary.status == "finished","same-seq finish once")
	check(data[drill.summary().run_id].summary.status == "drill","failed drill")
	check(data[old.summary().run_id].summary.status == "incomplete" and data[old.summary().run_id].summary.seq == 1,
		"next opening closes only confirmed totals")
	check(data[next.summary().run_id].summary.status == "incomplete","normal exit")
	for id in data:
		var blocks: Array = data[id].blocks
		check(not blocks.is_empty(),"every run has its own start")
		for name in blocks:
			var rows: Array = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("ride-history").path_join(id).path_join(name)))
			check(rows.front().run_id == id and rows.back().run_id == id,"separate batches")
	var reopened := Recorder.new()
	check(reopened.attach(Receiver.new(),path) == OK,"reopen after queued writes")
	var totals: Dictionary = reopened.profile.snapshot().totals
	check(totals.finishes == 1 and totals.valid == 1 and totals.rescues == 0,"guest owns left leg")
	check(reopened.shutdown() == OK,"closed profile stays closed")

func test_restart_and_queue_failure() -> void:
	var path := base.path_join("restart")
	var rx := Receiver.new()
	var rec := Recorder.new()
	var disk := BadDisk.new()
	rec.clock = clock
	rec.store = disk
	check(rec.attach(rx,path) == OK,"fault setup")
	rec.bind_seat(0,[2,1])
	var events := start(rx)
	rx.push_batch([events.append(10,"stroke",1,{"rescue":true})])
	rx.update(events.summary())
	rec.suspend_run(70000)
	check(disk.drain() == ERR_FILE_CANT_WRITE and disk.is_dirty() and rec.saved_revision == 0,"failed async save pending")
	disk.fail = false
	rec.tick(65000)
	check(disk.drain() == OK and not disk.is_dirty() and rec.saved_revision == 2,"retry idle")
	# Simulate a process disappearing after only the active revision was committed.
	disk.close()
	var reopened := Recorder.new()
	check(reopened.attach(Receiver.new(),path) == OK,"reopen active")
	var doc: Dictionary = reopened.profile.snapshot()
	check(doc.cursor.status == "incomplete" and doc.totals.rescues == 1 and doc.totals.finishes == 0,"recover active")
	check(reopened.shutdown() == OK and index_at(path)[doc.cursor.run_id].summary.status == "incomplete","repair history")

func test_failed_close_then_rematch() -> void:
	var path := base.path_join("failed-close")
	var rx := Receiver.new()
	var rec := Recorder.new()
	var disk := BadDisk.new()
	rec.store = disk
	rec.clock = clock
	var messages := []
	rec.warning.connect(messages.append)
	check(rec.attach(rx,path) == OK,"attach failing store")
	rec.bind_seat(0,[2,1])
	var first := start(rx)
	var head := first.summary()
	head.status = "finished"
	rx.reconcile(head)
	check(disk.drain() == ERR_FILE_CANT_WRITE and not messages.is_empty(),"async failure reported")
	var second := start(rx)
	rx.push_batch([second.append(9,"stroke",1,{"rescue":true})])
	rx.update(second.summary())
	disk.fail = false
	rec.tick(now + Recorder.PERIOD)
	check(disk.drain() == OK and rec.saved_revision == 4,"failed close before queued next ride")
	check(rec.profile.snapshot().cursor.run_id == second.summary().run_id,"older completion cannot replace live cursor")
	check(rec.shutdown() == OK,"queued rematch shutdown")
	var data := index_at(path)
	check(data[head.run_id].summary.status == "finished" and data[second.summary().run_id].summary.rescues == [0.0,1.0],
		"both queued runs survived")

func test_guest_disconnect_during_open() -> void:
	OS.set_environment("BB_QA_DIR",base.path_join("guest"))
	var room := Room.new()
	root.add_child(room)
	room._begin(false,"127.0.0.1")
	room.state = Room.State.CONNECTING
	room._ticket("SECRET")
	room._sync(Room.State.COUNTDOWN,[2,1],[true,true],[false,false],1,0,-1,0,2)
	# The reliable opening precedes the host's RUNNING sync. Attempt is still 0.
	var events := start(room.ride_sync.receiver)
	var id: String = events.summary().run_id
	room._lost()
	var rec := room.recorder
	check(rec.profile.snapshot().cursor.status == "active" and room.resume_key == "SECRET","retain opening on disconnect")
	room.state = Room.State.CONNECTING
	room._ticket("SECRET")
	room._sync(Room.State.LOBBY,[2,1],[false,false],[false,false],0,0,-1,1,2,true)
	room._restore({"attempt":1,"tick":0,"down":[false,false],"count":0,"last":-1})
	rec.tick(Time.get_ticks_msec() + Room.RESERVE_MS + 1)
	room.ride_sync.receiver.push_batch([events.append(4,"stroke",0,{"rescue":true})])
	room.ride_sync.receiver.update(events.summary())
	check(rec.profile.snapshot().cursor.run_id == id and rec.profile.snapshot().totals.rescues == 1,
		"restored opening keeps original guest leg")
	room.sample = {} # Synthetic restore frame is not a progress record.
	room._lost()
	room.state = Room.State.CONNECTING
	room._reject(Room.EXPIRED)
	check(rec.profile.snapshot().cursor.status == "incomplete" and room.resume_key.is_empty(),"guest expiry")
	room.free()
	OS.set_environment("BB_QA_DIR",base)

func guest_room(folder: String) -> Room:
	OS.set_environment("BB_QA_DIR",base.path_join(folder))
	var room := Room.new()
	root.add_child(room)
	room._begin(false,"127.0.0.1")
	room.state = Room.State.CONNECTING
	room._ticket("ORIGINAL")
	room._sync(Room.State.RUNNING,[2,1],[true,true],[false,false],0,0,-1,1,2)
	return room

func restore_guest(room: Room, ticket := "ORIGINAL", seats := [2,1]) -> void:
	if not ticket.is_empty():
		room._ticket(ticket)
	room._sync(Room.State.LOBBY,seats,[false,false],[false,false],0,0,-1,1,2,true)
	room._restore({"attempt":1,"tick":1,"down":[false,false],"count":0,"last":-1})
	room.sample = {}

func test_guest_authority_timeout() -> void:
	for late in [false,true]:
		var label := "late retry" if late else "slow restore"
		var room := guest_room(label)
		var rx := room.ride_sync.receiver
		var rec := room.recorder
		if late:
			var prior := start(rx).summary()
			prior.status = "finished"
			rx.reconcile(prior)
		var events := start(rx)
		var id: String = events.summary().run_id
		rx.push_batch([events.append(4,"stroke",0,{"rescue":true})])
		rx.update(events.summary())
		room._lost()
		# Host detects the disconnect later, or accepts before its deadline but
		# the guest receives the authoritative restoration after its own timer.
		if not late:
			room.state = Room.State.CONNECTING
			room._ticket("ORIGINAL")
		rec.tick(Time.get_ticks_msec() + Room.RESERVE_MS + 1)
		var expired := rec.profile.snapshot()
		check(expired.cursor.status == "incomplete" and expired.totals.rescues == 1,"local expiry "+label)
		room.state = Room.State.CONNECTING
		restore_guest(room,"ORIGINAL" if late else "")
		var resumed := rec.profile.snapshot()
		check(resumed.cursor.status == "active" and resumed.revision > expired.revision
			and resumed.totals == expired.totals,"authority resumes "+label)
		rx.push_batch([events.append(10,"stroke",0,{}), events.append(30,"finish",-1,{})])
		rx.reconcile(events.summary())
		rx.reconcile(events.summary())
		var doc := rec.profile.snapshot()
		check(doc.cursor.run_id == id and doc.totals.valid == 2 and doc.totals.rescues == 1
			and doc.totals.finishes == 1 + int(late) and doc.totals.ticks == 30,"post-expiry terminal "+label)
		room.free()
		var row: Dictionary = index_at(Recorder.storage_path())[id]
		check(row.summary.status == "finished" and not row.reserved and row.revision == doc.revision,
			"persist recovered finish "+label)
	OS.set_environment("BB_QA_DIR",base)

func test_expired_guest_not_recoverable() -> void:
	for reason in ["rejection","new ticket","wrong seat","no ticket","wrong host","wrong id","new run","restart","exit"]:
		var room := guest_room(reason)
		var rec := room.recorder
		var events := start(room.ride_sync.receiver)
		var id: String = events.summary().run_id
		room._lost()
		rec.tick(Time.get_ticks_msec() + Room.RESERVE_MS + 1)
		var expired := rec.profile.snapshot()
		room.state = Room.State.CONNECTING
		match reason:
			"rejection":
				room._reject(Room.EXPIRED)
				rec.resume_run(id,true)
			"new ticket": restore_guest(room,"DIFFERENT")
			"wrong seat": restore_guest(room,"ORIGINAL",[1,2])
			"no ticket": restore_guest(room,"")
			"wrong host":
				room.retry_address = "127.0.0.2"
				restore_guest(room)
			"wrong id": rec.resume_run("wrong",true)
			"new run":
				var second := start(room.ride_sync.receiver)
				rec.resume_run(id,true)
				check(rec.profile.snapshot().cursor.run_id == second.summary().run_id,"old timeout cannot replace next run")
			"restart":
				room.free()
				room = guest_room(reason)
				rec = room.recorder
				rec.resume_run(id,true)
			"exit":
				room.leave()
				rec.resume_run(id,true)
		if reason != "new run":
			check(rec.profile.snapshot() == expired,"cannot restore after "+reason)
		room.free()
	OS.set_environment("BB_QA_DIR",base)

func test_path_per_run() -> void:
	var room := guest_room("paths")
	var rx := room.ride_sync.receiver
	var first := start(rx)
	room._accept({"attempt":1,"tick":1,"down":[false,false],"count":0,"last":-1,"trail":{"path":["camp","jump"]}})
	room.sample = {}
	var finish := first.summary()
	finish.status = "finished"
	rx.reconcile(finish)
	var second := start(rx)
	room._lost()
	var rec := room.recorder
	check(rec.path.is_empty(),"new opening clears previous guest path before first motion")
	rec.store.drain()
	var runs := index_at(Recorder.storage_path())
	check("camp/jump" in runs[finish.run_id].group and runs[second.summary().run_id].group == "",
		"old finish keeps its branch and paused run has no group")
	var terminal := second.summary()
	terminal.status = "finished"
	rx.reconcile(terminal)
	room.free()
	check("camp/jump" not in index_at(Recorder.storage_path())[terminal.run_id].group,"no cross-run finish branch")
	OS.set_environment("BB_QA_DIR",base)

func test_session_isolation() -> void:
	var home := base.path_join("one")
	var other := base.path_join("two")
	OS.unset_environment("BB_QA_DIR")
	check(Recorder.storage_path().is_empty(),"script without QA directory disabled")
	var disabled := Recorder.new()
	check(disabled.attach(Receiver.new(),base.path_join("unsafe")) == ERR_INVALID_PARAMETER,"missing isolation blocks attach")
	disabled.shutdown()
	for unsafe in ["relative","user://","res://"]:
		OS.set_environment("BB_QA_DIR",unsafe)
		check(Recorder.storage_path().is_empty(),"unsafe QA path disabled")
	OS.set_environment("BB_QA_DIR",home)
	var one_path: String = Recorder.storage_path()
	var room := Room.new()
	root.add_child(room)
	for name in LEGACY:
		var file := FileAccess.open(home.path_join(name),FileAccess.WRITE)
		file.store_string("legacy-"+name)
		file.close()
	room.records.path = ""
	room.start_practice()
	room.act("seat",2)
	room.state = Room.State.RUNNING
	room.spawn("start")
	room.run.events.append(1,"stroke",1,{"rescue":true})
	room.pause_practice()
	room.leave()
	check(room.recorder.profile.snapshot().cursor.status == "incomplete","practice leave")
	OS.set_environment("BB_QA_DIR",other)
	var two_path: String = Recorder.storage_path()
	var second := Room.new()
	root.add_child(second)
	second.records.path = ""
	second.start_practice()
	second.state = Room.State.RUNNING
	second.spawn("start")
	second.run.events.append(1,"stroke",1,{"rescue":true})
	second.free()
	room.free()
	check(one_path != two_path and one_path.begins_with(home) and two_path.begins_with(other),"independent roots")
	for path in [one_path,two_path]:
		var store := Store.new()
		check(store.open_root(path) == OK,"released on scene exit")
		var doc := store.load_latest()
		check(doc.totals.rescues == int(path == one_path) and doc.cursor.seq == 2,"pending exit flushed, no AI credit")
		store.close()
	for name in LEGACY:
		check(FileAccess.get_file_as_bytes(home.path_join(name)) == ("legacy-"+name).to_utf8_buffer(),"legacy untouched "+name)
	OS.set_environment("BB_QA_DIR",base)
