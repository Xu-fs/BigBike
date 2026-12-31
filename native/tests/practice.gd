extends SceneTree

const Room = preload("res://session.gd")
const Line = preload("res://ride/riding_line.gd")
const Drill = Room.Drill
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)

func launch(room: Room) -> void:
	room.act("ready", 1)
	check(room.countdown == 3, "both ready")
	for i in 3:
		room.tick_at = 0
		room._process(0)
	check(room.state == Room.State.RUNNING, "practice countdown")

func run() -> void:
	root.add_child(Room.Park.new())
	var room := Room.new()
	room.records.path = "" # In-memory profile. Never read or write a player's records.
	root.add_child(room)
	await physics_frame
	room.start_practice()
	check(room.practice and room.guest == 0 and room.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "offline")
	room.act("seat", 2)
	room.act("seat", 1)
	room.act("assist", 1)
	check(room.seats == [1,2] and room.ready_flags == [false,true], "seat swap and assist")
	launch(room)
	for tick in 90:
		await physics_frame
	check(room.strokes == 0 and room.bike.crank.attempts == [0,0], "AI cannot pedal the human leg")
	room.act("pedal", 1000)
	for tick in 160:
		await physics_frame
	check(room.sample.valid == [1,1] and room.strokes == 2, "no auto repeat for held input")
	check(room.streams[1].applied > 0 and room.bike.crank.serial[1] > 0, "AI used normal input queue")
	room.act("brake", 1)
	await physics_frame
	check(room.bike.brakes == [true,true], "brake together")
	var velocity := room.bike.linear_velocity
	room.pause_practice()
	var frozen := room.bike.position
	room.act("seat", 2)
	for tick in 30:
		await physics_frame
	check(room.paused and room.seats == [1,2] and room.bike.position == frozen, "pause locks position and seats")
	check(not room.pressed.has(true) and not room.bike.brakes.has(true), "clear held keys")
	launch(room)
	check(not room.paused and room.attempt == 2, "resume")
	check(velocity.length() > 0.5 and room.bike.linear_velocity.is_equal_approx(velocity), "preserve momentum")
	room.act("reset", 1)
	var previous_time := room.drill.ticks
	for tick in 5:
		await physics_frame
	check(room.drill.ticks > previous_time, "full timer survives reset")
	check(room.sample.attempt == 3 and room.strokes == 0 and room.sample.votes == 0, "AI votes once")
	room.leave()
	await restart_after_timeout(room)
	for side in 2:
		room.start_practice()
		room.act("seat", side+1)
		launch(room)
		await ride(room, side)
		room.repeat_practice()
		check(room.state == Room.State.LOBBY and room.seats[0] == side+1 and room.settlements == 0, "replay")
		check(not room.bike and room.sample.is_empty() and room.run.gate == 0, "clean practice run")
		room.leave()
		check(not room.practice and not room.server and room.seats == [0,0], "clean exit")
		for mode in [Drill.RELAY, Drill.TURN, Drill.STOP, Drill.JUMP]:
			await exercise(room, side, mode, true)
		for mode in [Drill.STOP, Drill.JUMP]:
			await exercise(room, side, mode, false)
		await exercise(room, side, Drill.TURN, true, 1)
	quit(int(failed))

func restart_after_timeout(room: Room) -> void:
	room.start_practice()
	room.act("seat", 2)
	launch(room)
	for i in 320:
		await physics_frame
	check(room.waiting_for_restart and room.attempt == 2 and room.run.falls == 1,
		"no repeated falls while learner waits")
	var ticks := room.run.ride_ticks
	room.pause_practice()
	launch(room)
	for i in 10:
		await physics_frame
	check(room.bike.freeze and room.run.ride_ticks == ticks and room.run.retries == 1,
		"resume preserves restart and does not add retries")
	room.act("pedal", 1000)
	room.act("pedal", 700)
	await physics_frame
	check(room.waiting_for_restart and room.strokes == 0, "restart waits for full release")
	room.act("pedal", 0)
	for i in 85:
		await physics_frame
	check(not room.waiting_for_restart and room.sample.valid == [1,0] and room.strokes == 1,
		"restart tap is not a stroke")
	room.act("pedal", 1000)
	await physics_frame
	check(room.sample.valid == [1,1] and room.run.falls == 1, "human can take over")
	room.leave()

func ride(room: Room, side: int) -> void:
	var prior := {}
	for tick in 4800:
		var f := room.sample
		if f.done or f.attempt > 1:
			break
		# Replay only the human's controls. The other side is owned by the real partner.
		var cmd := Line.command(f, side, room.layout, prior.get("pedal",0) > 0)
		for action in cmd:
			if prior.get(action, 0) != cmd[action]:
				room.act(action, cmd[action])
		prior = cmd
		await physics_frame
	var end := room.sample
	print("practice side=",side," ticks=",end.tick," gate=",end.gate," wet=",end.wet_stop,
		" jumps=",end.jumps," valid=",end.valid," settled=",room.settlements)
	check(end.done and end.gate == room.layout.gate_count and end.wet_stop and end.jumps > 0, "full park")
	check(end.valid.min() > 10 and end.attempt == 1 and end.falls == 0, "both legs powered")
	room.act("reset", 1)
	await physics_frame
	check(room.settlements == 1 and room.bike.freeze, "one settlement")
	var record := room.records.lookup(Drill.FULL, side+1, room.assist)
	check(record.get("wins") == 1 and record.get("best") == room.drill.ticks, "full result once")

func exercise(room: Room, side: int, mode: int, correct: bool, assist := 2) -> void:
	room.start_practice()
	room.cycle_drill(-1)
	check(room.drill.mode == Drill.JUMP, "wrap selector")
	room.cycle_drill(1)
	for i in mode:
		room.cycle_drill(1)
	room.act("seat", side+1)
	room.act("assist", assist)
	var before := room.records.lookup(mode, side+1, assist)
	launch(room)
	var cp: int = [0, 0, side, 2, 3][mode]
	check(room.run.checkpoint == cp and room.sample.meters == room.layout.spawn_distance(cp), "drill spawn")
	room.act("reset", 1)
	await physics_frame
	check(room.run.checkpoint == cp and room.drill.ticks == 0, "retry drill")
	var prior := {}
	for tick in 2400:
		var f := room.sample
		if f.done or f.attempt > 3:
			break
		if tick == 20:
			room.pause_practice()
			room.cycle_drill(1)
			check(room.drill.mode == mode, "pause locks drill")
			# Keep this run continuous for the line replay, including held input changes.
			launch(room)
			prior.clear()
		var cmd := Line.command(f, side, room.layout, prior.get("pedal",0) > 0, correct)
		if mode == Drill.TURN and assist == 2:
			cmd.lean = 1
		if not correct:
			cmd.crouch = 0
		for action in cmd:
			if prior.get(action, 0) != cmd[action]:
				room.act(action, cmd[action])
		prior = cmd
		await physics_frame
	print("drill=",mode," leg=",side," expected=",correct," result=",room.drill.result,
		" ticks=",room.drill.ticks," m=",room.sample.meters," gate=",room.run.gate)
	check(room.sample.done and room.drill.passed == correct and room.settlements == 1, "drill result")
	check(not room.drill.result.is_empty(), "actionable result")
	var after := room.records.lookup(mode, side+1, assist)
	check(after.get("wins", 0) == before.get("wins", 0) + int(correct), "only passes count")
	if not correct:
		check(after == before, "failed drill preserves best")
	room.repeat_practice()
	check(room.drill.mode == mode and room.drill.result.is_empty(), "retry selection")
	room.leave()
	check(room.drill.mode == Drill.FULL, "new practice defaults to full course")
