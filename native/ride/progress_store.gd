extends RefCounted
## Both peers persist the last accepted snapshot, never connection credentials.
static func summary(frame: Dictionary) -> Dictionary:
	return {"cp": frame.cp, "gate": frame.gate, "attempt": frame.attempt,
		"falls": frame.falls, "finished": frame.done, "valid": frame.valid.duplicate()}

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
