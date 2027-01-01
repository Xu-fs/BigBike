extends RefCounted

## Read-only line guidance for the practice partner and keyboard replays.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")
const Layout = preload("res://levels/park_layout.gd")
const Crank = preload("res://physics/crank.gd")

# Leave 300 ms for an input to arrive. At cruising speed tap, then freewheel.
static func relay_due(f: Dictionary) -> bool:
	return f.get("relay", -1) >= Crank.WARN_TICKS - 18 and f.active == -1

static func pedal(f: Dictionary, side: int, pace: float, held: bool) -> bool:
	# Once released, an active crank cannot re-engage until the next turn.
	# Speed oscillations must not generate a second press on the same stroke.
	if f.active == side and not held:
		return false
	return f.leg == side and (f.speed < pace or relay_due(f))

static func target(f: Dictionary, layout: Layout) -> Vector3:
	if f.has("trail"):
		return f.trail.aim
	var p: Vector3 = f.position
	var m := -p.z
	if f.gate == 0 and m < layout.crossing-2:
		return Vector3(0,0,-layout.crossing)
	if f.gate >= layout.gate_count:
		return Vector3(0,0,p.z-4.0)
	var loop := int(f.gate / layout.gates_per_loop)
	var r: float = layout.radii[loop]
	var t := atan2(m-layout.crossing,r-(2*loop-1)*p.x)
	if f.gate % layout.gates_per_loop > layout.gates_per_loop / 2 and t < 0:
		t += TAU
	return layout.arc(loop,t+3.3/r)

static func steer(f: Dictionary, layout: Layout) -> float:
	var diff: Vector3 = (target(f, layout)-f.position).slide(Vector3.UP)
	var error := wrapf(atan2(-diff.x,-diff.z)-f.heading,-PI,PI)
	return clampf(atan2(2*1.22*sin(error),maxf(1.5,diff.length())),-0.36,0.36)

static func command(f: Dictionary, side: int, layout: Layout, held: bool, lead_stop := true) -> Dictionary:
	var m: float = -f.position.z
	var desired := steer(f, layout)
	var lean: bool = desired-f.steer > 0.012 if side==0 else f.steer-desired > 0.012
	if f.has("trail"):
		var stop := false
		var load_bike := false
		var pace := 4.2
		if f.trail.route == Forest.ID:
			pace = Challenges.pace(f)
			stop = Challenges.brake(f)
			load_bike = Challenges.crouch(f)
		if f.trail.route == preload("res://levels/mist_ridge.gd").ID:
			pace = 3.65 if f.trail.segment==&"boardwalk" else 4.75
		var push := not stop and pedal(f, side, pace, held)
		return {"lean":int(lean),"brake":int(stop),"pedal":1000 if push else 0,"crouch":int(load_bike)}
	var brake: bool = lead_stop and f.gate==layout.gate_count and m > layout.wet_start + 3 and m < layout.wet_end - 1 and not f.wet_stop
	var speed := 4.2 if f.gate < layout.gate_count else (6.0 if m < layout.wet_start + 2 else 9.5)
	var push := not brake and pedal(f, side, speed, held)
	return {"lean":int(lean),"brake":int(brake),"pedal":1000 if push else 0,
		"crouch":int(m > layout.ramp_start - 4 and m < layout.lip - 1.5)}
