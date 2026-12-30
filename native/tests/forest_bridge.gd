extends SceneTree
## Run the actual bike with one scripted keyboard and one unmodified AI partner.
const Room = preload("res://session.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Line = preload("res://ride/riding_line.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var data := Forest.build()
	if not data.validate() or data.segments.size() != 8:
		printerr("FAIL forest layout")
		quit(1)
		return
	var cursor := Room.CourseRun.Trail.new(data)
	var start: Dictionary = cursor.spawn_frame()
	if cursor.advance(start.center + Vector3.DOWN*2.0, start.forward, false) != "fall":
		printerr("FAIL forest drop detection")
		failed = true
	cursor.restore()
	if not cursor.spawn_frame().center.is_equal_approx(start.center):
		printerr("FAIL forest recovery")
		failed = true
	var metres := 0.0
	var fork_m := 0.0
	for seg in data.segments:
		var grade := 0.0
		var turn := 0.0
		for i in range(1, ceili(seg.length_m())):
			var f := seg.sample(i)
			grade = maxf(grade, absf(f.grade))
			turn = maxf(turn, f.forward.angle_to(seg.sample(i-1).forward))
		if seg.segment_id == &"creek":
			fork_m = metres
		var start_m := fork_m if seg.segment_id == Forest.SHORT else metres
		print("FOREST ", seg.segment_id, " entry=", start_m + (2 if start_m == 0 else 4),
			" length=", seg.length_m(), " grade=", grade, " radius=", 1.0/maxf(0.001,turn))
		if seg.segment_id != Forest.SHORT:
			metres += seg.length_m()
	var shortcut_m := metres - data.find(&"creek").length_m() + data.find(Forest.SHORT).length_m()
	if not (800 < shortcut_m and shortcut_m < metres and metres < 1000):
		printerr("FAIL forest distance")
		failed = true
	var safe := await ride(1)
	await ride(2)
	var fast := await ride(1,true)
	if fast >= safe:
		printerr("FAIL shortcut slower ", fast, " >= ", safe)
		failed = true
	print("forest bridge checks finished")
	quit(int(failed))

func ride(seat: int, fast := false) -> int:
	var park := Node3D.new()
	root.add_child(park)
	var room := Room.new()
	room.route = Forest.build()
	for seg in room.route.segments:
		var road := Room.TrailRoad.new()
		road.segment = seg
		park.add_child(road)
	park.add_child(room)
	room.records.path = ""
	room.start_practice()
	if fast:
		room.run.trail.preferred_exit = Forest.SHORT
	room.act("seat",seat)
	room.act("ready",1)
	for i in 3:
		room.tick_at = 0
		room._process(0)
	var previous := {}
	var cp := 0
	for i in 21000:
		var f := room.sample
		if f.done or f.attempt > cp + 1:
			break
		if f.cp > cp:
			cp = f.cp
			print("FOREST seat=", seat, " CP", cp, " tick=", i, " pos=", f.position)
			if seat == 2:
				room.spawn("reset")
				if room.sample.cp != cp or absf(room.sample.speed) > 0.01:
					printerr("FAIL checkpoint restart ",cp)
					failed = true
				previous.clear()
				f = room.sample
		var keys := Line.command(f, seat-1, room.layout)
		for key in keys:
			if previous.get(key,0) != keys[key]:
				room.act(key,keys[key])
		previous = keys
		await physics_frame
	var r := room.sample
	print("FOREST seat=",seat," done=",r.done," cp=",r.cp," attempts=",r.attempt,
		" split_ticks=",room.run.split_ticks," reset=",r.reason," position=",r.position)
	var last := 0
	for tick in room.run.split_ticks:
		if tick <= last:
			printerr("FAIL forest splits")
			failed = true
		last = tick
	if (Forest.SHORT in r.trail.path) != fast or (fast and r.jumps < 1):
		printerr("FAIL forest branch or jump")
		failed = true
	if not r.done or r.attempt != (1 if seat == 1 else 7) or r.cp != 6 or room.settlements != 1 \
			or room.run.split_ticks.size() != 7 or room.run.split_ticks.back() != room.drill.ticks:
		printerr("FAIL forest full ride")
		failed = true
	var elapsed := room.drill.ticks
	park.free()
	await physics_frame
	return elapsed
