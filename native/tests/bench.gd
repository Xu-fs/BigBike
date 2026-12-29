extends SceneTree

const Bike = preload("res://physics/bike.gd")
const Course = preload("res://physics/course.gd")
var failed := false

func check(ok: bool, description: String) -> void:
	if not ok:
		printerr("FAIL ", description)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(Course.new())
	var csv := FileAccess.open(OS.get_environment("BB_CSV"), FileAccess.WRITE)
	csv.store_line("run,tick,m,height,speed,front_N,rear_N")
	for data in [["idle",0,0,0],["roll",0,4,0],["fall",0,0,0.6],["descent",52,1,0],["ledge",73,7,0]]:
		var bike := Bike.new()
		root.add_child(bike)
		bike.place(data[1],data[2],data[3])
		var airborne := 0
		for tick in 120:
			await physics_frame
			if bike.frames > 0 and bike.loads[0]+bike.loads[1] == 0:
				airborne += 1
			csv.store_line("%s,%d,%.4f,%.4f,%.4f,%.1f,%.1f" % [data[0],tick,-bike.position.z,bike.position.y,-bike.linear_velocity.z,bike.loads[0],bike.loads[1]])
		print(data[0], " ", bike.position, " ", bike.linear_velocity, " loads=",bike.loads," flight=",airborne)
		check(bike.loads.min()>100, "two wheel support")
		match data[0]:
			"idle","fall": check(absf(bike.position.y-bike.cfg.center_height)<0.01, "level ride")
			"roll": check(-bike.linear_velocity.z < 4 and -bike.linear_velocity.z > 3, "rolling loss")
			"descent": check(-bike.linear_velocity.z > 1.5,"downhill")
			"ledge": check(airborne > 0, "wheels left ground")
		bike.free()
	csv.close()
	quit(int(failed))
