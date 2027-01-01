extends Node3D
## One visual rig shared by the lobby, practice, host and guest. All input
## comes from the same interpolated render sample. Never modify the sample.
const Bike = preload("res://mtb/bicycle.gd")
const Kit = preload("res://mtb/cyclist.gd")
const THIGH := 0.45
const SHIN := 0.433
const UPPER := 0.318
const FORE := 0.276

var bike := Bike.new()
var kit := Kit.new()
var cyclist := Node3D.new()
var phase := 0.44
var steering := 0.0
var stand := 0.0
var tuck := 0.0
var press := 0.0
var lean := 0.0
var impact := 0.0
var _air_time := 0.0
var _sag := 0.0
var _attempt := -1

func _ready() -> void:
	bike.build(self)
	cyclist.name = "Cyclist"
	add_child(cyclist)
	kit.build(cyclist)
	pose(phase)

# Filter the contact targets once before solving both sides. New attempts
# snap to their own pose, never through the last turn of a previous attempt.
func follow_sample(frame: Dictionary, weight: float, dt: float) -> void:
	if _attempt != frame.attempt or weight >= 1.0:
		pose(frame.angle,frame,dt)
	elif dt > 0.0:
		# Playback already buffers the guest pose. Once the crank is at rest,
		# settle the feet together without a second long interpolation tail.
		var pedal_weight := weight
		if frame.get("active") == -1 and frame.get("rpm") == 0.0:
			pedal_weight = maxf(weight, 1.0-exp(-85.0*dt))
		_solve(lerp_angle(phase,frame.angle,pedal_weight),lerpf(steering,frame.steer,weight),frame,dt)

func pose(angle: float, frame: Dictionary = {}, dt := 0.0) -> void:
	_solve(angle,frame.get("steer",0.0),frame,dt)

func _solve(angle: float, steer: float, frame: Dictionary, dt: float) -> void:
	steering = steer
	phase = angle
	var attempt := int(frame.get("attempt",-1))
	var reset := frame.is_empty() or _attempt != attempt
	_attempt = attempt
	if reset:
		_air_time = 0.0
		impact = 0.0
	var air := bool(frame.get("air",false))
	var speed := float(frame.get("speed",0.0))
	var slope := float(frame.get("pitch",0.0))
	var compression := clampf(frame.get("compression",0.0),0.0,0.078)
	var load_sum := 0.0
	if frame.has("loads"):
		load_sum = frame.loads[0]+frame.loads[1]
	# A single airborne-to-ground transition triggers a short compression.
	# Reject one-frame chatter and clear all history on a respawn.
	impact *= exp(-8.5*dt)
	if air:
		_air_time += dt
	elif _air_time > 0:
		impact = maxf(impact,smoothstep(0.035,0.26,_air_time))
		_air_time = 0.0
	var blend := 1.0 if reset else 1.0-exp(-10*dt)
	var fast := 1.0 if reset else 1.0-exp(-23*dt)
	var climb := smoothstep(0.012,0.064,slope)*smoothstep(0.3,1.4,speed)
	var crouch := maxf(compression/0.078,float(frame.get("crouching",0))*0.5)
	stand = lerpf(stand,0.0 if air else climb*(1.0-crouch),blend)
	press = lerpf(press,0.0 if air else crouch,fast)
	tuck = lerpf(tuck,float(air),1.0 if reset else 1.0-exp(-15*dt))
	lean = lerpf(lean,clampf(frame.get("roll",0.0),-0.72,0.72),blend)
	var bump := clampf((load_sum-805)*0.000022,0.0,0.023)
	_sag = lerpf(_sag,clampf(compression+0.063*impact+bump,0,0.095),fast)
	bike.update(phase,steering,frame.get("spin",0.0),_sag,maxf(tuck,maxf(impact,press)))
	_body()

func _body() -> void:
	var fold := maxf(press,maxf(tuck,impact))
	var sway := sin(phase)*stand
	var pelvis := Vector3(0.026*sway-0.049*lean,
		1.062-_sag+stand*0.099-fold*0.037,0.234-0.122*stand-0.137*fold)
	var back := Basis(Vector3.BACK,0.19*lean-0.046*sway)*Basis(Vector3.RIGHT,-0.727-0.26*fold-0.046*stand)
	kit.hips.position = pelvis
	kit.torso.transform = Transform3D(back,pelvis)
	var neck := kit.torso.transform*Vector3(0,0.589,0)
	kit.head.position = neck+Vector3(-0.022*lean,0.12,-0.088)
	kit.head.basis = Basis(Vector3.UP,lean*0.32)*Basis(Vector3.BACK,-0.25*lean)*Basis(Vector3.RIGHT,-0.074-0.14*fold)
	for i in 2:
		var s := i*2-1
		var hip := pelvis+Vector3(0.101*s,0,0)
		kit.shoes[i].position = bike.pedals[i].position+Vector3.UP*Bike.PEDAL.y
		var ankle := kit.shoes[i].transform*Kit.ANKLE
		var knee := _joint(hip,ankle,THIGH,SHIN,Vector3(s*(0.13+0.2*tuck),0,-1))
		_align(kit.thighs[i],knee,hip)
		_align(kit.shins[i],ankle,knee)
		var shoulder := kit.torso.transform*Vector3(s*Kit.SHOULDER.x,Kit.SHOULDER.y,0)
		kit.hands[i].transform = bike.bars.transform*bike.grips[i].transform
		var wrist := kit.hands[i].transform*Kit.WRIST
		var elbow := _joint(shoulder,wrist,UPPER,FORE,Vector3(0.84*s,-0.7,0.72))
		_align(kit.sleeves[i],elbow,shoulder)
		_align(kit.forearms[i],wrist,elbow)

# Two-bone IK. Project the bend preference onto the plane normal to the
# shoulder-wrist / hip-ankle axis, avoiding a knee flip across crank zero.
static func _joint(a: Vector3, b: Vector3, upper: float, lower: float, pole: Vector3) -> Vector3:
	var axis := a.direction_to(b)
	var distance := a.distance_to(b)
	var along := (distance*distance+upper*upper-lower*lower)/(2.0*distance)
	var height := sqrt(maxf(0,upper*upper-along*along))
	return a+axis*along+pole.slide(axis).normalized()*height

static func _align(part: Node3D, start: Vector3, end: Vector3) -> void:
	var y := start.direction_to(end)
	var z := Vector3.RIGHT.cross(y).normalized()
	part.transform = Transform3D(Basis(y.cross(z),y,z),start)
