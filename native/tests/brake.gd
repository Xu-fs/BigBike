extends SceneTree
const Bike = preload("res://physics/bike.gd")
const Park = preload("res://physics/park.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",what)

func run() -> void:
	root.add_child(Park.new())
	await physics_frame
	for m: float in [2,26,37]:
		var solo := 0.0
		for riders in [1,2]:
			var bike := Bike.new()
			root.add_child(bike)
			bike.place(m,6,0,true)
			bike.brakes.assign([true,riders==2])
			var peak := 0.0
			var last := 6.0
			var slip := 0
			for tick in 210:
				await physics_frame
				var v := -bike.linear_velocity.z
				peak = maxf(peak,(last-v)*60)
				last = v
				slip += int(bike.handling.sliding)
				check(v > -0.005,"reverse")
				for i in 2:
					check(bike.tyre_forces[i].length() <= bike.caps[i]+0.001, "friction circle")
			var distance := -bike.position.z-m
			print("surface=",bike.surfaces," riders=",riders," m=",distance," peak=",peak," slip_ticks=",slip)
			check(peak < 6, "peak")
			check(absf(last)<0.005, "stopped")
			if riders == 1:
				solo = distance
			else:
				check(distance < solo, "team")
			bike.free()
	var air := Bike.new()
	root.add_child(air)
	air.place(0,6,3)
	air.brakes.assign([true,true])
	for i in 20:
		await physics_frame
	check(-air.linear_velocity.z>5.8 and air.loads.max()==0,"air")
	air.free()
	quit(int(failed))
