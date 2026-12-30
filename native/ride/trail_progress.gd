extends RefCounted
## Each room owns one cursor. Never search the full map for the nearest road.
const Route = preload("res://levels/trail_route.gd")
var route: Route
var current: Route.Segment
var history: Array[StringName] = []
var s := 0.0
var completed_m := 0.0
var done := false
var _previous := Vector3.ZERO
var preferred_exit: StringName
var _next: Route.Segment
var _next_s := 0.0

func _init(data: Route) -> void:
	route = data
	current = data.find(data.first)
	history.append(data.first)
	restore()

func restore() -> void:
	_next = null
	_next_s = 0
	done = false
	s = checkpoint_m()
	_previous = spawn_frame().center

func checkpoint_m() -> float:
	return Route.START if history.size() == 1 else Route.ENTRY

func spawn_frame() -> Dictionary:
	return current.sample(checkpoint_m())

func guidance(speed: float) -> Dictionary:
	var end := current.length_m()
	var goal := current
	var at := s
	var left := end-s
	var next := current
	if not current.successors.is_empty():
		next = route.find(preferred_exit if preferred_exit in current.successors else current.successors[0])
		if _next and _next_s > 2.0:
			next = _next
		if left < 0.1:
			goal = next
			at = _next_s
	var look := clampf(2.1+absf(speed)*0.32,2.4,4.6)
	var here := goal.sample(at)
	var ahead := goal.sample(at+look)
	if here.forward.dot(ahead.forward) < 0.96:
		look *= 0.8
	if goal == current and next != current and s+look > end:
		ahead = next.sample(s+look-end)
	else:
		ahead = goal.sample(at+look)
	var target := next.sample(Route.ENTRY if next != current else end-Route.FINISH_MARGIN)
	var length := completed_m + end
	var tail := next
	while tail != current:
		length += tail.length_m()
		if tail.successors.is_empty():
			break
		tail = route.find(tail.successors[0])
	return {"aim":ahead.center,"marker":target.center,"exit":next.segment_id,
		"left":left, "total":length-Route.FINISH_MARGIN, "fork":current.successors.size()>1,
		"last":current.successors.is_empty()}

func summary() -> Dictionary:
	return {"route":route.route_id, "segment":current.segment_id, "s":s,
		"path":history.duplicate(), "spawn_m":checkpoint_m(), "forward":spawn_frame().forward}

func _select_exit(point: Vector3) -> Dictionary:
	var best := {}
	var error := INF
	_next = null
	for id in current.successors:
		var candidate := route.find(id)
		var hit := candidate.project(point,0,Route.ENTRY+2)
		if not hit.is_empty() and hit.distance < error:
			best = hit
			error = hit.distance
			_next = candidate
	return best

func advance(point: Vector3, forward: Vector3, grounded: bool) -> String:
	if done:
		return ""
	var step := point-_previous
	if not point.is_finite() or step.length() > 3.0:
		return "miss"
	_previous = point
	var hit := current.project(point,s-3.1,s+3.1)
	if hit.is_empty():
		return "miss"
	var before := s
	var end := current.length_m()
	s = hit.s
	var exit := {}
	if not current.successors.is_empty() and s >= end-1.0:
		exit = _select_exit(point)
		if not exit.is_empty() and exit.distance < hit.distance:
			hit = exit
	if hit.height < -1.4:
		return "fall"
	if absf(hit.offset) > hit.width/2+0.55 or hit.distance > 4.0:
		return "miss"
	var legal: bool = grounded and forward.dot(hit.forward) > 0.25 and step.dot(hit.forward) > 0
	if current.successors.is_empty():
		var line := end-Route.FINISH_MARGIN
		if before < line and s >= line:
			if not legal:
				return "miss"
			done = true
	elif not exit.is_empty():
		# Only a forward crossing of a successor's entry line commits the branch.
		if exit.s >= Route.ENTRY:
			if not legal or _next_s >= Route.ENTRY or exit.s-_next_s > 3.1 or absf(exit.offset) > exit.width/2:
				return "miss"
			completed_m += end
			current = _next
			history.append(current.segment_id)
			s = exit.s
			_next = null
			_next_s = 0
		else:
			_next_s = exit.s
	else:
		_next_s = 0
	return ""
