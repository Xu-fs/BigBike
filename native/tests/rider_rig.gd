extends SceneTree
const Rider = preload("res://rider.gd")
var rig := Rider.new()
var failed := false
var max_hand := 0.0
var max_foot := 0.0
var max_bone := 0.0
var samples := 0
var closest := INF

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok and not failed:
		printerr("FAIL ",message)
		failed = true

func run() -> void:
	root.add_child(rig)
	var bike := rig.bike
	check(rig.find_children("*","CollisionObject3D",true,false).is_empty(),"visual collision")
	check(is_equal_approx(bike.wheels[0].position.distance_to(bike.wheels[1].position),bike.cfg.wheelbase),"axle spacing")
	check(absf(bike.wheels[0].get_aabb().end.y-bike.cfg.radius)<0.002,"tyre radius")
	var frame := {"attempt":1,"speed":5.0,"pitch":0.0,"roll":0.0,"steer":0.0,
		"air":false,"loads":[400,400],"compression":0.0,"crouching":0}
	var rear_length := bike.damper.position.distance_to(bike.piston.position)
	var fork_length := bike.fork_legs[0].position.distance_to(bike.sliders[0].position)
	for state in ["seated","climb","press","air","landing"]:
		frame.pitch = 0.098 if state=="climb" else 0.0
		frame.air = state=="air"
		frame.crouching = 2 if state=="press" else 0
		frame.compression = 0.078 if state=="press" else 0.0
		for turn in [-1,0,1]:
			frame.roll = turn*bike.cfg.max_lean
			frame.steer = turn*bike.cfg.max_steer
			frame.attempt += 1
			var frozen := frame.duplicate(true)
			for deg in range(361):
				var angle := deg_to_rad(deg)
				if state=="landing":
					frame.air = true
					rig.pose(angle,frame,0.32)
					frame.air = false
					rig.pose(angle,frame,0.047)
				else:
					rig.pose(angle,frame,1.0/60)
				inspect_pose()
			check(frame==frozen,"snapshot mutation")
		match state:
			"climb": check(rig.stand>0.95,"climb")
			"press":
				check(rig.press>0.95 and bike.frame.position.y < -0.07,"compress")
				check(bike.damper.position.distance_to(bike.piston.position)<rear_length-0.01,"rear travel")
				check(bike.fork_legs[0].position.distance_to(bike.sliders[0].position)<fork_length-0.05,"front travel")
			"air": check(rig.tuck>0.95,"takeoff")
			"landing": check(rig.impact>0.9 and bike.frame.position.y < -0.03,"landing")
		print(state," max bone error ",max_bone," nearest elbow/knee ",closest)
	check(samples==5415,"static coverage")
	inspect_blends(frame)
	check(max_hand<0.00001 and max_foot<0.00001,"contact slip")
	check(max_bone<0.0001,"unreachable joint")
	check(closest>0.16,"elbow and knee intersect")
	for i in 90:
		rig.pose(0,frame,1.0/60)
	check(rig.impact<0.001 and absf(bike.frame.position.y)<0.001,"rebound")
	rig.pose(TAU-0.001,frame,0.016)
	var old := rig.kit.thighs[0].position
	rig.pose(0.001,frame,0.016)
	check(old.distance_to(rig.kit.thighs[0].position)<0.001,"phase discontinuity")
	frame.air = true
	rig.pose(0.0,frame,0.4)
	frame.air = false
	frame.attempt += 1
	rig.pose(0.0,frame,0.01)
	check(is_zero_approx(rig.impact) and is_zero_approx(rig.tuck),"respawn")
	rig.pose(0.44)
	check(rig.bike.bars.basis.is_equal_approx(Basis.IDENTITY) and rig.lean==0,"lobby")
	print("RIDER samples=",samples," hand_m=",max_hand," foot_m=",max_foot," bone_m=",max_bone)
	quit(1 if failed else 0)

func inspect_blends(frame: Dictionary) -> void:
	# Cross zero with a late steering correction. Neither limb gets its own phase.
	frame.merge({"angle":TAU-0.06,"steer":-0.34,"air":false,"roll":0.0},true)
	frame.attempt += 1
	rig.follow_sample(frame,0.1,0.016)
	frame.angle = 0.06
	frame.steer = 0.34
	rig.follow_sample(frame,0.5,0.016)
	check(absf(angle_difference(rig.phase,0.0))<0.00001 and is_zero_approx(rig.steering),"correct across zero")
	var old := rig.kit.hands[0].position
	rig.follow_sample(frame,0.25,0.0)
	check(rig.kit.hands[0].position==old,"paused contact")
	for fps in [30,60,144]:
		frame.attempt += 1
		var dt := 1.0/float(fps)
		var stop := frame.duplicate(true)
		stop.merge({"angle":1.0,"rpm":0.0,"active":-1},true)
		rig.follow_sample(stop,1.0,dt)
		stop.angle = 1.16
		for j in ceili(0.05*fps):
			rig.follow_sample(stop,1.0-exp(-28.0*dt),dt)
		check(absf(rig.phase-stop.angle)<0.01,"stationary crank converges in 50 ms")
		frame.attempt += 1
		for i in range(fps*6):
			var t := i*dt
			frame.angle = fposmod(t*7.6,TAU)
			frame.steer = 0.38*sin(t*4.0)
			frame.roll = 0.68*sin(t*4.0)
			frame.pitch = 0.1 if t<2.0 else 0.0
			frame.compression = 0.078 if t>=1.6 and t<2.1 else 0.0
			frame.air = t>=2.1 and t<2.8
			var copy := frame.duplicate(true)
			rig.follow_sample(frame,1.0-exp(-28.0*dt),dt)
			inspect_pose()
			check(frame==copy,"correction modified authority sample")
		print("BLEND fps=",fps," max bone m=",max_bone," clearance m=",closest)

func inspect_pose() -> void:
	samples += 1
	var bike := rig.bike
	var kit := rig.kit
	check(bike.damper.position.distance_to(bike.piston.position)<0.37,"rear shock disconnected")
	check(bike.bars.basis.x.distance_to(bike.wheels[1].basis.x)<0.00001,"steering mismatch")
	check((bike.pedals[0].position+bike.pedals[1].position).distance_to(2*bike.crank.position)<0.00001,"phase opposition")
	for i in 2:
		var s := 2*i-1
		var axle := bike.crank.position+Vector3.RIGHT*s*Rider.Bike.PEDAL.x
		check(absf(axle.distance_to(bike.pedals[i].position)-bike.cfg.crank_length)<0.00001,"crank")
		var sole := kit.shoes[i].global_position
		var deck := bike.pedals[i].to_global(Vector3.UP*0.013)
		max_foot = maxf(max_foot,sole.distance_to(deck))
		max_hand = maxf(max_hand,kit.hands[i].global_position.distance_to(bike.grips[i].global_position))
		var shoulder := kit.torso.transform*Vector3(s*Rider.Kit.SHOULDER.x,Rider.Kit.SHOULDER.y,0)
		var hip := kit.hips.position+Vector3.RIGHT*(0.101*s)
		var elbow := kit.sleeves[i].position
		var knee := kit.thighs[i].position
		check(knee.z < lerpf(hip.z,kit.shins[i].position.z,0.5),"inverted knee")
		check(s*elbow.x > s*shoulder.x,"inverted elbow")
		closest = minf(closest,knee.distance_to(elbow))
		max_bone = maxf(max_bone,absf(shoulder.distance_to(elbow)-Rider.UPPER))
		max_bone = maxf(max_bone,absf(kit.forearms[i].position.distance_to(elbow)-Rider.FORE))
		max_bone = maxf(max_bone,absf(hip.distance_to(knee)-Rider.THIGH))
		max_bone = maxf(max_bone,absf(kit.shins[i].position.distance_to(knee)-Rider.SHIN))
