extends SceneTree

const Room = preload("res://session.gd")
const Pilot = preload("res://ride/riding_line.gd")
const CameraRig = preload("res://chase.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failed = true

func run() -> void:
	root.add_child(Room.Park.new())
	await physics_frame
	for level in [0,1,2]:
		var crashes := 0
		for hold in [12,24,36,48,60]:
			var rider := Room.Bike.new()
			rider.cfg.assist = level
			root.add_child(rider)
			rider.place()
			rider.handling.lean_keys[0] = true
			rider.crank.input(0,1,1)
			for i in hold:
				await physics_frame
			crashes += int(absf(rider.handling.roll)>0.95)
			rider.free()
		print("assist=",level," startup_falls=",crashes,"/5")
		var first := await course(level,false)
		if level == 2:
			var repeat := await course(level,true)
			check(first==repeat,"camera independence")
	quit(int(failed))

func course(level: int, shake: bool) -> Array:
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.seats.assign([1,2])
	room.state = Room.State.RUNNING
	room.assist = level
	room.spawn("test")
	var camera := Camera3D.new()
	var rider := Node3D.new()
	root.add_child(camera)
	root.add_child(rider)
	var rig := CameraRig.new()
	rig.shake = shake
	var wall := StaticBody3D.new()
	wall.collision_layer = 2
	var block := CollisionShape3D.new()
	block.shape = BoxShape3D.new()
	block.shape.size = Vector3(4,5,0.2)
	wall.add_child(block)
	wall.position = Vector3(0,1,3)
	root.add_child(wall)
	var previous := [{},{}]
	var deviation := 0.0
	var tight := 0.0
	var count := 0
	var seq := 0
	var peak_pitch := 0.0
	var peak_roll := 0.0
	var cam_roll := 0.0
	var cam_pitch := 0.0
	var clips := 0
	var blocked := 0
	var landing := 0.0
	var path := []
	for i in 4200:
		var f := room.sample
		if f.done or f.attempt > 1:
			break
		rider.position = f.position
		rider.rotation.y = f.heading
		var old_y := camera.position.y
		rig.follow(camera,rider,f,1.0/60,0,0.29,5.65)
		clips += int(rig.shortened)
		var eye := rider.position+Vector3.UP*0.78
		var cast := PhysicsRayQueryParameters3D.create(eye,camera.position,2)
		blocked += int(not rider.get_world_3d().direct_space_state.intersect_ray(cast).is_empty())
		cam_roll = maxf(cam_roll,absf(camera.rotation.z))
		cam_pitch = maxf(cam_pitch,absf(camera.rotation.x))
		peak_roll = maxf(peak_roll,absf(f.roll))
		peak_pitch = maxf(peak_pitch,absf(f.pitch))
		if f.meters > room.layout.lip and f.meters < room.layout.lip + 8:
			landing = maxf(landing,absf(camera.position.y-old_y))
		if f.gate < room.layout.gate_count and (f.gate > 0 or f.meters >= room.layout.crossing):
			var loop := int(f.gate / room.layout.gates_per_loop)
			var radius: float = room.layout.radii[loop]
			var center := Vector3((loop*2-1)*radius,0,-room.layout.crossing)
			var error := absf(f.position.slide(Vector3.UP).distance_to(center)-radius)
			deviation += error
			count += 1
			if loop==1:
				tight = maxf(tight,error)
		for side in 2:
			var cmd := Pilot.command(f, side, room.layout, previous[side].get("pedal",0) > 0)
			for action in cmd:
				if previous[side].get(action,0) != cmd[action]:
					seq += 1
					room._apply(side,action,cmd[action],seq,room.attempt)
			previous[side] = cmd
		path.append(room.bike.position)
		await physics_frame
	print("assist=%d shake=%s n=%d gate=%d cp=%d wet=%s jumps=%d end=%s dev=%.4f tight=%.4f raw_deg=%.2f/%.2f cam_deg=%.2f/%.2f shortened=%d blocked=%d landing=%.4f" % [level,shake,path.size(),room.run.gate,room.run.checkpoint,room.run.wet_stop,room.run.jumps,room.bike.position,deviation/maxi(1,count),tight,rad_to_deg(peak_pitch),rad_to_deg(peak_roll),rad_to_deg(cam_pitch),rad_to_deg(cam_roll),clips,blocked,landing])
	check(room.sample.done and room.run.wet_stop and room.run.jumps>0 and room.run.gate==24,"course")
	check(clips>0 and blocked==0 and cam_roll<0.001,"camera")
	room.free()
	camera.free()
	rider.free()
	wall.free()
	return path
