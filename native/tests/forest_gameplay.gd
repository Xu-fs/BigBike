extends SceneTree
## Headless verification of challenge policies and real tyre traction.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Bike = preload("res://physics/bike.gd")
const Road = preload("res://levels/trail_road.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failed = true

func frame(section: StringName, s: float, left: float, v: float, phase := 0) -> Dictionary:
	return {"trail":{"segment":section,"s":s,"left":left,"timber":phase},
		"speed":v,"braking":0,"crouching":0,"sliding":false,"air":false}

func run() -> void:
	var route := Forest.build()
	check(route.validate(),"revised forest topology")
	var slow := frame(Forest.SHORT,Forest.LIP-30,100,4.2)
	slow.leg = 0
	slow.active = -1
	check("速度不足" in Challenges.action_tip(slow,0),"early speed check")
	slow.speed = 7.5
	check(not Challenges.below_jump_target(slow),"at target speed")
	slow.speed = 4.2
	slow.trail.s = Forest.LIP-8
	check("下压" in Challenges.action_tip(slow,0),"loading takes priority")
	var bends := route.find(&"bends")
	var signs: Array[int] = []
	for m in range(5, floori(bends.length_m())-5, 2):
		var before: Vector3 = bends.sample(m-3).forward
		var after: Vector3 = bends.sample(m+3).forward
		var turn := before.cross(after).y
		if absf(turn)>0.55:
			var direction := int(signf(turn))
			if signs.is_empty() or signs.back()!=direction:
				signs.append(direction)
	check(signs.size()>=3,"alternating tight turns")
	check(Challenges.brake(frame(&"gate",Timber.AT-6,20,5,Timber.LOWER)),"closed gate braking")
	check(not Challenges.brake(frame(&"gate",Timber.AT-6,20,5,0)),"open gate")
	check(Challenges.phase(frame(&"gate",Timber.AT+2,20,4))==&"fork","fork cue")
	check(not Challenges.brake(frame(&"camp",12,30,6)),"ordinary road unaffected")
	check(Challenges.brake(frame(&"creek",12,30,6)),"overspeed on wet deck")
	check(not Challenges.brake(frame(&"creek",12,30,3)),"safe wet deck pace")
	check(Challenges.brake(frame(&"bends",12,30,5)),"hairpin overspeed")
	check(Challenges.crouch(frame(Forest.SHORT,Forest.LIP-5,30,8)),"load before lip")
	check(not Challenges.crouch(frame(Forest.SHORT,Forest.LIP-0.8,30,8)),"release at lip")
	check(Challenges.pace(frame(&"summit",100,25,4))>Challenges.pace(frame(&"summit",10,100,4)),
		"final straight sprint target")
	var dry: Dictionary = await brake_probe(route.find(&"camp"),4)
	# Straight portion of the long creek bridge; real road collider selects wet coefficients.
	var wet_at := float(route.find(&"creek").project(Vector3(-22,0.5,-626)).s)
	var wet: Dictionary = await brake_probe(route.find(&"creek"),wet_at)
	check(dry.stopped and wet.stopped,"both surfaces safely stop")
	check(absf(dry.grip-0.83)<0.001 and absf(wet.grip-0.31)<0.001,"actual wheel friction coefficients")
	check(wet.distance > dry.distance*1.2,"wet braking distance exceeds dry")
	print("FOREST GAMEPLAY turns=",signs," dry=",dry," wet=",wet)
	print("forest gameplay checks finished")
	quit(int(failed))

func brake_probe(seg: Road.Segment, at: float) -> Dictionary:
	var park := Node3D.new()
	root.add_child(park)
	var road := Road.new()
	road.segment = seg
	park.add_child(road)
	var bike := Bike.new()
	park.add_child(bike)
	var f := seg.sample(at)
	bike.basis = Basis.looking_at(f.forward,f.up)
	bike.position = f.center+bike.basis.y*bike.cfg.center_height
	bike.linear_velocity = f.forward*6.0
	bike.brakes = [true,true]
	var start := bike.position
	var ratio := 0.0
	var stopped := false
	for tick in 180:
		await physics_frame
		var load: float = bike.loads[0]+bike.loads[1]
		if load>10:
			ratio = (bike.caps[0]+bike.caps[1])/load
		if tick>3 and absf(bike.linear_velocity.dot(f.forward))<0.08:
			stopped = true
			break
	var result := {"distance":bike.position.distance_to(start),"grip":ratio,"stopped":stopped}
	park.free()
	await physics_frame
	return result
