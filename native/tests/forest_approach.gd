extends SceneTree
## Reproducible rider-eye checks with the normal chase camera and HUD.
const Room = preload("res://session.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var out := OS.get_environment("BB_QA_DIR")
	if not out.is_absolute_path() or DisplayServer.get_name() == "headless":
		quit(1)
		return
	change_scene_to_file("res://levels/forest_bridge/forest_bridge.tscn")
	await scene_changed
	var room: Room = current_scene.get_node("Session")
	room.records.path = ""
	room.start_practice()
	room.act("ready",1)
	for i in 3:
		room.tick_at = 0
		room._process(0)
	room.bike.freeze = true
	var cursor := room.run.trail
	cursor.preferred_exit = Forest.SHORT
	for id in [&"rise",&"bends",&"logs",&"gate",Forest.SHORT]:
		cursor.completed_m += cursor.current.length_m()
		cursor.current = room.route.find(id)
		cursor.history.append(id)
		room.run.checkpoint += 1
		if id not in [&"gate",Forest.SHORT]:
			continue
		var gate: bool = id == &"gate"
		cursor.s = 29.0 if gate else Forest.LIP - 10.0
		room.run.timber_phase = 510
		var pose := cursor.current.sample(cursor.s)
		room.attempt += 1
		var f := room.snapshot()
		f.position = pose.center
		f.heading = atan2(-pose.forward.x,-pose.forward.z)
		f.speed = 4.2 if gate else 8.5
		f.valid = [102,102]
		f.air = false
		f.cp = room.run.checkpoint
		if gate:
			f.trail.coop = PackedInt32Array([1,2,123])
		f.trail.merge(cursor.guidance(f.speed), true)
		room.sample = f
		for i in 8:
			await process_frame
		await RenderingServer.frame_post_draw
		if gate and "滑行" in current_scene.get_node("HUD").cue.text:
			printerr("FAIL conflicting gate relay advice")
			quit(1)
			return
		if root.get_texture().get_image().save_png(out.path_join(String(id)+".png")) != OK:
			quit(1)
			return
	room.sample.speed = 4.2
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	if "速度不足" not in current_scene.get_node("HUD").cue.text or root.get_texture().get_image().save_png(out.path_join("low-speed.png")) != OK:
		printerr("FAIL missing speed cue")
		quit(1)
		return
	# Frozen presentation fixture. No endpoint and no authority changes.
	room.practice = false
	room.guest = 42
	room.set_process(false)
	room.calls.apply(0,Room.Signals.JUMP,-1,room.sample.tick)
	room.calls.apply(1,Room.Signals.BRAKE,-1,room.sample.tick)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var hud = current_scene.get_node("HUD")
	for line in hud.signal_rows:
		if not line.visible or line.size.x > hud.signal_panel.size.x - 20:
			printerr("FAIL signal row ",line.text," ",line.size)
			quit(1)
			return
	if root.get_texture().get_image().save_png(out.path_join("signals.png")) != OK:
		quit(1)
		return
	current_scene.queue_free()
	await process_frame
	var deadline := Time.get_ticks_msec() + 120
	while Time.get_ticks_msec() < deadline:
		OS.delay_msec(5)
		await process_frame
	print("approach views captured")
	quit()
