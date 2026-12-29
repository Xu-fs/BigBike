extends SceneTree
const Bike = preload("res://physics/bike.gd")
const Park = preload("res://physics/park.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)

func run() -> void:
	root.add_child(Park.new())
	for v: float in [3, 6, 14, -5, 0]:
		var bike := Bike.new()
		root.add_child(bike)
		bike.place(0, absf(v))
		var h := bike.handling
		h.lean_keys.assign([true, v < 0])
		for i in 60:
			await physics_frame
		print("turn v=%.3f steer=%.2f roll=%.2f R=%.3f x=%.3f yaw=%.3f slip=%s" % [bike.linear_velocity.length(),rad_to_deg(h.steer),rad_to_deg(h.roll),h.radius,bike.position.x,bike.rotation.y,h.sliding])
		if v > 0:
			check(bike.position.x < -0.25 and bike.rotation.y > 0.1, "physical turn")
			check(h.sliding == (v == 14), "grip")
		else:
			check(absf(bike.position.x)<0.001 and absf(bike.rotation.y)<0.001,"cancel")
		h.lean_keys.assign([false,false])
		for i in 50:
			await physics_frame
		check(absf(h.roll)<0.04 and h.steer==0,"centre")
		bike.free()
	quit(int(failed))
