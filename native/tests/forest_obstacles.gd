extends SceneTree
## Replay two scripted legs with real wheel contacts from the CP04 and CP05 spawns.
const Room = preload("res://session.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Line = preload("res://ride/riding_line.gd")
var failed := false
var route := Forest.build()

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func run() -> void:
	check(Timber.clearance(0) == 1 and Timber.clearance(500) == 0, "gate endpoints")
	check(Timber.advance(Timber.LOWER-1, &"gate", Timber.AT) == Timber.LOWER-1, "occupied gate")
	check(Timber.advance(Timber.LOWER-1, &"gate", Timber.AT+2) == Timber.LOWER, "gate clears")
	check(not Timber.blocked(Timber.LOWER-1,56,59) and Timber.blocked(Timber.LOWER,56,59), "swept gate")
	for seg in route.segments:
		var road := Room.TrailRoad.new()
		road.segment = seg
		root.add_child(road)
	await physics_frame
	await gate_restore()
	await gate_case(true)
	await gate_case(false)
	for speed in [3.5,4.2,5.5]:
		await crossing(&"creek",speed)
	for speed in [4.2,7.5,9.0]:
		await crossing(Forest.SHORT,speed)
	print("forest obstacle checks finished")
	quit(int(failed))

func at_checkpoint(branch: StringName) -> Room:
	var room := Room.new()
	room.route = route
	root.add_child(room)
	room.server = true
	room.state = Room.State.RUNNING
	room.seats.assign([1,2])
	var cursor := room.run.trail
	for id in [&"rise",&"bends",&"logs",&"gate",branch]:
		if id == &"":
			break
		cursor.completed_m += cursor.current.length_m()
		cursor.current = route.find(id)
		cursor.history.append(id)
		room.run.checkpoint += 1
	room.spawn("start")
	return room

func drive(room: Room, tick: int, speed: float, ignore_gate := false) -> void:
	var f := room.sample
	for side in 2:
		var keys := Line.command(f, side, room.layout)
		if ignore_gate or f.trail.segment == &"creek":
			keys.brake = 0
		keys.pedal = 1000 if not keys.brake and f.leg == side and (f.active == side or f.speed < speed) else 0
		for action in keys:
			room.controls.apply(room.bike,side,side+1,action,keys[action],tick)

func gate_restore() -> void:
	var host := at_checkpoint(&"")
	host.run.timber_phase = Timber.RAISE + 9
	host._pause()
	var frozen := host.sample
	print("FOREST CONFIG ", host.config_id())
	for i in 5:
		await physics_frame
	check(host.snapshot().trail.timber == frozen.trail.timber, "pause freezes lifting gate")
	var peer := Room.new()
	peer.route = Forest.build()
	root.add_child(peer)
	# Feed snapshots manually. No ENet endpoint exists for probes or inputs here.
	peer.set_process(false)
	peer.set_physics_process(false)
	peer.state = Room.State.CONNECTING
	peer._begin(false, "127.0.0.1")
	peer._sync(2,[1,2],[false,false],[false,false],0,0,0,host.attempt,2,true)
	peer._restore(frozen)
	check(peer.sample.trail.timber == frozen.trail.timber, "gate restored")
	host._resume()
	host.state = Room.State.RUNNING
	peer._sync(4,[1,2],[true,true],[false,false],0,0,0,host.attempt,2)
	await physics_frame
	peer._motion(host._motion_payload())
	check(peer.sample.trail.timber == host.sample.trail.timber, "phase after resume")
	peer._critical(7, "checkpoint", frozen)
	check(peer.sample.attempt == host.attempt and peer.sample.trail.timber != frozen.trail.timber, "stale gate event")
	peer.free()
	host.free()
	await physics_frame

func gate_case(brake: bool) -> void:
	var room := at_checkpoint(&"")
	room.run.timber_phase = 440
	var stopped := false
	for tick in 1800:
		var f := room.sample
		if f.attempt > 1 or f.trail.s > Timber.AT + 2:
			break
		if f.braking == 2 and absf(f.speed) < 0.1 and f.trail.s < Timber.AT:
			stopped = true
		drive(room,tick,4.2,not brake)
		await physics_frame
	var r := room.sample
	print("GATE brake=",brake," stopped=",stopped," reason=",r.reason," s=",r.trail.s," phase=",r.trail.timber)
	if brake:
		check(stopped and r.attempt == 1 and r.trail.s > Timber.AT, "brake, wait, restart")
	else:
		check(r.reason == "timber" and r.cp == 4 and r.trail.s == 4 and r.attempt == 2,"gate recovery")
	room.free()
	await physics_frame

func crossing(branch: StringName, speed: float) -> void:
	var room := at_checkpoint(branch)
	var fast := branch == Forest.SHORT
	var retried := false
	var approach := 0.0
	var air := false
	for tick in 6200:
		var f := room.sample
		if f.cp == 6:
			break
		if f.attempt > 1 and not retried:
			check(fast and speed == 4.2 and f.cp == 5 and f.trail.segment == branch and f.trail.s == 4
					and f.reason == "gap" and f.jumps == 0, "bridge recovery")
			print("RETRY ",branch," speed=",speed," approach=",approach," cause=",f.reason)
			retried = true
		if f.attempt > 2:
			break
		if f.trail.s < 72:
			approach = f.speed
		if fast and f.air != air and f.trail.s > 72:
			print("FLIGHT air=",f.air," approach=",approach," v=",f.speed," beyond_lip=",-f.position.z-629)
			air = f.air
		var pace := 9.0 if retried else speed
		drive(room,tick,4.2 if fast and f.trail.s > Forest.LIP else pace)
		await physics_frame
	var r := room.sample
	print("CROSS ",branch," target=",speed," approach=",approach," cp=",r.cp," s=",r.trail.s," attempts=",r.attempt," jumps=",r.jumps)
	check(r.cp == 6 and r.trail.segment == &"summit", "merge after " + String(branch))
	check(r.attempt == (2 if fast and speed == 4.2 else 1), "attempt count")
	check(r.jumps == int(fast), "flight counted once on successful landing")
	room.free()
	await physics_frame
