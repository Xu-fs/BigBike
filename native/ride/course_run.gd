extends RefCounted
## Host-only rules. No network, UI, scene tree or file access.
const Layout = preload("res://levels/park_layout.gd")
const Bike = preload("res://physics/bike.gd")
const RideEvents = preload("res://ride/ride_events.gd")
const RideHistory = preload("res://ride/ride_history.gd")
const VOTE_TICKS := 300 # Five seconds at 60 Hz.

signal flight_event(kind: String, tick: int, meters: float, air_ticks: int)

const Trail = preload("res://ride/trail_progress.gd")
var trail: Trail
# Authority ticks exclude lobbies and pauses. Retrying a segment keeps its elapsed time.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
var timber_phase := 0
var trail_ticks := 0
var ride_ticks := 0
var events := RideEvents.new()
var history := RideHistory.new()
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
	if cause not in ["start","resume"]:
		history.cut(ride_ticks)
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
	var previous_cp := checkpoint
	var was_finished := finished
	var before := trail.history.size() if trail else 0
	ride_ticks += 1
	var cause := _progress(bike)
	if checkpoint > previous_cp or (finished and not was_finished):
		# A finish at the same checkpoint still has its own split.
		split_ticks.append(ride_ticks)
	var segment := str(trail.current.segment_id) if trail else "park"
	history.step(ride_ticks, bike.snapshot(), segment)
	events.update_run(ride_ticks, history.mm(), falls, split_ticks)
	events.locate(segment, checkpoint, bike.position)
	if not cause.is_empty():
		return cause
	if trail and trail.history.size() > before:
		_record_transition(trail.history[before-1])
	if checkpoint > previous_cp:
		events.append(ride_ticks,"checkpoint",-1,{})
	_flight_step(bike, trail.completed_m+trail.s if trail else -bike.position.z)
	return ""

func _record_transition(previous: StringName) -> void:
	var data := {"from":str(previous)}
	if trail.route.find(previous).successors.size() > 1:
		events.append(ride_ticks,"branch",-1,data)
	var incoming := 0
	for segment in trail.route.segments:
		if trail.current.segment_id in segment.successors:
			incoming += 1
	if incoming > 1:
		events.append(ride_ticks,"merge",-1,data)

func _progress(bike: Bike) -> String:
	if trail:
		trail_ticks += 1
		if trail.route.route_id == Forest.ID:
			timber_phase = Timber.advance(timber_phase, trail.current.segment_id, trail.s)
	var m := -bike.position.z
	for player in 2:
		if votes[player] <= bike.frames:
			votes[player] = 0
	if bike.crank.relay >= Bike.Crank.FALL_TICKS:
		falls += 1
		return "relay"
	if (not trail and bike.position.y < -1.4) or bike.basis.y.y < 0.43 or absf(bike.handling.roll) > 0.95:
		falls += 1
		return "fall"
	if votes.min() > 0:
		return "reset"
	var grounded: bool = bike.loads.min() > 0
	if trail:
		var contact := bike.position - bike.basis.y*(bike.cfg.center_height-bike.compression)
		var before := trail.s
		var segment := trail.current.segment_id
		var cause := trail.advance(contact,-bike.basis.z,grounded)
		if cause == "fall":
			falls += 1
		if not cause.is_empty():
			return cause
		if trail.route.route_id == Forest.ID:
			if segment == &"gate" and Timber.blocked(timber_phase, before, trail.s):
				return "timber"
			# Wheel rays alone can pull a sunken bike back up through a deck.
			if segment == Forest.SHORT and before < Forest.DECK and trail.s >= Forest.LIP:
				var deck: Vector3 = trail.current.sample(Forest.DECK).center
				var ray := bike.position - bike.basis.z * bike.cfg.wheelbase * 0.5
				var tyre_y := ray.y - (bike.cfg.center_height - bike.compression)
				# The straight jump lane runs along -Z, with a vertical leading edge.
				if ray.z <= deck.z and tyre_y < deck.y - 0.10:
					falls += 1
					return "gap"
		checkpoint = trail.history.size()-1
		gate = checkpoint + int(trail.done)
		finished = trail.done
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
	return ""

func _flight_step(bike: Bike, m: float) -> void:
	if bike.frames > 2 and bike.loads.max() == 0:
		if _flight == 0:
			flight_event.emit("takeoff", bike.frames, m, 0)
		_flight += 1
	elif _flight > 0:
		if _flight >= 3 and (trail != null or (m > layout.lip - 1 and m < layout.landing_end + 1)):
			jumps += 1
		flight_event.emit("landing", bike.frames, m, _flight)
		_flight = 0

func write_frame(frame: Dictionary, meters: float) -> void:
	if trail:
		frame.trail = trail.summary()
		if trail.route.route_id == Forest.ID:
			frame.trail.timber = timber_phase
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
	# Compact integer array travels on both motion and reliable channels.
	frame.experience = PackedInt32Array([ride_ticks] + split_ticks)
