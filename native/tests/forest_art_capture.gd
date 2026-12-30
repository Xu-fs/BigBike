extends SceneTree
## Manual Windows/macOS render inspection; saves images only to BB_QA_DIR.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
func _initialize() -> void:
	run.call_deferred()
func snap(id: String) -> void:
	for n in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	print("CAPTURE ",id," ",root.get_texture().get_image().save_png(OS.get_environment("BB_QA_DIR").path_join(id+".png")))
func run() -> void:
	if OS.get_environment("BB_QA_DIR").is_empty():
		printerr("Set BB_QA_DIR to an existing isolated output directory")
		quit(1)
		return
	change_scene_to_file("res://levels/forest_bridge/forest_bridge.tscn")
	await scene_changed
	var room = current_scene.get_node("Session")
	room.records.path = ""
	room.start_practice()
	room.act("seat",1)
	room.act("ready",1)
	for i in 3:
		room.tick_at = 0
		room._process(0)
	await snap("start")
	room.bike.freeze = true
	current_scene.set_process(false)
	current_scene.get_node("HUD").visible = false
	var camera = current_scene.get_node("Camera")
	for id in ["rise","bends","logs","gate","creek","jump","summit"]:
		var f = room.route.find(id).sample({"rise":63,"bends":80,"logs":65,"gate":47,"creek":100,"jump":66,"summit":122}[id])
		camera.position = f.center-f.forward*10+Vector3(0,5,0)
		camera.look_at(f.center+f.forward*8)
		await snap(id)
	camera.position = Vector3(48,9,-623)
	camera.look_at(Vector3(35,-0.4,-630))
	await snap("jump_gap")
	camera.position = Vector3(-18,9,-622)
	camera.look_at(Vector3(-62,1,-664))
	await snap("waterfall")
	print("DRAW ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)," objects ",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)," primitives ",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	quit()
