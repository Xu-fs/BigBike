extends SceneTree
## Real time, uncapped. Keep the same Jolt rider, AI, scenery and camera at every preset.
const Pilot = preload("res://ride/riding_line.gd")
const Room = preload("res://session.gd")
var session: Room
var previous := [{},{}]
var seq := 0
var stats := {"frame_ms":[],"cpu_ms":[],"gpu_ms":[],"physics_ms":[],"draws":[],"primitives":[]}
var out := OS.get_environment("BB_QA_DIR")

func _initialize() -> void:
	run.call_deferred()

func drive() -> void:
	if session.state != Room.State.RUNNING or session.sample.is_empty():
		return
	for side in 2:
		var cmd := Pilot.command(session.sample,side,session.layout,previous[side].get("pedal",0)>0)
		for action in cmd:
			if previous[side].get(action,0) != cmd[action]:
				seq += 1
				session._apply(side,action,cmd[action],seq,session.attempt)
		previous[side] = cmd

func run() -> void:
	if DisplayServer.get_name()=="headless" or not "--bb-field" in OS.get_cmdline_user_args() or not out.is_absolute_path():
		quit(2)
		return
	var start := Time.get_ticks_usec()
	change_scene_to_file("res://levels/forest_bridge/forest_bridge.tscn")
	await scene_changed
	var game := current_scene
	session = game.get_node("Session")
	for arg in OS.get_cmdline_user_args():
		if arg in ["--quality=0","--quality=1","--quality=2"]:
			game.presentation._select_quality(int(arg.get_slice("=",1)))
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport,true)
	await RenderingServer.frame_post_draw
	var load_ms := (Time.get_ticks_usec()-start)/1000.0
	await process_frame
	# No lobby or local keyboard. Both pedals are driven on real physics ticks.
	session.server = true
	session.seats.assign([1,2])
	session.state = Room.State.RUNNING
	session.spawn("benchmark")
	session.changed.emit()
	physics_frame.connect(drive)
	while session.sample.get("tick",0)<180:
		if session.attempt!=1 or Time.get_ticks_usec()-start>15000000:
			printerr("FAIL benchmark warmup")
			quit(1)
			return
		await process_frame
	await RenderingServer.frame_post_draw
	var began := Time.get_ticks_usec()
	var last := began
	var first_tick: int = session.sample.tick
	while Time.get_ticks_usec()-began<60000000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		stats.frame_ms.append((now-last)/1000.0)
		last = now
		stats.cpu_ms.append(RenderingServer.viewport_get_measured_render_time_cpu(viewport))
		stats.gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		stats.physics_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)*1000.0)
		stats.draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		stats.primitives.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		if session.attempt!=1 or session.paused:
			printerr("FAIL discontinuity")
			quit(1)
			return
	var duration := (last-began)/1000000.0
	var image := root.get_texture().get_image()
	var result := {"device":RenderingServer.get_video_adapter_name(),"os":OS.get_name(),
		"quality":game.presentation.quality,"version":Room.Info.BUILD,"route":session.route.route_id,"fps":stats.frame_ms.size()/duration,
		"load_ms":load_ms,"seconds":duration,"pixels":str(image.get_size()),"logical":str(root.get_visible_rect().size),
		"physics_hz":Engine.physics_ticks_per_second,"first":first_tick,"last":session.sample.tick,
		"cp":session.sample.cp,"valid":session.sample.valid,"msaa":root.msaa_3d,"frames":stats.frame_ms.size()}
	var raw := FileAccess.open(out.path_join("frames.json"),FileAccess.WRITE)
	raw.store_string(JSON.stringify(stats))
	raw.close()
	for key in stats:
		var series: Array = stats[key]
		series.sort()
		result[key] = {"median":series[series.size()>>1],"p95":series[ceili(0.95*series.size())-1],"max":series.back()}
	print("BENCH ",JSON.stringify(result))
	var file := FileAccess.open(out.path_join("summary.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(result,"  "))
	file.close()
	var ok := image.save_png(out.path_join("ride.png")) == OK
	quit(0 if ok and session.sample.cp>=1 and Engine.physics_ticks_per_second==60 else 1)
