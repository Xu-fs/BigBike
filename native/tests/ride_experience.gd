extends SceneTree
## UI lifecycle and read-only experience helpers, plus local race-record isolation.
const Experience = preload("res://levels/ride_experience.gd")
const Room = preload("res://session.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Coach = preload("res://ride/ride_coach.gd")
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

func lessons(initial: Dictionary, layout: Coach.Layout) -> void:
	# Host on the right. Player indices and crank indices are deliberately opposite.
	var coach := Coach.new()
	var f := initial.duplicate(true)
	coach.observe(f.duplicate(true),layout,1,0)
	check(coach.hint(f,1,false,true,false).is_empty(), "right foot waits for left")
	f.leg = 1
	check("RT" in coach.hint(f,1,false,true,false), "right trigger hint")
	for i in 3:
		f.tick += 1
		f.valid[1] += 1
		f.down[0] = true
		coach.observe(f.duplicate(true),layout,1,0)
		coach.observe(f.duplicate(true),layout,1,0)
		check("松开" in coach.hint(f,1,true,false,false), "release after power stroke")
		f.tick += 1
		f.down[0] = false
		coach.observe(f.duplicate(true),layout,1,0)
		check(coach.hint(f,1,false,true,false).is_empty() == (i == 2), "fade after three distinct strokes")
	check(coach.hint(f,1,true,true,false).is_empty(), "release mastered")
	for i in 2:
		f.attempt += 1
		f.reason = "relay"
		coach.observe(f.duplicate(true),layout,1,0)
		check(coach.hint(f,1,false,true,false).is_empty() == (i == 0), "repeat failure restores help")
	f.trail.segment = &"creek"
	f.speed = 6.0
	for i in 2:
		f.tick += 1
		f.braking = 0
		coach.observe(f.duplicate(true),layout,1,0)
		check("LT" in coach.hint(f,1,false,true,false), "both brake on wet bridge")
		f.tick += 1
		f.braking = 2
		coach.observe(f.duplicate(true),layout,1,0)
	check(coach.hint(f,1,false,true,false).is_empty(), "braking mastered")
	f.braking = 0
	f.trail.segment = Forest.SHORT
	for i in 2:
		f.tick += 1
		f.trail.s = Forest.LIP - 4.0
		f.crouching = 2
		f.compression = 0.075
		coach.observe(f.duplicate(true),layout,1,0)
		check("蓄力 W" in coach.hint(f,1,false,false,false), "preload cue")
		f.tick += 1
		f.trail.s = Forest.LIP - 1.0
		f.crouching = 0
		coach.observe(f.duplicate(true),layout,1,0)
		check("松开 A" in coach.hint(f,1,false,true,false), "unload cue")
		f.tick += 1
		f.trail.s = Forest.DECK + 2
		f.jumps += 1
		coach.observe(f.duplicate(true),layout,1,0)
	check(coach.successes[Coach.UNLOAD] == 2, "landed after unloading twice")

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
	check(hud.map_picker and hud.map_buttons.size() == 3 and not hud.address.visible, "map selection and all route previews")
	await snap("map-selection")
	hud._select_map(&"forest_bridge")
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
	lessons(initial, room.layout)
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
	hud._process(0.15)
	check("左脚" in hud.marker.caption.text and "空格" in hud.marker.caption.text, "local marker matches leg")
	await snap("pedal")
	hud.hints = false
	hud._process(0)
	check(not hud.marker.visible, "hide local teaching independently of physics")
	hud.hints = true
	var cp := initial.duplicate(true)
	cp.cp = 1
	cp.trail.last_split = PackedInt32Array([3,0,0])
	cp.relay = 105
	cp.experience = PackedInt32Array([600,600])
	room.sample = cp
	var payload := room._motion_payload()
	check(not payload.has("relay") and room.sample.relay == 105, "counter packing leaves authority intact")
	check(not payload.has("experience") and not payload.has("velocity") and payload.trail.back() == cp.experience, "compact trail wire format")
	var guest := Room.new()
	guest.route = room.route
	root.add_child(guest)
	guest.state = Room.State.RUNNING
	guest.attempt = cp.attempt
	guest.playback.clear(cp.attempt)
	guest._motion(payload)
	for key in Room.TRAIL_COUNTERS:
		check(guest.sample[key] == cp[key], "counter round trip " + key)
	check(guest.sample.get("experience") == cp.experience,"guest decodes synchronized timing")
	check(guest.sample.trail.last_split == cp.trail.last_split, "previous segment counters")
	check(guest.sample.relay == 105, "relay clock survives compact motion")
	guest.free()
	hud._process(0)
	check("检查点" in hud.toast.text and "空踩 3" in hud.toast.text and hud.toast.modulate.a == 1.0, "checkpoint animation starts")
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
	final.team = {"left":93,"right":91,"best":38,"retries":2}
	final.cp = 6
	final.review = {"first_pair":68,"segments":[]}
	for i in 7:
		final.review.segments.append({"misses":i%2,"retries":int(i in [1,4]),"causes":{},"windows":0,"unlocks":0})
	final.review.segments[4].windows = 2
	final.review.segments[4].unlocks = 1
	final.review.segments[4].causes = {"timber":1}
	check("红灯" in Experience.advice(final.review.segments),"failure takes precedence over missed strokes")
	final.experience = PackedInt32Array([4200,600,1200,1800,2400,3000,3600,4200])
	final.trail.path = [&"camp",&"rise",&"bends",&"logs",&"gate",&"creek",&"summit"]
	room.sample = final
	room.run.finished = true
	hud._process(0)
	hud._process(0)
	check(hud.finish_drawn and is_instance_valid(hud.finish_panel),"settlement built once")
	check("38 脚" in hud.team_line.text and "2 次" in hud.team_line.text,"team result rendered")
	var revision := Experience.record_revision(room.config_id(),final,true)
	hud.race_records.open(room.layout, revision)
	var best: Dictionary = hud.race_records.lookup(Room.Drill.FULL,1,room.assist)
	check(best.get("wins") == 1 and best.get("best") == 4200,"record exactly once")
	var shortcut := final.duplicate(true)
	shortcut.trail.path[5] = &"jump"
	check(Experience.record_revision(room.config_id(),shortcut,true) != revision,"separate branch records")
	check(Experience.record_revision(room.config_id(),final,false) != revision,"separate cooperative records")
	await snap("settlement")
	room.records.record(Room.Drill.FULL,1,room.assist,4200)
	var old_score := room.records.lookup(Room.Drill.FULL,1,room.assist)
	var pad := InputEventJoypadButton.new()
	pad.pressed = true
	pad.button_index = JOY_BUTTON_Y
	check(hud.navigate(pad) and room.run.trial,"Y starts trial from settlement")
	check(current_scene.get_node("Rider").position.z < -450,"countdown at trial start")
	for i in 3:
		room.tick_at = 0
		room._process(0)
	check(room.sample.cp == 4 and room.sample.trail.segment == &"gate","trial starts at gate")
	hud._process(0)
	check(hud.meter.size.x < 1.0, "section meter begins at zero")
	var left := Experience.remaining(room.layout,room.sample)
	check(left > 200 and left < 300,"remaining stops at CP06")
	room.bike.crank.relay = Room.Bike.Crank.FALL_TICKS
	room._physics_process(0.0)
	hud._process(0)
	check(room.sample.done and room.sample.trial_failure == "relay","trial failure settles")
	check(room.sample.review.segments[4].causes == {"relay":1},"failure on current segment")
	check(room.sample.review.segments[4].retries == room.sample.team.retries,"failure is not another retry")
	check(room.records.lookup(Room.Drill.FULL,1,room.assist) == old_score,"practice untouched")
	check(hud.race_records.lookup(Room.Drill.FULL,1,room.assist) == best,"finish untouched")
	await snap("trial-failed")
	room.quick_replay()
	check(not room.run.trial and room.run.checkpoint == 0, "exit trial on full replay")
	check(hud.coach.previous.is_empty() and room.run.retries == 0, "clean tutorial and counters on replay")
	check(room.state == Room.State.COUNTDOWN and room.run.ride_ticks == 0 and room.seats == [1,2], "practice quick replay")
	room.leave()
	hud._switch_map()
	hud._toggle_intro()
	hud._select_map(&"park")
	await scene_changed
	var pine: Room = current_scene.get_node("Session")
	check(not pine.route and not current_scene.get_node("HUD").intro_enabled,"map scene switch and camera preference")
	print("ride experience checks finished")
	quit(int(failed))
