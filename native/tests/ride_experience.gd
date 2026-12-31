extends SceneTree
## UI lifecycle and read-only experience helpers, plus local race-record isolation.
const Experience = preload("res://levels/ride_experience.gd")
const Room = preload("res://session.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ",message)
		failed = true

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("BB_QA_DIR")
	if path.is_absolute_path():
		check(root.get_texture().get_image().save_png(path.path_join(name+".png")) == OK, name)

func run() -> void:
	change_scene_to_file("res://levels/forest_bridge/forest_bridge.tscn")
	await scene_changed
	var room: Room = current_scene.get_node("Session")
	var hud = current_scene.get_node("HUD")
	room.records.path = ""
	var folder := OS.get_environment("BB_QA_DIR")
	hud.race_records.path = folder.path_join("race-test-%d.json" % OS.get_process_id()) if folder.is_absolute_path() else ""
	check(Experience.time_text(4506) == "01:15.10", "time formatting")
	check(Experience.split_text([60,180,300]) == PackedStringArray(["00:01.00","00:02.00","00:02.00"]), "split formatting")
	hud._switch_map()
	check(hud.map_picker and hud.map_buttons.size() == 2 and not hud.address.visible, "map selection and both route previews")
	await snap("map-selection")
	hud._select_map(true)
	check(not hud.map_picker, "reselect current map")
	room.start_practice()
	room.act("ready", 1)
	check(current_scene.intro_active and room.countdown == 3, "countdown starts local opening")
	await snap("intro")
	for i in 3:
		room.tick_at = 0
		room._process(0)
	check(room.state == Room.State.RUNNING and not current_scene.intro_active, "intro never delays authority")
	room.bike.freeze = true
	var initial := room.snapshot()
	check(Experience.remaining(room.layout,initial) > 900, "forest remaining distance")
	var course := Forest.build()
	var cue_count := 0
	var sides := {}
	for m in range(5,120):
		var f := {"speed":5.0,"trail":{"segment":&"bends","s":float(m)}}
		var turn := Experience.turn(course,room.layout,f)
		if not turn.is_empty():
			cue_count += 1
			sides[turn.left] = true
	check(cue_count > 20 and sides.size() == 2,"lookahead finds both turn directions")
	hud._process(0)
	var cp := initial.duplicate(true)
	cp.cp = 1
	cp.relay = 105
	cp.experience = PackedInt32Array([600,600])
	room.sample = cp
	var payload := room._motion_payload()
	check(not payload.has("experience") and not payload.has("velocity") and payload.trail.back() == cp.experience, "compact trail wire format")
	var guest := Room.new()
	guest.route = room.route
	root.add_child(guest)
	guest.state = Room.State.RUNNING
	guest.attempt = cp.attempt
	guest.playback.clear(cp.attempt)
	guest._motion(payload)
	check(guest.sample.get("experience") == cp.experience,"guest decodes synchronized timing")
	check(guest.sample.relay == 105, "relay clock survives compact motion")
	guest.free()
	hud._process(0)
	check("检查点" in hud.toast.text and hud.toast.modulate.a == 1.0, "checkpoint animation starts")
	await snap("checkpoint")
	check(hud.rescue_bar.visible and "左脚" in hud.cue.text and "空格" in hud.cue.text, "rescue overrides course cues")
	var retry := cp.duplicate(true)
	retry.relay = -1
	retry.attempt += 1
	retry.reason = "gap"
	room.sample = retry
	hud._process(0)
	check("断桥" in hud.toast.text,"failure reason displayed")
	var final := retry.duplicate(true)
	final.done = true
	final.cp = 6
	final.experience = PackedInt32Array([4200,600,1200,1800,2400,3000,3600,4200])
	final.trail.path = [&"camp",&"rise",&"bends",&"logs",&"gate",&"creek",&"summit"]
	room.sample = final
	room.run.finished = true
	hud._process(0)
	hud._process(0)
	check(hud.finish_drawn and is_instance_valid(hud.finish_panel),"settlement built once")
	var revision := Experience.record_revision(room.config_id(),final,true)
	hud.race_records.open(room.layout, revision)
	var best: Dictionary = hud.race_records.lookup(Room.Drill.FULL,1,room.assist)
	check(best.get("wins") == 1 and best.get("best") == 4200,"record exactly once")
	var shortcut := final.duplicate(true)
	shortcut.trail.path[5] = &"jump"
	check(Experience.record_revision(room.config_id(),shortcut,true) != revision,"separate branch records")
	check(Experience.record_revision(room.config_id(),final,false) != revision,"separate cooperative records")
	await snap("settlement")
	room.quick_replay()
	check(room.state == Room.State.COUNTDOWN and room.run.ride_ticks == 0 and room.seats == [1,2], "practice quick replay")
	room.leave()
	hud._switch_map()
	hud._toggle_intro()
	hud._select_map(false)
	await scene_changed
	var pine: Room = current_scene.get_node("Session")
	check(not pine.route and not current_scene.get_node("HUD").intro_enabled,"map scene switch and camera preference")
	print("ride experience checks finished")
	quit(int(failed))
