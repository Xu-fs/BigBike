extends SceneTree
const Segment = preload("res://levels/trail_segment.gd")
const Park = preload("res://physics/park.gd")
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)

func _initialize() -> void:
	var road := Segment.new()
	road.segment_id = &"climb"
	road.curve = Curve3D.new()
	road.curve.add_point(Vector3.ZERO)
	road.curve.add_point(Vector3.ZERO)
	check(not road.validate() and road.sample(1).is_empty(), "zero length")
	road.curve.set_point_position(1,Vector3(0,3,-4))
	check(road.validate() and absf(road.length_m()-5) < 0.0001, "arc length and invalidation")
	check(road.sample(-1).s == 0 and is_equal_approx(road.sample(9).s,5), "end stops")
	var mid := road.sample(2.5, 1)
	check(mid.position.is_equal_approx(Vector3(1,1.5,-2)) and is_equal_approx(mid.grade,0.75), "climb")
	check(road.project(Vector3.ZERO, 6, 9).is_empty(), "outside interval")
	road.reverse = true
	check(road.sample(0).center.is_equal_approx(Vector3(0,3,-4)), "reverse origin")
	check(road.sample(2.5,1).right.is_equal_approx(Vector3.LEFT), "reverse right")
	check(is_equal_approx(road.project(mid.position).offset,-1), "reverse projection")
	check(is_equal_approx(road.sample(3).grade,-0.75), "reverse grade")
	road.reverse = false
	road.curve = Curve3D.new()
	road.curve.add_point(Vector3.ZERO,Vector3.ZERO,Vector3(0,0,-4))
	road.curve.add_point(Vector3(5,-1,-8),Vector3(0,0,4),Vector3(0,0,-4))
	road.curve.add_point(Vector3(0,-2,-16),Vector3(0,0,4))
	road.curve.add_point(Vector3(-8,-3,-16),Vector3(0,0,-6),Vector3(0,0,6))
	road.curve.add_point(Vector3(-8,-4,-4))
	for i in 101:
		var s := i * road.length_m()/100.0
		var frame := road.sample(s)
		var hit := road.project(frame.center, s-2.0, s+2.0)
		check(absf(hit.s-s)<0.001 and absf(frame.right.dot(frame.forward)) < 0.001, "S and hairpin")
	road.curve = Curve3D.new()
	for p in [Vector3(0,0,5), Vector3(0,0,-5), Vector3(5,3,0), Vector3(-5,3,0)]:
		road.curve.add_point(p)
	var over := Vector3(0,3,0)
	check(road.project(over).s > 15 and is_equal_approx(road.project(over,0,10).s,5), "overpass")
	var other := road.duplicate(true) as Segment
	other.segment_id = &"unconnected"
	check(road.project(over).id != other.project(over).id, "segment identity")
	var base: Park.Layout = load(Park.DEFAULT_PATH)
	check(base.gate_count==24 and base.finish==100 and base.spawn_distance(3)==57, "legacy park")
	print("trail segment checks finished")
	quit(int(failed))
