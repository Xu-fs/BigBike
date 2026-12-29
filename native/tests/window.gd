extends SceneTree
const Bike = preload("res://physics/bike.gd")
const Course = preload("res://physics/course.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL ",what)
		failed = true

func edge_cases() -> void:
	for kind in ["expired","cancel","repeated","stale"]:
		var c := Bike.Crank.new(Bike.Tuning.new())
		c.cfg.buffer_ms = 120
		c.input(0,1,1)
		c.input(1,1,1)
		if kind == "expired":
			for i in 10:
				c.advance(1.0/60,0,0)
		if kind == "cancel":
			c.input(1,2,0)
		if kind == "stale":
			c.input(1,2,0)
			c.input(1,1,1)
		c.angle = PI-0.02
		for i in 12:
			c.advance(1.0/60,0,300)
			c.input(1,1,1)
		check(c.accepted==[1,1 if kind=="repeated" else 0],kind)
		check(c.attempts==[1,1],"dedup")

func run() -> void:
	root.add_child(Course.new())
	edge_cases()
	for name in ["slow","timing","ramp"]:
		print(name)
		await compare(name)
	var slow := Bike.new()
	root.add_child(slow)
	slow.place()
	for tick in 720:
		await physics_frame
		if tick in [0,480,570,660]:
			slow.crank.input(0 if tick in [0,570] else 1,tick,1)
		if tick in [8,520,610,700]:
			slow.crank.input(0 if tick in [8,610] else 1,tick,0)
		if tick==475:
			check(absf(slow.linear_velocity.z)<0.01,"stopped")
	check(slow.crank.accepted==[2,2] and -slow.linear_velocity.z>0.5,"restart")
	print("restart ",slow.crank.accepted," speed=",-slow.linear_velocity.z)
	slow.free()
	quit(int(failed))

func compare(name: String) -> void:
	for ms in [0,60,120]:
		var bike := Bike.new()
		bike.cfg.buffer_ms = ms
		root.add_child(bike)
		bike.place()
		var drive := bike.crank
		var first := -1
		var accel := 0.0
		var last := 0.0
		var clip: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/replays/"+name+".json"))
		for tick in int(clip.duration):
			await physics_frame
			for event in clip.events:
				if tick==int(event[0]):
					drive.input(int(event[1]),tick,float(event[2]))
			var v := -bike.linear_velocity.z
			if first < 0 and v>0.1:
				first = tick
			accel = maxf(accel,(v-last)*60)
			last = v
		var total: int = drive.attempts[0]+drive.attempts[1]
		var hits: int = drive.accepted[0]+drive.accepted[1]
		print("%dms start=%.1fms hits=%d/%d miss=%.2f%% peak=%.3f streak=%d m=%.3f" % [ms,first*1000.0/60,hits,total,100.0*(total-hits)/total,accel,drive.best,-bike.position.z])
		check(first>0 and hits<=total, "counts")
		bike.free()
