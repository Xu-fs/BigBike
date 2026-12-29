extends SceneTree
const Bike = preload("res://physics/bike.gd")
const Course = preload("res://physics/course.gd")
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(Course.new())
	var c := Bike.Crank.new(Bike.Tuning.new())
	for a: float in [0, PI, TAU]:
		c.angle = a
		check(c.torque(0,100)+c.torque(1,100)<0.0001,"dead centre")
	c.angle = PI/2
	check(absf(c.torque(0,100)-17)<0.001 and c.torque(1,100)==0,"horizontal")
	c.angle += PI
	check(absf(c.torque(1,100)-17)<0.001 and c.torque(0,100)==0,"phase")
	for mode in ["one","both","repeat","air","pair","coast"]:
		var bike := Bike.new()
		root.add_child(bike)
		bike.place(0,0,3 if mode=="air" else 0)
		var drive := bike.crank
		var peak := 0.0
		for tick in (25 if mode=="air" else (240 if mode=="coast" else 1000)):
			await physics_frame
			peak = maxf(peak,-bike.linear_velocity.z)
			if tick==0:
				drive.input(0,0,1)
				if mode=="both":
					drive.input(1,0,1)
			if mode=="repeat":
				drive.input(0,tick,tick%2)
			if mode=="pair" or (mode=="coast" and tick<100):
				if drive.active < 0 and drive.angle-drive.turn*PI>=0.5:
					var side := drive.next_leg()
					drive.input(1-side,tick,0)
					drive.input(side,tick,1)
			if mode=="coast" and tick==100:
				for side in 2:
					drive.input(side,tick,0)
		print(mode," m=", -bike.position.z," speed=", -bike.linear_velocity.z," peak=",peak," strokes=",drive.accepted)
		match mode:
			"one","both","repeat": check(drive.accepted==[1,0],"single stroke")
			"air": check(absf(bike.linear_velocity.z)<0.001, "air traction")
			"pair": check(-bike.position.z>44, "climb")
			"coast": check(-bike.linear_velocity.z < peak and -bike.linear_velocity.z>0, "freewheel")
		bike.free()
	quit(int(failed))
