extends SceneTree
## Use the normal room and frame sequence, including the host-only fall/respawn path.
const Room = preload("res://session.gd")
const Crank = Room.Bike.Crank
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var room: Room = current_scene.get_node("Session")
	var hud = current_scene.get_node("HUD")
	room.server = true
	room.state = Room.State.RUNNING
	room.seats.assign([2, 1])
	room.spawn("start")
	room.changed.emit()
	for i in 160:
		await physics_frame
	check(room.sample.relay == -1 and room.run.falls == 0, "idle before first press")
	room._apply(1, "pedal", 1000, 1, 1)
	room._apply(0, "pedal", 1000, 1, 1) # too early to stay buffered
	for i in 90:
		await physics_frame
	check(room.sample.relay == 89 and room.sample.valid == [1,0], "expired buffer never renews")
	await physics_frame
	hud.hints = false
	hud._process(0)
	check(room.sample.relay == 90 and hud.rescue_bar.visible and "右脚" in hud.cue.text
		and "0.7" in hud.cue.text, "warning with hints disabled")
	room._apply(1, "pedal", 0, 2, 1)
	room._apply(1, "pedal", 1000, 3, 1)
	room._apply(0, "pedal", 0, 2, 1)
	room._apply(0, "pedal", 1000, 1, 1) # stale
	hud.hints = true
	# Session publishes the sample before its child bike takes the next step.
	for i in 40:
		await physics_frame
		if i == 21 and DisplayServer.get_name() != "headless":
			RenderingServer.frame_post_draw.connect(capture, CONNECT_ONE_SHOT)
	check(room.bike.crank.relay == 131 and room.sample.roll > 0.4 and room.sample.valid == [1,0],
		"wrong foot and stale packets cannot save left lean")
	# Last legal host tick, before the next physics step.
	room._apply(0, "pedal", 1000, 3, 1)
	await physics_frame
	hud._process(0)
	check(room.sample.valid == [1,1] and room.sample.relay == 0 and not hud.rescue_bar.visible,
		"right rescue restarts the deadline")
	check(room.sample.result[1] == "补踩成功", "rescue feedback")
	for i in 35:
		await physics_frame
	check(absf(room.sample.roll) < 0.04, "regain balance")
	room._apply(1, "pedal", 0, 4, 1)
	for i in 75:
		await physics_frame
	hud._process(0)
	check(room.sample.roll < -0.25 and "左脚" in hud.cue.text, "right lean and left rescue cue")
	room._apply(1, "pedal", 1000, 5, 1)
	await physics_frame
	check(room.sample.valid == [2,1] and room.sample.falls == 0, "left rescue")
	for i in 131:
		await physics_frame
	check(room.bike.crank.relay == 132 and room.sample.relay == 131 and room.attempt == 1, "full grace interval")
	room._apply(0, "pedal", 0, 4, 1)
	room._apply(0, "pedal", 1000, 5, 1)
	await physics_frame
	check(room.attempt == 2 and room.sample.reason == "relay" and room.sample.falls == 1
		and room.sample.relay == -1 and room.sample.valid == [0,0], "late input cannot prevent fall")
	for i in 160:
		await physics_frame
	check(room.attempt == 2 and room.sample.leg == 0 and room.settlements == 0, "only one fall")
	check(room.run.team_result(room.bike.crank) == {"left":2,"right":1,"best":2,"retries":1},
		"retain totals and best chain after a miss and a fall")
	room._apply(1, "pedal", 1000, 1, 2)
	room.spawn("reset")
	check(room.run.team_result(room.bike.crank) == {"left":3,"right":1,"best":2,"retries":2},
		"manual reset preserves best and starts a fresh chain")
	var crank := Crank.new(room.tuning)
	crank.input(0, 1, 1)
	for i in 180:
		crank.balance_step(true)
	check(crank.relay == 0, "planned stop or flight suspends countdown")
	for i in 90:
		crank.balance_step(false)
	crank.balance_step(true)
	check(crank.relay == 91, "braking cannot bypass danger")
	print("relay checks finished")
	quit(int(failed))

func capture() -> void:
	var folder := OS.get_environment("BB_QA_DIR")
	if folder.is_absolute_path():
		check(root.get_texture().get_image().save_png(folder.path_join("relay.png")) == OK, "warning screenshot")
