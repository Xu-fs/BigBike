extends RefCounted
## Host-only rules. No network, UI, scene tree or file access.
const Layout = preload("res://levels/park_layout.gd")
const Bike = preload("res://physics/bike.gd")
const VOTE_TICKS := 300 # Five seconds at 60 Hz.

signal flight_event(kind: String, tick: int, meters: float, air_ticks: int)

const Trail = preload("res://ride/trail_progress.gd")
var trail: Trail
# Authority ticks exclude lobbies and pauses. Retrying a segment keeps its elapsed time.
var trail_ticks := 0
var split_ticks: Array[int] = []
var layout: Layout
var checkpoint := 0
var gate := 0
var falls := 0
var jumps := 0
var wet_stop := false
var finished := false
var reason := ""
var votes: Array[int] = [0, 0]
var _flight := 0

func _init(course: Layout, route: Trail.Route = null) -> void:
	layout = course
	if route:
		trail = Trail.new(route)

func begin_attempt(cause: String) -> float:
	reason = cause
	_flight = 0
	finished = false
	votes.fill(0)
	if trail:
		trail.restore()
		return trail.s
	gate = mini(checkpoint, 2) * layout.gates_per_loop
	return layout.spawn_distance(checkpoint)

func request_reset(player: int, tick: int) -> void:
	votes[player] = tick + VOTE_TICKS

## Returns a respawn cause, never changes or frees the bike during a physics step.
func advance(bike: Bike) -> String:
	if trail:
		trail_ticks += 1
	var m := -bike.position.z
	for player in 2:
		if votes[player] <= bike.frames:
			votes[player] = 0
	if (not trail and bike.position.y < -1.4) or bike.basis.y.y < 0.43 or absf(bike.handling.roll) > 0.95:
		falls += 1
		return "fall"
	if votes.min() > 0:
		return "reset"
	var grounded: bool = bike.loads.min() > 0
	if trail:
		var contact := bike.position - bike.basis.y*(bike.cfg.center_height-bike.compression)
		var cause := trail.advance(contact,-bike.basis.z,grounded)
		if cause == "fall":
			falls += 1
		if not cause.is_empty():
			return cause
		if trail.history.size() - 1 > checkpoint or (trail.done and not finished):
			split_ticks.append(trail_ticks)
		checkpoint = trail.history.size()-1
		gate = checkpoint + int(trail.done)
		finished = trail.done
		m = trail.completed_m+trail.s
	elif gate < layout.gate_count:
		if m > layout.gravel_start + 2:
			return "miss"
		if grounded and bike.position.slide(Vector3.UP).distance_to(layout.gate(gate)) < layout.gate_radius:
			gate += 1
			checkpoint = gate / layout.gates_per_loop
	elif grounded:
		if m >= layout.wet_start + 1 and m < layout.wet_end - 1 and bike.linear_velocity.length() < 0.09 and bike.brakes.has(true):
			wet_stop = true
		if m >= layout.spawn_distance(3):
			checkpoint = maxi(checkpoint, 3)
		if m >= layout.spawn_distance(4):
			checkpoint = 4
		if m >= layout.finish:
			finished = true
	if bike.frames > 2 and bike.loads.max() == 0:
		if _flight == 0:
			flight_event.emit("takeoff", bike.frames, m, 0)
		_flight += 1
	elif _flight > 0:
		if _flight >= 3 and (trail != null or (m > layout.lip - 1 and m < layout.landing_end + 1)):
			jumps += 1
		flight_event.emit("landing", bike.frames, m, _flight)
		_flight = 0
	return ""

func write_frame(frame: Dictionary, meters: float) -> void:
	if trail:
		frame.trail = trail.summary()
		frame.trail.merge(trail.guidance(frame.speed))
		frame.meters = trail.completed_m+trail.s
	else:
		frame.meters = minf(layout.finish, meters)
	frame.done = finished
	frame.cp = checkpoint
	frame.gate = gate
	frame.falls = falls
	frame.jumps = jumps
	frame.reason = reason
	frame.votes = 2 - votes.count(0)
	frame.wet_stop = wet_stop
