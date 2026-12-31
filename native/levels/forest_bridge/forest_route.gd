extends RefCounted
## The road, AI, checkpoints and scenery all sample this centreline (metres).
const Route = preload("res://levels/trail_route.gd")
const ID := &"forest_bridge_v4"
const SHORT := &"jump"
# 73 m approach, then a 4 m ramp. The gap follows the diagonal between decks.
const LIP := 73.0 + sqrt(16.0 + 0.64 * 0.64)
const DECK := LIP + sqrt(2.25 * 2.25 + 0.64 * 0.64)
const TITLE := "林间桥 · 双路线"
const HINTS := {
	&"camp": "林场营地 · 交替踩踏",
	&"rise": "林间缓坡 · 保持节奏",
	&"bends": "连续发卡弯 · 轮流压弯",
	&"logs": "碎石下坡 · 松脚控速",
	&"gate": "运木场 · 穿过木闸",
	&"creek": "湿滑木桥 · 松脚控速",
	SHORT: "断桥捷径 · 提前加速",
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
	_append(route, &"bends", 0, [Vector3(-46,3,-194), Vector3(-28,3,-205), Vector3(-13,3,-207),
		Vector3(-9,3,-214), Vector3(-12,3,-225), Vector3(-29,3,-234),
		Vector3(-32,3,-243), Vector3(-26,3,-254), Vector3(-12,3,-265),
		Vector3(-8,3,-274), Vector3(-12,3,-285), Vector3(-23,3,-300),
		Vector3(-21,3,-320), Vector3(-21,3,-334)])
	_append(route, &"logs", 1, [Vector3(-21,3,-349), Vector3(-2,2,-387),
		Vector3(36,0,-426), Vector3(41,-0.5,-450), Vector3(41,-0.5,-464)])
	_append(route, &"gate", 0, [Vector3(41,-0.5,-479), Vector3(35,-0.5,-495),
		Vector3(35,-1.3,-518), Vector3(35,-1.3,-532), Vector3(35,-0.5,-552)])
	_append(route, &"creek", 2, [Vector3(27,-0.5,-566), Vector3(-7,0.5,-592),
		Vector3(-22,0.5,-616), Vector3(-22,0.5,-661), Vector3(-8,0,-687),
		Vector3(2,-0.5,-705), Vector3(2,-0.5,-718)])
	_append(route, &"summit", 0, [Vector3(2,-0.5,-735), Vector3(-15,0.5,-770),
		Vector3(-38,1.6,-805), Vector3(-38,2,-830), Vector3(-38,2,-850)])
	# Keep the seven scenic segments in main-line order. Both branches enter CP06.
	var jump := Route.Segment.new()
	jump.segment_id = SHORT
	jump.surface = 0
	jump.width = 5.0
	jump.gap = Vector2(LIP, DECK)
	jump.curve = Curve3D.new()
	for p in [Vector3(35,-0.5,-552), Vector3(35,-0.5,-625), Vector3(35,0.14,-629),
			Vector3(35,-0.5,-631.25), Vector3(35,-0.5,-656)]:
		jump.curve.add_point(p)
	jump.curve.set_point_out(4, Vector3(0,0,-24))
	jump.curve.add_point(Vector3(2,-0.5,-718), Vector3(12,0,21))
	jump.successors.append(&"summit")
	route.find(&"gate").successors.append(SHORT)
	route.segments.append(jump)
	return route

static func _append(route: Route, id: StringName, surface: int, points: Array) -> void:
	var section := Route.Segment.new()
	section.segment_id = id
	section.surface = surface
	section.width = 5.0
	section.rails = id in [&"bends", &"logs"]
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
