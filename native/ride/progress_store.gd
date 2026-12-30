extends RefCounted
## Both peers persist the last accepted snapshot, never connection credentials.
static func summary(frame: Dictionary) -> Dictionary:
	var record := {"cp": frame.cp, "gate": frame.gate, "attempt": frame.attempt,
		"falls": frame.falls, "finished": frame.done, "valid": frame.valid.duplicate()}

	if frame.has("trail"):
		var route := {}
		for field in ["route","segment","s","path","spawn_m","forward"]:
			route[field] = frame.trail[field]
		var forward: Vector3 = route.forward
		route.forward = [forward.x, forward.y, forward.z]
		record.trail = route
	return record

static func save(frame: Dictionary) -> void:
	if frame.is_empty():
		return
	var path := "user://progress.json"
	if "--bb-test" in OS.get_cmdline_user_args():
		path = OS.get_environment("BB_QA_DIR").path_join("progress.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(summary(frame)))
	else:
		push_warning("Cannot save ride progress: %s" % error_string(FileAccess.get_open_error()))
