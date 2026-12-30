extends SceneTree
const Room = preload("res://session.gd")
const Guide = preload("res://turn_guide.gd")
const Map = preload("res://course_map.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", message)

func run() -> void:
	root.add_child(Room.Park.new())
	var room := Room.new()
	root.add_child(room)
	await physics_frame
	var map := Map.new()
	map.layout = room.layout.duplicate()
	map.layout.radii = Vector2(12.5,12.5)
	for i in map.layout.gate_count:
		var point := map.project(map.layout.gate(i))
		check(Rect2(8,8,228,142).has_point(point), "alternate layout markers inside map")
	map.free()
	check(Guide.lane(0.1) < Guide.lane(0) and Guide.lane(-0.1) > Guide.lane(0), "steering orientation")
	check(Guide.instruction(0.03, 0) == 0 and Guide.instruction(0.03, 1) == 1, "stable threshold")
	check(Guide.instruction(-0.1, 1) == -1, "opposite correction")
	check(Guide.steering_cue(0.11,0.25,1) == 0, "release instead of countersteer")
	check(Guide.steering_cue(-0.11,-0.25,-1) == 0, "mirrored release")
	check(Guide.steering_cue(-0.11,0.25,1) == -1, "real handoff")
	room.server = true
	room.state = Room.State.RUNNING
	var panel := Guide.new()
	root.add_child(panel)
	for step in [6, 12]:
		for host_leg in 2:
			room._reset_room()
			room.seats.assign([host_leg+1, 2-host_leg])
			room.spawn("start")
			await follow(room, panel, step, host_leg)
	print("guide checks finished")
	quit(int(failed))

func follow(room: Room, panel: Guide, step: int, host_leg: int) -> void:
	var previous := [0,0]
	var seq := 0
	var switches := 0
	for i in 3600:
		var f := room.sample
		if f.gate == room.layout.gate_count or f.attempt != 1:
			break
		var before := f.duplicate(true)
		panel.update_hint(f, room.layout, host_leg, false, false, false, false)
		check(f == before, "read-only guide")
		if i % step == 0:
			# Both simulated players respond to the displayed cue, never use the AI.
			for player in 2:
				var leg := room.seats[player]-1
				var lean := int(panel.direction == (1 if leg == 0 else -1))
				if lean != previous[player]:
					seq += 1
					room._apply(player, "lean", lean, seq, room.attempt)
					previous[player] = lean
					switches += 1
				var pedal: bool = leg == f.leg and not Guide.coast(f, room.layout)
				if room.pressed[player] != pedal:
					seq += 1
					room._apply(player, "pedal", 1000 if pedal else 0, seq, room.attempt)
		await physics_frame
	print("guide step=", step, " host_leg=", host_leg, " gate=", room.run.gate, " switches=", switches, " falls=",room.run.falls)
	check(room.run.gate == room.layout.gate_count and room.attempt == 1, "pass both loops")
	check(switches > 2 and room.sample.valid.min() > 1, "players supplied input")
