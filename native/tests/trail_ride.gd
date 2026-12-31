extends SceneTree
const Room = preload("res://session.gd")
const Trial = preload("res://levels/fork_trial.gd")
const Line = preload("res://ride/riding_line.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for cut in [false,true]:
		for seat in [1,2]:
			await ride(cut,seat)
	print("trail riding checks finished")
	quit(int(failed))

func ride(cut: bool, seat: int) -> void:
	var park := Node3D.new()
	root.add_child(park)
	var room := Room.new()
	room.route = Trial.build(cut)
	for seg in room.route.segments:
		var road := Room.TrailRoad.new()
		road.segment = seg
		park.add_child(road)
	park.add_child(room)
	room.records.path = ""
	room.start_practice()
	room.act("seat",seat)
	room.act("ready",1)
	for i in 3:
		room.tick_at = 0
		room._process(0)
	var previous := {}
	var query_us := 0
	var samples := 0
	for i in 3000:
		var f := room.sample
		if f.done or f.attempt != 1:
			break
		var start := Time.get_ticks_usec()
		var keys := Line.command(f,seat-1,room.layout,previous.get("pedal",0) > 0)
		query_us += Time.get_ticks_usec()-start
		samples += 1
		for key in keys:
			if previous.get(key,0) != keys[key]:
				room.act(key,keys[key])
		previous = keys
		await physics_frame
	var r := room.sample
	print("TRIAL cut=",cut," seat=", seat," ticks=",samples," query_us=",float(query_us)/maxi(1,samples),
		" done=",r.done," path=",r.trail.path," reset=",r.reason," position=",r.position)
	if not r.done or r.trail.path[1] != (&"cut" if cut else &"ridge") or room.settlements != 1:
		failed = true
	park.free()
	await physics_frame
