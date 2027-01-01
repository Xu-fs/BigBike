extends SceneTree
## Optional studio turntable. Write only into a caller-provided QA directory.
const Rider = preload("res://rider.gd")
var rig := Rider.new()
var camera := Camera3D.new()
var out := OS.get_environment("BB_QA_DIR")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if out.is_empty():
		quit(1)
		return
	rig.name = "Rider"
	root.add_child(rig)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_scene(rig,state) != OK or doc.write_to_filesystem(state,out.path_join("BigBike.glb")) != OK:
		quit(1)
		return
	if DisplayServer.get_name()=="headless":
		quit()
		return
	root.add_child(camera)
	camera.fov = 27
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c8d4df")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e5f1ff")
	env.ambient_light_energy = 0.68
	world.environment = env
	root.add_child(world)
	for dir: Vector3 in [Vector3(-46,40,0),Vector3(-24,-138,0)]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = dir
		sun.light_energy = 1.34 if dir.y>0 else 0.7
		sun.shadow_enabled = dir.y>0
		root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color("a7b1b9")
	floor_mesh.material_override = floor_mat
	floor_mesh.scale = Vector3(200,1,200)
	root.add_child(floor_mesh)
	if "--contacts" in OS.get_cmdline_user_args():
		for deg in [359,0,1,45,90,135,180,225,270,315]:
			var sample := {"attempt":1,"angle":deg_to_rad(deg),"steer":0.0}
			rig.follow_sample(sample,1.0,1.0/60)
			await snap("side-%03d"%deg,Vector3(4.4,0.24,0))
			await snap("rear-%03d"%deg,Vector3(-0.72,0.41,4.3))
		quit()
		return
	if "--motion" in OS.get_cmdline_user_args():
		await motion()
		quit()
		return
	await snap("side",Vector3(4.4,0.24,0))
	await snap("front",Vector3(3.35,0.55,-2.64))
	await snap("rear",Vector3(-2.41,0.66,3.57))
	rig.cyclist.hide()
	await snap("bike",Vector3(2.67,0.31,-0.57),Vector3(0,0.54,0))
	await snap("drive",Vector3(2.06,0.14,0.47),Vector3(0,0.475,0.221))
	await snap("brakes",Vector3(-1.96,0.09,-0.83),Vector3(0,0.484,-0.48))
	rig.cyclist.show()
	var frame := {"pitch":0.09,"speed":4.0,"attempt":1}
	rig.pose(1.2,frame,0.2)
	await snap("stand",Vector3(4.52,0.23,0))
	frame.merge({"pitch":0.0,"air":true},true)
	rig.pose(1.5,frame,0.28)
	await snap("air",Vector3(4.4,0.24,0))
	frame.air = false
	rig.pose(1.63,frame,0.05)
	await snap("landing",Vector3(4.4,0.24,0))
	frame.merge({"steer":0.19,"roll":0.42})
	rig.rotation.z = 0.42
	rig.pose(2.4,frame,0.8)
	await snap("turn",Vector3(0,0.65,4.67),Vector3(-0.41,0.87,0))
	print("Studio draw calls ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()

func snap(id: String, offset: Vector3, target := Vector3(0,0.918,0)) -> void:
	camera.position = target+offset
	camera.look_at(target)
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var error := root.get_texture().get_image().save_png(out.path_join(id+".png"))
	print("CAPTURE ",id," ",error)

func motion() -> void:
	# Synthetic samples exercise the real rig without network or game input.
	var frame := {"attempt":1,"speed":5.0}
	var angle := 0.44
	for i in 300:
		var t := i/30.0
		var yaw := -0.84+2.42*smoothstep(0,6,t)-1.51*smoothstep(6,8,t)
		var turn := sin(PI*clampf((t-4.2)/2.9,0,1))
		var jump := clampf((t-7.7)/0.54,0,1)
		frame.roll = 0.46*turn
		frame.steer = 0.18*turn
		frame.pitch = 0.085*(smoothstep(1.5,2.2,t)-smoothstep(3.6,4.2,t))
		frame.compression = 0.075*(smoothstep(7.14,7.56,t)-smoothstep(7.56,7.71,t))
		frame.air = jump>0 and jump<1
		frame.spin = t*9.4
		angle += 0.181 if t<7.23 or t>8.46 else 0.0
		rig.position.y = 1.32*jump*(1-jump)
		rig.rotation.z = frame.roll
		rig.pose(angle,frame,1.0/30)
		var target := Vector3(-0.44*turn,0.93+rig.position.y*0.52,0)
		camera.position = target+Vector3(4.81,0.49,0).rotated(Vector3.UP,-yaw)
		camera.look_at(target)
		await RenderingServer.frame_post_draw
		var err := root.get_texture().get_image().save_jpg(out.path_join("motion%03d.jpg"%i),0.96)
		if err!=OK:
			push_error("Motion capture failed")
			return
