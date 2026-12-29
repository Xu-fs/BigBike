extends SceneTree

const Room = preload("res://session.gd")
const Bike = preload("res://physics/bike.gd")
const Course = preload("res://physics/course.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# Allow window creation and the first physics synchronization to finish.
	for i in 30:
		await physics_frame
	var clip: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/replays/pair.json"))
	for grade: float in [0.0, 0.05, 0.1, -0.08]:
		# Extend each calibrated section so the 10 s sample never changes grade.
		var road := Course.new()
		road.profile = [Vector2(-100, -100*grade), Vector2(180, 180*grade)]
		root.add_child(road)
		for host_leg in [1, 2]:
			await measure(grade, host_leg, clip)
		road.free()
	quit()

func measure(grade: float, host_leg: int, clip: Dictionary) -> void:
	await physics_frame
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.state = Room.State.RUNNING
	room.seats.assign([host_leg, 3-host_leg])
	var bike := Bike.new()
	room.bike = bike
	room.add_child(bike)
	bike.rotation.x = atan(grade)
	bike.position.y = bike.cfg.center_height / cos(bike.rotation.x)
	bike.linear_velocity = -bike.basis.z * 2.5
	var drive := bike.crank
	var draw_start := Engine.get_process_frames()
	var peak := 0.0
	var held_ticks := 0
	for tick in 600:
		for event in clip.events:
			if tick % int(clip.repeat) == int(event[0]):
				var player := room.seats.find(int(event[1])+1)
				room._apply(player, "pedal", int(event[2]*1000), tick+1,room.attempt)
		held_ticks += int(drive.held[0] > 0) + int(drive.held[1] > 0)
		await physics_frame
		peak = maxf(peak, drive.omega)
	print("RATE ", JSON.stringify({
		"held_ticks":held_ticks, "grade": grade, "leg":host_leg, "ticks":bike.frames,
		"frames":Engine.get_process_frames()-draw_start,
		"meters": -bike.position.z / cos(atan(grade)),
		"omega": (drive.angle-drive.START)/10, "peak":peak, "valid":drive.accepted
	}))
	room.free()
