extends RefCounted

# Feedback controller for tests. Produces the same binary inputs as each keyboard.
const Park = preload("res://physics/park.gd")

static func target(f: Dictionary) -> Vector3:
	var p: Vector3 = f.position
	var m := -p.z
	if f.gate == 0 and m < Park.CROSS-2:
		return Vector3(0,0,-Park.CROSS)
	if f.gate >= 24:
		return Vector3(0,0,p.z-4.0)
	var loop := int(f.gate / Park.COUNT)
	var r: float = Park.RADII[loop]
	var t := atan2(m-Park.CROSS,r-(2*loop-1)*p.x)
	if f.gate % Park.COUNT > 6 and t < 0:
		t += TAU
	return Park.arc(loop,t+3.3/r)

static func steer(f: Dictionary) -> float:
	var diff: Vector3 = (target(f)-f.position).slide(Vector3.UP)
	var error := wrapf(atan2(-diff.x,-diff.z)-f.heading,-PI,PI)
	return clampf(atan2(2*1.22*sin(error),maxf(1.5,diff.length())),-0.36,0.36)

static func command(f: Dictionary, side: int) -> Dictionary:
	var m: float = -f.position.z
	var desired := steer(f)
	var lean: bool = desired-f.steer > 0.012 if side==0 else f.steer-desired > 0.012
	var brake: bool = f.gate==24 and m>39 and m<55 and not f.wet_stop
	var speed := 4.2 if f.gate < 24 else (6.0 if m<38 else 9.5)
	var pedal: bool = not brake and f.leg==side and (f.active==side or f.speed<speed)
	return {"lean":int(lean),"brake":int(brake),"pedal":1000 if pedal else 0,
		"crouch":int(m>66 and m<72.5)}
