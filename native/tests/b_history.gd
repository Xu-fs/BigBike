extends SceneTree
const Room = preload("res://session.gd")
const Forest = Room.CourseRun.Forest
var failed := false
var rows: Array[Dictionary] = []
var samples: Array[Dictionary] = []

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	await physics_frame
	var room := host()
	check(await test_fixed_clock_and_respawn(room), "fixed clock completed")
	check(test_course_events(), "course events completed")
	check(test_outcomes(), "outcomes completed")
	room.free()
	if not failed:
		print("PASS b_history")
	quit(int(failed))

func host(forest := false) -> Room:
	var room := Room.new()
	if forest:
		room.route = Forest.build()
	root.add_child(room)
	room.server = true
	room.seats.assign([1,2])
	room.state = Room.State.RUNNING
	room.records.path = ""
	room.run.events.recorded.connect(func(row: Dictionary): rows.append(row))
	return room

func select(kind: String) -> Array:
	return rows.filter(func(row: Dictionary): return row.kind == kind)

func vote(room: Room) -> void:
	for i in 2:
		room._apply(i,"reset",1,10,room.attempt)

func test_fixed_clock_and_respawn(room: Room) -> bool:
	var ground := Room.Park.new()
	root.add_child(ground)
	room.run.history.sampled.connect(func(point: Dictionary): samples.append(point))
	room.spawn("start")
	# Drive the real session on the physics clock with prescribed poses and speeds.
	for tick in range(1,3601):
		var bike := room.bike
		bike.set_physics_process(tick >= 1669 and tick < 1800)
		bike.place(0, 2.0 if tick <= 1800 else -2.0, 0, true)
		bike.position.x = 0 if tick <= 1800 else 100
		bike.loads.fill(400)
		if tick == 1669:
			room._apply(0,"pedal",1000,1,room.attempt)
		if tick == 1800:
			room._apply(1,"pedal",1000,1,room.attempt)
			vote(room)
		await physics_frame
		if tick == 1800:
			room._pause()
			for i in 5:
				await physics_frame
			check(room.run.events.summary().tick == 1800 and samples.size() == 150, "pause clock")
			room._resume()
			room.state = Room.State.RUNNING
	var total := room.run.events.summary()
	check(samples.size() == 300 and samples[0].tick == 12 and samples[-1].tick == 3600, "5 Hz")
	var cuts := 0
	for i in samples.size():
		var point := samples[i]
		check(point.tick == 12*(i+1) and point.speed == (2.0 if i < 150 else -2.0), "sample timing")
		check(point.segment == "park" and point.pos[0] == (0 if i < 150 else 100)
			and point.combo == null and point.sync == null and point.has_all(["heading","pitch","roll","surface"]), "pose")
		if i and point.cut != samples[i-1].cut:
			cuts += 1
	check(total.tick == 3600 and total.mm == 120000 and cuts == 1, "no teleport")
	check(select("danger").size() == 1 and select("danger")[0].tick == 1758
		and total.rescues == [0,1] and total.best == 2, "warning and rescue before reset")
	check(total.retries == 1 and select("stroke").size() == 2 and select("retry").size() == 1
		and select("stroke")[1].tick == 1800 and select("retry")[0].tick == 1800
		and select("stroke")[1].seq < select("retry")[0].seq and total.streak == 0, "same step retry")
	var trace := rows.map(func(row: Dictionary):
		return {"tick":row.tick,"kind":row.kind,"leg":row.leg,"seq":row.seq})
	print("B_TRACE ", JSON.stringify({"events":trace,"samples":samples.size()}))
	ground.free()
	return true

func place(room: Room, id: StringName, s: float) -> void:
	var f := room.route.find(id).sample(s)
	room.bike.basis = Basis.looking_at(f.forward, f.up)
	room.bike.position = f.center + f.up * room.bike.cfg.center_height
	room.bike.loads.fill(400)

func ride(room: Room, id: StringName, first: int, last: int) -> void:
	var attempt := room.attempt
	for s in range(first,last+1):
		place(room,id,s)
		room._physics_process(1.0/60)
		if room.attempt != attempt:
			check(false, "unexpected %s at %s %d" % [room.run.reason,id,s])
			return

func test_course_events() -> bool:
	rows.clear()
	var room := host(true)
	var cursor := room.run.trail
	for id in [&"rise",&"bends",&"logs",&"gate"]:
		cursor.completed_m += cursor.current.length_m()
		cursor.current = room.route.find(id)
		cursor.history.append(id)
		room.run.checkpoint += 1
	room.spawn("start")
	for i in 6:
		room.run.events.append(1,"stroke",i%2,{})
	vote(room)
	room._physics_process(1.0/60)
	room.run.timber_phase = 430
	ride(room,&"gate",5,57)
	place(room,&"gate",58)
	var old := room.bike.position
	room._physics_process(1.0/60)
	room.bike.position.x += 4
	room._physics_process(1.0/60)
	room.bike.handling.roll = 1.0
	room._physics_process(1.0/60)
	room.bike.crank.relay = Room.Bike.Crank.FALL_TICKS
	room._physics_process(1.0/60)
	room.run.timber_phase = 0
	ride(room,&"gate",5,floori(cursor.current.length_m()))
	ride(room,Forest.SHORT,1,78)
	place(room,Forest.SHORT,79)
	room.bike.position.y -= 0.8
	room._physics_process(1.0/60)
	var retry := room.run.events.summary()
	var attempts := select("retry")
	check(retry.retries == 6 and retry.falls == 3 and retry.streak == 0 and retry.best == 6, "retry causes")
	check(attempts.map(func(row: Dictionary): return row.data.reason) == ["reset","timber","miss","fall","relay","gap"]
		and attempts[1].pos == [old.x,old.y,old.z] and attempts[-1].data.falls == 3, "old bike and reasons")
	room.bike.frames = 5
	room.bike.loads.fill(0)
	room._physics_process(1.0/60)
	ride(room,Forest.SHORT,5,floori(cursor.current.length_m()))
	ride(room,&"summit",1,6)
	check(select("branch").size() == 1 and select("branch")[0].segment == "jump"
		and select("merge").size() == 1 and select("merge")[0].segment == "summit", "choice and merge")
	var cps := select("checkpoint")
	check(cps.size() == 2 and room.run.events.summary().splits == [cps[0].tick,cps[1].tick], "splits")
	check(select("takeoff").size() == 1 and select("landing").size() == 1
		and select("landing")[0].tick == select("takeoff")[0].tick + 1, "flight ticks")
	room.free()
	return true

func test_outcomes() -> bool:
	rows.clear()
	var room := host()
	room.spawn("start")
	room.run.gate = room.layout.gate_count
	room.bike.place(room.layout.finish+1,6,0,true)
	room.bike.loads.fill(400)
	room._physics_process(1.0/60)
	room._physics_process(1.0/60)
	var full := room.run.events.summary()
	check(full.mm == 100 and full.tick == 1 and select("finish").size() == 1, "one finish before freeze")
	room.free()
	room = host()
	room.practice = true
	room.drill.mode = Room.Drill.RELAY
	room.spawn("start")
	room.bike.crank.streak = Room.Drill.STREAK
	room._physics_process(1.0/60)
	room._physics_process(1.0/60)
	var drill := room.run.events.summary()
	check(drill.status == "drill" and full.status == "finished", "distinct outcomes")
	check(select("drill").size() == 1 and select("finish").size() == 1, "one drill")
	room.free()
	return true
