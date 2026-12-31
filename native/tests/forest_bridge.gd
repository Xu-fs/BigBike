extends SceneTree
## Run the actual bike with one scripted keyboard and one unmodified AI partner.
const Room = preload("res://session.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Line = preload("res://ride/riding_line.gd")
const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")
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
	await ride(2,true)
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
	var turn_left := false
	var turn_right := false
	var wet_seen := false
	var max_compression := 0.0
	var both_loaded := false
	var released := false
	var sprint_peak := 0.0
	var sprint_start: Array = []
	var sprint_end: Array = []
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
		if f.trail.segment == &"bends":
			turn_left = turn_left or f.steer > 0.065
			turn_right = turn_right or f.steer < -0.065
		if f.trail.segment == &"creek":
			wet_seen = wet_seen or f.surface == 2
		if f.trail.segment == Forest.SHORT:
			if Challenges.phase(f) == &"load":
				max_compression = maxf(max_compression, f.compression)
				both_loaded = both_loaded or f.crouching == 2
			if Challenges.phase(f) == &"release" and f.trail.s < Forest.LIP and f.crouching == 0:
				released = true
		if Challenges.phase(f) == &"sprint":
			if sprint_start.is_empty():
				sprint_start = f.valid.duplicate()
			sprint_end = f.valid.duplicate()
			sprint_peak = maxf(sprint_peak, f.speed)
		var keys := Line.command(f, seat-1, room.layout, previous.get("pedal",0) > 0)
		for key in keys:
			if previous.get(key,0) != keys[key]:
				room.act(key,keys[key])
		previous = keys
		await physics_frame
	var r := room.sample
	if not r.has("team") or r.team.retries != (0 if seat == 1 else 6) or r.team.best < 2 \
			or r.team.left < r.valid[0] or r.team.right < r.valid[1]:
		printerr("FAIL forest team result")
		failed = true
	print("FOREST seat=",seat," done=",r.done," cp=",r.cp," attempts=",r.attempt,
		" split_ticks=",room.run.split_ticks," reset=",r.reason," position=",r.position)
	var review := room.run.stats.summary()
	print("REVIEW ", JSON.stringify(review))
	if r.get("review") != review or review.segments.size() != 7 or review.first_pair <= 0:
		printerr("FAIL missing ride statistics")
		failed = true
	var last := 0
	var index := 0
	for tick in room.run.split_ticks:
		var row: Dictionary = review.segments[index]
		var expected := int(seat == 2 and index > 0)
		if row.misses != 0 or row.ticks != tick - last or row.retries != expected or row.causes.get("reset",0) != expected:
			printerr("FAIL segment statistics ", index)
			failed = true
		index += 1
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
	print("CHALLENGES seat=",seat," fast=",fast," left=",turn_left," right=",turn_right,
		" wet=",wet_seen," both_loaded=",both_loaded," compression=",max_compression,
		" released=",released," sprint_peak=",sprint_peak," sprint_valid=",sprint_start," -> ",sprint_end)
	if not turn_left or not turn_right or (not fast and not wet_seen):
		printerr("FAIL forest turn handoff or wet contact")
		failed = true
	if fast and (not both_loaded or not released or max_compression < 0.065):
		printerr("FAIL cooperative jump load and release")
		failed = true
	if sprint_peak < 5.0 or sprint_start.size() != 2 or sprint_end.size() != 2 \
			or (sprint_end[0] <= sprint_start[0] or sprint_end[1] <= sprint_start[1]):
		printerr("FAIL sprint speed or alternating strokes")
		failed = true
	var elapsed := room.drill.ticks
	park.free()
	await physics_frame
	return elapsed
