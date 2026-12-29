extends SceneTree
const Room = preload("res://session.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",label)

func run() -> void:
	root.add_child(Room.Park.new())
	await physics_frame
	var jump_peak := 0.0
	var jump_ticks := 0
	for mode in ["still","normal","pair","air","front"]:
		var b := Room.Bike.new()
		root.add_child(b)
		b.place(0 if mode=="still" or mode=="front" else 65,0 if mode=="still" or mode=="front" else 8,0.8 if mode=="front" else 0,true)
		if mode == "front":
			b.rotation.x = -0.23
		var air := 0
		var height := 0.0
		var first := -1
		for tick in 210:
			var held: bool = tick % 2 == 1 if mode=="still" else mode in ["pair","air"] and -b.position.z < 72.7
			if mode=="air" and air>0:
				held = tick%2==0
			b.crouch.fill(held)
			await physics_frame
			height = maxf(height,b.position.y)
			if tick>1 and b.loads.max()==0:
				air += 1
			if air and first < 0 and b.loads.max()>0:
				first = b.loads.find(b.loads.max())
		print(mode," ticks=",air," y_max=",height," first=",first," loads=",b.loads)
		check(b.loads.min()>0,"settled")
		if mode=="still":
			check(air==0 and height<0.87,"still")
		if mode=="front":
			check(first==0,"front")
		if mode=="pair":
			jump_peak = height
			jump_ticks = air
		if mode=="air":
			check(air==jump_ticks and is_equal_approx(height,jump_peak),"no air boost")
		if mode in ["pair","air","normal"]:
			check(air>3 and air<55,"flight")
		b.free()
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.seats.assign([1,2])
	room.state = Room.State.RUNNING
	room.run.checkpoint = 3
	room.spawn("test")
	room._apply(0,"pedal",1000,1,1)
	room._apply(0,"reset",1,2,1)
	room._apply(0,"reset",1,2,1)
	await physics_frame
	check(room.attempt==1,"solo reset")
	room._apply(1,"reset",1,3,1)
	await physics_frame
	room._apply(0,"pedal",1000,500,1)
	room._apply(1,"reset",1,4,1)
	await physics_frame
	check(room.attempt==2 and room.bike.crank.attempts==[0,0] and room.run.votes.max()==0,"exactly once")
	room.bike.position.x = 7
	for i in 70:
		await physics_frame
	check(room.run.falls==1 and room.attempt==3 and absf(room.bike.position.z+57)<0.01,"cliff")
	room.bike.rotation.x = 1.5
	for i in 4:
		await physics_frame
	check(room.attempt==4 and room.run.falls==2,"flip")
	room.free()
	quit(int(failed))
