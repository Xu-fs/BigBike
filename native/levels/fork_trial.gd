extends RefCounted
## A short test fixture, not an adventure level. Shared endpoints and tangents.
const Route = preload("res://levels/trail_route.gd")

static func build(shortcut := false) -> Route:
	var route := Route.new()
	route.route_id = &"fork_trial_v1"
	route.first = &"approach"
	var start := Vector3(0,0,6)
	var fork := Vector3(0,0,-12)
	var merge := Vector3(0,-1,-54)
	var end := Vector3(0,-1,-76)
	var entry := _make(&"approach", [start, fork], 0)
	entry.successors.assign([&"cut", &"ridge"] if shortcut else [&"ridge", &"cut"])
	var ridge := _make(&"ridge", [fork, Vector3(-7,0,-24), Vector3(-7,-1,-42), merge], 0)
	var cut := _make(&"cut", [fork, Vector3(4.5,0,-24), Vector3(4.5,-1,-42), merge], 1)
	ridge.successors.assign([&"runout"])
	cut.successors.assign([&"runout"])
	var exit := _make(&"runout", [merge,end],2)
	route.segments.assign([entry, ridge, cut, exit])
	return route

static func _make(id: StringName, anchors: Array, surface: int) -> Route.Segment:
	var section := Route.Segment.new()
	section.segment_id = id
	section.surface = surface
	section.curve = Curve3D.new()
	for anchor in anchors:
		section.curve.add_point(anchor,Vector3(0,0,4),Vector3(0,0,-4))
	return section
