extends RefCounted
## The road, AI, checkpoints and scenery all sample this centreline (metres).
const Route = preload("res://levels/trail_route.gd")
const ID := &"forest_bridge_v1"
const TITLE := "林间桥"
const HINTS := {
	&"camp": "林场营地 · 交替踩踏",
	&"rise": "林间缓坡 · 保持节奏",
	&"bends": "连续弯道 · 轮流压弯",
	&"logs": "碎石下坡 · 松脚控速",
	&"gate": "运木场 · 穿过木闸",
	&"creek": "溪谷木桥 · 稳住方向",
	&"summit": "山顶营地 · 冲向终点",
}

static func build() -> Route:
	var route := Route.new()
	route.route_id = ID
	# Flat, straight approaches straddle every seam. Entry at +4 m is a safe restart.
	_append(route, &"camp", 0, [Vector3(0,0,8), Vector3(0,0,-12),
		Vector3(6,0,-37), Vector3(6,0,-52)])
	_append(route, &"rise", 0, [Vector3(6,0,-68), Vector3(-9,1,-104),
		Vector3(-40,2.4,-140), Vector3(-46,3,-166), Vector3(-46,3,-180)])
	_append(route, &"bends", 0, [Vector3(-46,3,-194), Vector3(-18,3,-230),
		Vector3(10,3,-261), Vector3(-9,3,-295), Vector3(-21,3,-320), Vector3(-21,3,-334)])
	_append(route, &"logs", 1, [Vector3(-21,3,-349), Vector3(-2,2,-387),
		Vector3(36,0,-426), Vector3(41,-0.5,-450), Vector3(41,-0.5,-464)])
	_append(route, &"gate", 0, [Vector3(41,-0.5,-479), Vector3(35,-0.5,-504),
		Vector3(35,-0.5,-536), Vector3(35,-0.5,-552)])
	_append(route, &"creek", 2, [Vector3(35,-0.5,-568), Vector3(18,-0.5,-609),
		Vector3(18,-0.5,-667), Vector3(2,-0.5,-702), Vector3(2,-0.5,-718)])
	_append(route, &"summit", 0, [Vector3(2,-0.5,-735), Vector3(-15,0.5,-770),
		Vector3(-38,1.6,-805), Vector3(-38,2,-830), Vector3(-38,2,-850)])
	return route

static func _append(route: Route, id: StringName, surface: int, points: Array) -> void:
	var section := Route.Segment.new()
	section.segment_id = id
	section.surface = surface
	section.width = 5.0
	section.rails = id in [&"bends", &"logs", &"creek"]
	if route.segments.is_empty():
		route.first = id
	else:
		var prev: Route.Segment = route.segments.back()
		prev.successors.append(id)
		points.push_front(prev.curve.get_point_position(prev.curve.point_count - 1))
	section.curve = Curve3D.new()
	for i in points.size():
		var p: Vector3 = points[i]
		var a: Vector3 = points[maxi(0, i - 1)]
		var b: Vector3 = points[mini(i + 1, points.size() - 1)]
		var tangent := (b - a).normalized()
		section.curve.add_point(p, -tangent * p.distance_to(a) / 3.0,
			tangent * p.distance_to(b) / 3.0)
	route.segments.append(section)
