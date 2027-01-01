extends RefCounted
## Adventure order is independent of the training park and of mutable display names.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Ridge = preload("res://levels/mist_ridge.gd")
const Route = preload("res://levels/trail_route.gd")
const START := &"forest_bridge"
const SECOND := &"mist_ridge"
const ENTRIES := [
	{"id":START,"version":4,"title":"林间桥","route":Forest.ID,
	"finish":&"summit","scene":"res://levels/forest_bridge/forest_bridge.tscn","next":SECOND},
	{"id":SECOND,"version":1,"title":Ridge.TITLE,"route":Ridge.ID,
	"finish":&"refuge","scene":"res://levels/mist_ridge.tscn","next":&""}
]

static func entry(id: StringName) -> Dictionary:
	for item: Dictionary in ENTRIES:
		if item.id==id:
			return item
	return {}

static func build(id: StringName) -> Route:
	match id:
		START: return Forest.build()
		SECOND: return Ridge.build()
	return null

static func checkpoints(route: Route) -> Dictionary:
	var points := {}
	for part in route.segments:
		var at := Route.START if part.segment_id==route.first else Route.ENTRY
		points[part.segment_id] = part.sample(at)
	return points

static func identify(route: Route) -> StringName:
	if route:
		for item: Dictionary in ENTRIES:
			if item.route == route.route_id:
				return item.id
	return &""

static func completed(id: StringName, frame: Dictionary, trial: bool) -> bool:
	var item := entry(id)
	var trail: Dictionary = frame.get("trail",{})
	return not item.is_empty() and not trial and frame.get("done",false) \
		and trail.get("route") == item.route and trail.get("last",false) and trail.get("segment") == item.finish

static func next_level(id: StringName, frame: Dictionary, trial: bool) -> StringName:
	return entry(id).next if completed(id,frame,trial) else &""

static func valid(items: Array = ENTRIES) -> bool:
	var by_id := {}
	for item: Dictionary in items:
		if not item.has_all(["id","version","scene","route","next","title"]) or by_id.has(item.id):
			return false
		var route := build(item.id)
		if not route or not route.validate() or route.route_id!=item.route or item.version!=entry(item.id).version:
			return false
		var finish := route.find(item.get("finish",&""))
		if not finish or not finish.successors.is_empty():
			return false
		if not ResourceLoader.exists(item.scene,"PackedScene") or item.scene!=entry(item.id).scene:
			return false
		for point: Dictionary in checkpoints(route).values():
			if point.is_empty() or not point.center.is_finite() or not point.forward.is_normalized():
				return false
		by_id[item.id] = item
	var id := START
	while not id.is_empty():
		if not by_id.has(id):
			return false
		var next: StringName = by_id[id].next
		by_id.erase(id)
		id = next
	return by_id.is_empty()
