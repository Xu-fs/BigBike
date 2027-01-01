extends Resource
## A finite route network. A segment owns its incoming checkpoint at 4 m.
const Encoding = preload("res://net/config_encoding.gd")
const Segment = preload("res://levels/trail_segment.gd")
const ENTRY := 4.0
const START := 2.0
const FINISH_MARGIN := 1.5
@export var route_id: StringName
@export var first: StringName
@export var segments: Array[Segment] = []

func find(id: StringName) -> Segment:
	for item in segments:
		if item.segment_id == id:
			return item
	return null

func validate() -> bool:
	if route_id.is_empty() or segments.is_empty():
		return false
	var ids := {}
	for item in segments:
		if item == null or not item.validate() or ids.has(item.segment_id):
			return false
		if item.length_m() < ENTRY+4 or item.gap != Vector2.ZERO and (
				item.gap.x <= ENTRY+1.5 or item.gap.y >= item.length_m()-FINISH_MARGIN-1):
			return false
		ids[item.segment_id] = item
	if not ids.has(first):
		return false
	var visited := {}
	return _walk(first, ids, visited) and visited.size() == ids.size()

func _walk(id: StringName, ids: Dictionary, visited: Dictionary) -> bool:
	if visited.has(id):
		return visited[id]
	visited[id] = false
	var item: Segment = ids[id]
	var end := item.sample(item.length_m())
	if end.is_empty():
		return false
	var exits := {}
	for successor in item.successors:
		if not ids.has(successor) or exits.has(successor):
			return false
		exits[successor] = true
		var origin: Dictionary = ids[successor].sample(0)
		if origin.is_empty() or end.center.distance_to(origin.center) > 0.01 or end.forward.dot(origin.forward) <= 0:
			return false
		if not _walk(successor, ids, visited):
			return false
	visited[id] = true
	return true

func signature() -> String:
	var rows := {}
	for item in segments:
		var points := []
		for i in item.curve.point_count:
			for v in [item.curve.get_point_position(i),item.curve.get_point_in(i),item.curve.get_point_out(i)]:
				points.append([v.x,v.y,v.z])
		rows[item.segment_id] = [item.width, item.shoulder, item.surface, item.reverse, item.rails,
			item.gap.x, item.gap.y, item.successors, item.curve.bake_interval, points]
	return Encoding.digest([route_id, first, START, ENTRY, FINISH_MARGIN, rows])

func append_section(id: StringName, surface: int, points: Array) -> void:
	points = points.duplicate()
	var section := Segment.new()
	section.segment_id = id
	section.surface = surface
	section.width = 5.0
	if segments.is_empty():
		first = id
	else:
		var prev: Segment = segments.back()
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
	segments.append(section)
