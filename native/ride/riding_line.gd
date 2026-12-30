extends RefCounted

## Read-only line guidance for the practice partner and keyboard replays.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Layout = preload("res://levels/park_layout.gd")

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

static func command(f: Dictionary, side: int, layout: Layout, lead_stop := true) -> Dictionary:
	var m: float = -f.position.z
	var desired := steer(f, layout)
	var lean: bool = desired-f.steer > 0.012 if side==0 else f.steer-desired > 0.012
	if f.has("trail"):
		var stop := false
		var load_bike := false
		var pace := 4.2
		if f.trail.route == Forest.ID:
			var s: float = f.trail.s
			if f.trail.segment == &"gate":
				stop = Timber.should_brake(f.trail.timber, s, f.speed)
			if f.trail.segment == Forest.SHORT:
				if s > 12 and s < Forest.LIP:
					pace = 9.0
				load_bike = s > Forest.LIP - 9 and s < Forest.LIP - 1.4
		var push: bool = not stop and f.leg == side and (f.active == side or f.speed < pace)
		return {"lean":int(lean),"brake":int(stop),"pedal":1000 if push else 0,"crouch":int(load_bike)}
	var brake: bool = lead_stop and f.gate==layout.gate_count and m > layout.wet_start + 3 and m < layout.wet_end - 1 and not f.wet_stop
	var speed := 4.2 if f.gate < layout.gate_count else (6.0 if m < layout.wet_start + 2 else 9.5)
	var pedal: bool = not brake and f.leg==side and (f.active==side or f.speed<speed)
	return {"lean":int(lean),"brake":int(brake),"pedal":1000 if pedal else 0,
		"crouch":int(m > layout.ramp_start - 4 and m < layout.lip - 1.5)}
