extends "res://mtb/parts.gd"
## Rider space is metres, +X right, -Z forward. Wheel order here is rear,
## front, opposite the order of the authority's contact rays.
const Tuning = preload("res://physics/tuning.gd")
const BB := Vector3(0,0.37,0.13)
const HEAD := Vector3(0,0.952,-0.396)
const SEAT := Vector3(0,0.947,0.261)
const PIVOT := Vector3(0,0.451,0.154)
const ROCKER := Vector3(0,0.204,-0.064)
const GRIP := Vector3(0.324,0.097,0.019)
const PEDAL := Vector3(0.147,0.013,0)
var cfg := Tuning.new()
var wheels: Array[Node3D] = []
var pedals: Array[Node3D] = []
var grips: Array[Node3D] = []
var fork_legs: Array[Node3D] = []
var sliders: Array[Node3D] = []
var calipers: Array[Node3D] = []
var frame: Node3D
var saddle: Node3D
var bars: Node3D
var crank: Node3D
var cassette: Node3D
var swing: Node3D
var damper: Node3D
var piston: Node3D
var chain: Node3D

func build(root: Node3D) -> void:
	for i in 2:
		_wheel()
		var wheel := part(root,["RearWheel","FrontWheel"][i])
		wheel.position = Vector3(0,cfg.radius,(0.5-i)*cfg.wheelbase)
		wheels.append(wheel)
		var side := 1.0 if i else -1.0
		var clamp_center := Vector3(-0.058,0.079,side*0.046)
		box(clamp_center,Vector3(0.039,0.046,0.076),PAINT,METAL,Basis(X,side*0.55))
		tube(clamp_center-X*0.012,Vector3(-0.071,0.055,0.019 if i else -0.071),0.012,SLATE,METAL)
		for j in [-1,1]:
			var bolt := clamp_center+Vector3(-0.023,j*0.012,-side*j*0.018)
			tube(bolt,bolt+X*0.012,0.006,STEEL,METAL)
		calipers.append(part(root,"Caliper%d"%i))
	_chassis(root)
	_steering(root)
	_drive(root)
	update(0.44,0,0,0)

func _wheel() -> void:
	ring(Vector3.ZERO,0.328,0.065,0.071,Color("1c2128"),RUBBER)
	ring(Vector3.ZERO,0.292,0.022,0.036,SLATE,CARBON)
	tube(-X*0.058,X*0.058,0.022,BLACK,METAL)
	for side in [-1,1]:
		ring(X*0.032*side,0.322,0.012,0.008,Color("ac7551"),RUBBER)
		ring(X*0.018*side,0.287,0.003,0.003,STEEL,METAL)
		tube(X*0.028*side,X*0.035*side,0.031,PAINT,METAL)
	for k in 28:
		var a := k*TAU/28
		var hub := X*(0.032 if k%2 else -0.032)
		tube(hub+Y.rotated(X,a+(-0.45 if k%4<2 else 0.45))*0.026,
			Y.rotated(X,a)*0.289,0.00145,STEEL,METAL,-1,5)
	# Alternating shoulder knobs flank paired chevrons on the centre tread.
	for k in 52:
		for side in [-1,1]:
			var turn := Basis(X,k*TAU/52)
			box(turn*Vector3(side*0.011,0.36,0),Vector3(0.019,0.014,0.021),
				BLACK,RUBBER,turn*Basis(Y,side*0.39))
			turn *= Basis(X,PI/52)
			box(turn*Vector3(side*0.029,0.346,0),Vector3(0.018,0.016,0.026),
				BLACK,RUBBER,turn*Basis(Z,-side*0.75))
	# Vented rotor with a floating braking track, spokes and six mounting bolts.
	var disc := -X*0.058
	for r: float in [0.079,0.099]:
		ring(disc,r,0.007,0.004,STEEL,METAL)
	for k in 30:
		var d := Y.rotated(X,k*TAU/30)
		box(disc+d*0.089,Vector3(0.003,0.02,0.011),STEEL,METAL,Basis(X,k*TAU/30+0.22))
		if k%5 == 0:
			tube(disc+d*0.018,disc+d.rotated(X,0.36)*0.08,0.005,SLATE,METAL)
			tube(disc+d*0.018,disc+d*0.018-X*0.007,0.0045,STEEL,METAL)

func _chassis(root: Node3D) -> void:
	var seat_joint := SEAT.lerp(BB,0.31)
	var head_low := HEAD + Vector3(0,-0.12,-0.045)
	tube(BB,head_low,0.051,PAINT,SATIN,0.042,16)
	tube(BB,BB.lerp(head_low,0.34),0.053,SLATE,CARBON,0.05,16)
	for t: float in [0.35,0.39,0.43]:
		tube(BB.lerp(head_low,t),BB.lerp(head_low,t+0.022),0.05,FIRE,SATIN,-1,16)
	tube(head_low,HEAD,0.046,PAINT,SATIN,0.038)
	tube(seat_joint,HEAD-Y*0.041,0.025,PAINT,SATIN,0.038)
	tube(BB,seat_joint,0.034,PAINT,SATIN,0.028)
	tube(seat_joint,seat_joint.lerp(SEAT,0.49),0.025,BLACK,METAL)
	tube(BB-X*0.077,BB+X*0.077,0.041,BLACK,METAL)
	tube(PIVOT-X*0.057,PIVOT+X*0.057,0.024,STEEL,METAL)
	cable(HEAD+Vector3(-0.043,-0.11,-0.03),HEAD+Vector3(-0.064,-0.24,0.074),
		BB+Vector3(-0.058,0.12,-0.124),PIVOT-X*0.056,0.004,BLACK)
	frame = part(root,"MainTriangle")
	tube(seat_joint.lerp(SEAT,0.46),SEAT,0.018,SLATE,CARBON)
	oval(SEAT,Vector3(0.155,0.056,0.273),BLACK,RUBBER)
	oval(SEAT+Vector3(0,0.009,-0.105),Vector3(0.078,0.035,0.124),SLATE,RUBBER)
	saddle = part(frame,"Dropper")
	# Rear triangle is authored along local +Z, pinned at the main pivot.
	for side in [-1,1]:
		var dropout := Vector3(side*0.066,0,0.464)
		tube(X*side*0.041,dropout,0.022,SLATE,CARBON,0.014)
		var rocker := Vector3(side*0.055,0.216,0.035)
		tube(dropout,rocker,0.014,PAINT,SATIN,0.019)
		tube(rocker,ROCKER+X*side*0.055,0.017,SLATE,METAL)
		tube(rocker,X*side*0.041,0.019,SLATE,CARBON)
		tube(rocker,rocker+X*side*0.018,0.017,GOLD,METAL)
	tube(ROCKER-X*0.063,ROCKER+X*0.063,0.014,STEEL,METAL)
	cable(-X*0.056,Vector3(-0.074,0.035,0.09),Vector3(-0.081,0.02,0.33),
		Vector3(-0.072,0.059,0.405),0.004,BLACK)
	swing = part(root,"RearTriangle")
	tube(Vector3.ZERO,Y*0.2,0.032,BLACK,METAL)
	for t: float in [0.028,0.046,0.178,0.192]:
		tube(Y*t,Y*(t+0.008),0.035,GOLD,METAL)
	tube(Z*0.044+Y*0.04,Z*0.044+Y*0.135,0.021,SLATE,METAL)
	tube(Z*0.044+Y*0.135,Z*0.044+Y*0.146,0.022,PAINT,METAL)
	tube(X*0.035,-X*0.035,0.016,STEEL,METAL)
	damper = part(root,"ShockBody")
	tube(Vector3.ZERO,Y*0.17,0.017,STEEL,METAL)
	tube(Vector3.ZERO,Y*0.027,0.026,PAINT,METAL)
	piston = part(root,"ShockShaft")

func _steering(root: Node3D) -> void:
	tube(Vector3.ZERO,Vector3(0,0.061,-0.047),0.026,BLACK,METAL)
	for i in 2:
		var s := i*2-1
		var center := Vector3(0,0.061,-0.047)
		var bend := center+Vector3(s*0.138,0.026,0.028)
		var grip := Vector3(s*GRIP.x,GRIP.y,GRIP.z)
		tube(center,bend,0.019,SLATE,CARBON,0.014)
		tube(bend,grip,0.014,SLATE,CARBON)
		tube(grip-X*s*0.07,grip+X*s*0.071,0.02,BLACK,RUBBER)
		for k in range(-6,7):
			var point := grip+X*s*0.011*k
			tube(point,point+X*s*0.003,0.021,TEAM[i] if absi(k)==6 else SLATE,RUBBER)
		var lever := grip-X*s*0.086
		tube(lever,lever-Z*0.057-Y*0.026,0.012,BLACK,METAL)
		tube(lever-Z*0.057-Y*0.026,grip-Z*0.044-Y*0.039,0.007,STEEL,METAL)
		cable(lever,Vector3(s*0.23,0.04,-0.24),Vector3(-s*0.12,-0.175,-0.21),
			Vector3(-s*0.042,-0.116,-0.033),0.004,BLACK)
		tube(Vector3.ZERO,Vector3(s*0.078,-0.103,-0.039),0.023,BLACK,METAL)
	bars = part(root,"Cockpit")
	for i in 2:
		var s := i*2-1
		var anchor := Node3D.new()
		anchor.name = "Grip%d"%i
		bars.add_child(anchor)
		anchor.position = Vector3(s*GRIP.x,GRIP.y,GRIP.z)
		grips.append(anchor)
		tube(Vector3.ZERO,Y*0.316,0.026,SLATE,CARBON,0.031)
		tube(Y*0.207,Y*0.273,0.032,PAINT)
		tube(Y*0.303,Y*0.322,0.033,BLACK,RUBBER)
		tube(-X*0.012,X*0.012,0.016,STEEL,METAL)
		if i==0:
			cable(Z*0.048+Y*0.064,Z*0.08+Y*0.15,Z*0.037+Y*0.25,Y*0.311,0.004,BLACK)
		fork_legs.append(part(root,"Lower%d"%i))
		tube(Vector3.ZERO,Y*0.263,0.019,GOLD,METAL)
		tube(Vector3.ZERO,Y*0.036,0.026,BLACK,METAL)
		sliders.append(part(root,"Stanchion%d"%i))

func _sprocket(x: float, r: float, teeth: int, color: Color) -> void:
	ring(X*x,r-0.007,0.013,0.005,color,METAL)
	for j in teeth:
		var b := Basis(X,j*TAU/teeth)
		box(X*x+b.y*r,Vector3(0.004,0.01,0.007),color,METAL,b)
	for j in 6:
		tube(X*x,X*x+Y.rotated(X,j*TAU/6)*(r-0.006),0.005,color,METAL,-1,6)

func _drive(root: Node3D) -> void:
	_sprocket(0.072,0.083,38,BLACK)
	for i in 2:
		var s := i*2-1
		var pin := X*0.089*s - Y*cfg.crank_length*s
		tube(X*0.089*s,pin,0.021,SLATE,METAL,0.014)
		tube(pin,pin+X*s*0.058,0.01,STEEL,METAL)
	crank = part(root,"Crank")
	for i in 2:
		box(Vector3.ZERO,Vector3(0.104,0.026,0.103),BLACK,METAL)
		for s in [-1,1]:
			box(Z*s*0.047,Vector3(0.104,0.025,0.012),TEAM[i],METAL)
		pedals.append(part(root,"Pedal%d"%i))
	for j in 7:
		_sprocket(0.046+0.0052*j,0.086-0.007*j,38-3*j,STEEL if j%2 else SLATE)
	cassette = part(root,"Cassette")
	# Two runs of outer plates, alternating pins, and wrapped end links.
	for side in [-1,1]:
		var a := Vector3(0.072,side*0.083,0)
		var b := Vector3(0.072,side*0.051,0.48)
		tube(a,b,0.004,BLACK,METAL,-1,6)
		for i in 36:
			var pos := a.lerp(b,(i+0.5)/36.0)
			box(pos,Vector3(0.009,0.009,0.011),STEEL,METAL,Basis(X,0.067*side))
			tube(pos-X*0.006,pos+X*0.006,0.0025,BLACK,METAL,-1,5)
	for end in 2:
		var r := 0.051 if end else 0.083
		var count := 12 if end else 19
		for i in count:
			var turn := Basis(X,(1 if end else -1)*PI*(i+0.5)/count)
			box(Vector3(0.072,0,end*0.48)+turn.y*r,Vector3(0.009,0.009,0.012),STEEL,METAL,turn)
	chain = part(root,"Chain")

func update(angle: float, steer: float, spin: float, sag: float, fold := 0.0) -> void:
	var drop := -Y*sag
	frame.position = drop
	saddle.position = SEAT.direction_to(BB)*0.072*fold
	bars.position = HEAD+drop
	bars.rotation.y = steer
	crank.position = BB+drop
	crank.rotation.x = -angle
	var rear := wheels[0].position
	cassette.position = rear
	cassette.rotation.x = -angle*cfg.gear
	for i in 2:
		var s := i*2-1
		var yaw := Basis(Y,steer if i else 0.0)
		wheels[i].basis = yaw*Basis(X,-spin)
		calipers[i].transform = Transform3D(yaw,wheels[i].position)
		pedals[i].position = crank.transform*(X*PEDAL.x*s-Y*cfg.crank_length*s)
		var start := wheels[1].position+bars.basis.x*s*0.078
		var top := bars.transform*Vector3(s*0.078,-0.103,-0.039)
		fork_legs[i].transform = Transform3D(Basis(Quaternion(Y,start.direction_to(top))),start)
		sliders[i].transform = Transform3D(Basis(Quaternion(Y,top.direction_to(start))),top)
	for link: Node3D in [swing,chain]:
		var origin := PIVOT+drop if link==swing else crank.position
		var delta := rear-origin
		var scale_z := delta.length()/(0.464 if link==swing else 0.48)
		link.transform = Transform3D(Basis(Quaternion(Z,delta.normalized())).scaled_local(Vector3(1,1,scale_z)),origin)
	var mount := HEAD+drop+Vector3(0,-0.104,0.294)
	var rocker := swing.transform*ROCKER
	damper.transform = Transform3D(Basis(Quaternion(Y,mount.direction_to(rocker))),mount)
	piston.transform = Transform3D(Basis(Quaternion(Y,rocker.direction_to(mount))),rocker)
