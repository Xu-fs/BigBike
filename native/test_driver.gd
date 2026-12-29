extends Node

# Explicit test mode, per-process mailbox. Uses the same session and InputEvent path as the UI.
var room: Node
var root := ""
var sequence := 0
var last := ""
var started := 0

func start(session: Node) -> void:
	room = session
	root = OS.get_environment("BB_QA_DIR")
	if not root.is_absolute_path() or not DirAccess.dir_exists_absolute(root):
		get_tree().quit(2)
		return
	room.port = int(OS.get_environment("BB_QA_PORT"))

func _process(_delta: float) -> void:
	var path := root.path_join(str(sequence) + ".cmd")
	if FileAccess.file_exists(path):
		var cmd := FileAccess.get_file_as_string(path).strip_edges().split(" ")
		sequence += 1
		match cmd[0]:
			"click":
				var hud := get_parent().get_node("HUD")
				hud.address.text = "127.0.0.1"
				for node in hud.content.get_children():
					if node is Button and not node.disabled and node.text.begins_with(cmd[1]):
						node.pressed.emit()
						break
			"capture":
				if DisplayServer.get_name() != "headless":
					get_viewport().get_texture().get_image().save_png(root.path_join("ride.png"))
			"host": room.host()
			"join":
				started = Time.get_ticks_msec()
				room.join(cmd[1])
			"seat": room.act("seat", int(cmd[1]))
			"ready": room.act("ready", 1)
			"retry": room.retry()
			"repeat":
				room.join("127.0.0.1")
				room.join("127.0.0.1")
			"leave": room.leave()
			"bad": room.protocol += 1
			"key":
				var key := InputEventKey.new()
				key.keycode = KEY_SPACE
				key.pressed = cmd[1] == "1"
				Input.parse_input_event(key)
			"rotate":
				var move := InputEventMouseMotion.new()
				move.button_mask = MOUSE_BUTTON_MASK_RIGHT
				move.position = Vector2(800, 350)
				move.global_position = move.position
				move.relative = Vector2(80, 0)
				Input.parse_input_event(move)
			"blur": get_parent().propagate_notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			"quit":
				room.leave()
				get_tree().quit()
	var state := JSON.stringify({
		"meters": snappedf(room.sample.meters,0.1) if room.sample else 0,
		"done": room.sample.get("done", false),
		"valid": room.sample.valid if room.sample else [0,0],
		"next": room.sample.leg if room.sample else -1,
		"active": room.sample.active if room.sample else -1,
		"authority": is_instance_valid(room.bike),
		"phase":snappedf(get_parent().get_node("Rider").phase, 0.01),
		"seq": sequence, "state": room.state, "guest": room.guest, "role": room.seats,
		"flags": room.ready_flags, "down": room.pressed, "count": room.strokes,
		"side": room.last_side, "seconds":room.countdown, "notice":room.notice,
		"angle":snappedf(get_parent().yaw, 0.001)
	})
	if last != state:
		last = state
		var data: Dictionary = JSON.parse_string(state)
		data["ms"] = Time.get_ticks_msec() - started
		data["nodes"] = get_tree().get_node_count()
		data["riders"] = get_parent().find_children("Rider", "", true, false).size()
		var out := FileAccess.open(root.path_join("state.json"), FileAccess.WRITE)
		out.store_string(JSON.stringify(data))
