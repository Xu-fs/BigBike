extends SceneTree

const Bike = preload("res://physics/bike.gd")
const Course = preload("res://physics/course.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func play(name: String) -> Dictionary:
	var clip: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/replays/"+name+".json"))
	var bike := Bike.new()
	root.add_child(bike)
	bike.place()
	var drive := bike.crank
	var top := false
	for tick in int(clip.duration):
		await physics_frame
		for event in clip.events:
			if tick % int(clip.get("repeat",clip.duration)) == int(event[0]):
				drive.input(int(event[1]), tick, float(event[2]))
		top = top or -bike.position.z >= 44
		if -bike.position.z >= 100:
			break
	var result := {"clip":name,"m":-bike.position.z,"angle":drive.angle,"valid":drive.accepted,"summit":top}
	bike.free()
	return result

func run() -> void:
	root.add_child(Course.new())
	for clip in ["pair","repeat","hold","stop"]:
		var data := await play(clip)
		print(JSON.stringify(data))
		var ok: bool = data.summit == (clip == "pair")
		match clip:
			"pair": ok = ok and data.m >= 100 and absi(data.valid[0]-data.valid[1]) <= 1
			"hold", "repeat": ok = ok and data.valid == [1,0]
			"stop": ok = ok and data.valid == [1,1]
		if not ok:
			printerr("FAIL ", clip)
			failed = true
	quit(int(failed))
