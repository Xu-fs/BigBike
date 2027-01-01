extends SceneTree
const Room = preload("res://session.gd")
var failed := false
var rows: Array[Dictionary] = []

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await physics_frame
	var room: Room = current_scene.get_node("Session")
	room.server = true
	room.seats.assign([2, 1])
	room.state = Room.State.RUNNING
	check(await test_relay_edges_and_buffer(room), "relay and buffer completed")
	check(test_duplicate_release(room), "duplicate release completed")
	check(test_edges_and_unload(room), "control edges completed")
	check(test_streak(room), "strict streak completed")
	if not failed:
		print("PASS b_inputs")
	quit(int(failed))

func start(room: Room) -> void:
	rows.clear()
	room._new_run()
	room.run.events.recorded.connect(func(row: Dictionary): rows.append(row))
	room.spawn("start")

func facts(kind: String) -> Array:
	return rows.filter(func(row: Dictionary): return row.kind == kind)

func pedal(room: Room, side: int, seq: int, value := 1000) -> void:
	room._apply(1-side, "pedal", value, seq, room.attempt)

func test_relay_edges_and_buffer(room: Room) -> bool:
	start(room)
	check(room.bike.crank.has_signal("fact") and room.controls.has_signal("fact"), "missing fact")
	pedal(room, 0, 1)
	pedal(room, 0, 1)
	pedal(room, 0, 2, 700)
	for i in 131:
		await physics_frame
	check(room.bike.crank.relay == 131, "last legal frame")
	var warnings := facts("danger")
	var warn_at: int = warnings[0].tick if warnings.size() == 1 else -1
	var p := room.bike.position
	pedal(room, 1, 1)
	pedal(room, 1, 1)
	pedal(room, 1, 2)
	var at131 := room.run.events.summary()
	check(warn_at == 90 and at131.valid == [1,1] and at131.rescues == [0,1], "rescue once")
	check(at131.streak == 2 and at131.best == 2 and rows.back().tick == 132
		and rows.back().pos == [p.x,p.y,p.z], "pending step and live position")
	check(facts("stroke").size() == 2 and facts("miss").is_empty(), "held and duplicate input")
	start(room)
	pedal(room, 0, 1)
	for i in 132:
		await physics_frame
	check(room.bike.crank.relay == 132, "deadline")
	var attempt := room.attempt
	pedal(room, 1, 1)
	await physics_frame
	var at132 := room.run.events.summary()
	check(at132.valid == [1,0] and at132.rescues == [0,0], "late rejected")
	check(room.attempt == attempt+1 and room.run.falls == 1, "only one late fall")
	start(room)
	pedal(room, 0, 1)
	pedal(room, 1, 1)
	for i in 12:
		await physics_frame
	var expired_misses := facts("miss").size()
	check(expired_misses == 1 and facts("miss")[0].data.reason == "expired", "one expiry")
	start(room)
	pedal(room, 0, 1)
	room.bike.crank.angle = PI - 0.01
	pedal(room, 1, 1)
	check(facts("stroke").size() == 1 and facts("miss").is_empty(), "pending undecided")
	for i in 3:
		await physics_frame
	var buffer_hits := facts("stroke").filter(func(row: Dictionary): return row.leg == 1).size()
	var buffered_misses := facts("miss").size()
	check(buffer_hits == 1 and buffered_misses == 0 and expired_misses == 1, "buffer")
	check(buffer_hits == 1 and facts("stroke")[1].tick == 2, "child step tick")
	return true

func test_duplicate_release(room: Room) -> bool:
	start(room)
	pedal(room, 0, 1)
	pedal(room, 1, 1)
	# Scheduled packets have already passed the session's input queue.
	room._scheduled("pedal", 0, 1, room.attempt, 0)
	check(room.pressed == [true,true] and room.bike.crank.pending == 1
		and room.bike.crank.held[1] == 1.0 and facts("release").is_empty()
		and facts("overlap").size() == 1 and facts("miss").is_empty(), "duplicate release ignored")
	room._scheduled("pedal", 0, 2, room.attempt, 0)
	check(room.pressed == [false,true] and room.bike.crank.pending == -1
		and facts("release").size() == 1 and facts("overlap").size() == 2
		and facts("miss").size() == 1, "fresh release accepted")
	return true

func test_edges_and_unload(room: Room) -> bool:
	start(room)
	pedal(room, 0, 1)
	room.run.ride_ticks = 16
	pedal(room, 1, 1)
	for action in ["lean","brake","crouch"]:
		room.controls.apply(room.bike, 0, 2, action, 1, 2)
		room.controls.apply(room.bike, 0, 2, action, 1, 3)
	room.run.ride_ticks = 22
	room.streams[1].applied = 3
	# Here the remote is the left leg. Release it, then pause with the other pedal pending.
	room._release_remote()
	room._pause()
	var overlap_ticks := facts("overlap").map(func(row: Dictionary): return row.tick)
	var auto_misses := facts("miss").size()
	check(overlap_ticks == [17,23] and auto_misses == 0, "overlap and unload")
	var releases := facts("release")
	check(releases.size() == 2 and releases[0].leg == 0 and releases[0].data.source == "auto"
		and releases[1].leg == 1 and releases[1].data.source == "pause", "release sources")
	for action in ["lean","brake","crouch"]:
		var edges := facts(action)
		check(edges.size() == 2 and edges[0].leg == 1 and edges[0].data.down
			and not edges[1].data.down and edges[1].data.source == "pause", action)
	room.state = Room.State.RUNNING
	room._resume()
	check(room.run.events.summary().streak == 1 and facts("release").size() == 2, "resume keeps streak")
	room.seats.assign([1,2])
	start(room)
	room._apply(0,"pedal",1000,1,room.attempt)
	room._apply(1,"pedal",1000,1,room.attempt)
	room._release_remote()
	check(room.bike.crank.pending == -1 and facts("miss").is_empty()
		and room.run.events.summary().streak == 1, "automatic cancellation")
	room._apply(1,"pedal",1000,3,room.attempt)
	var old := room.bike.crank
	room.spawn("reset")
	var end := rows.size()
	old.miss(1, "busy")
	check(rows.size() == end and facts("overlap").size() == 4
		and facts("overlap").back().data.source == "respawn" and facts("miss").is_empty(), "detach and close")
	room.seats.assign([2,1])
	return true

func test_streak(room: Room) -> bool:
	start(room)
	pedal(room, 1, 1)
	pedal(room, 1, 2, 0)
	pedal(room, 0, 1)
	pedal(room, 1, 3)
	pedal(room, 1, 4, 0)
	pedal(room, 0, 2, 0)
	pedal(room, 0, 3)
	var reasons := facts("miss").map(func(row: Dictionary): return row.data.reason)
	check(reasons == ["wrong_leg","cancelled","busy"], "real misses only")
	var events := room.run.events
	check(events.summary().streak == 0 and events.summary().best == 1, "miss breaks streak")
	for side in [0,1,0,0]:
		events.append(2,"stroke",side,{"rescue":false})
	check(events.summary().streak == 1 and events.summary().best == 3, "same leg restarts sequence")
	events.append(2,"retry",-1,{"reason":"reset"})
	check(events.summary().streak == 0 and events.summary().best == 3, "retry keeps record")
	return true
