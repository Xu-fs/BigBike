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
var stats := preload("res://ride/segment_stats.gd").new()
# Authority ticks exclude lobbies and pauses. Retrying a segment keeps its elapsed time.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Relay = preload("res://levels/forest_bridge/gate_relay.gd")
var gate_relay := Relay.new()
var timber_phase := 0
var last_split := PackedInt32Array([0,0,0])
var trail_ticks := 0
var ride_ticks := 0
var events := RideEvents.new()
var history := RideHistory.new()
var split_ticks: Array[int] = []
# A replacement bike has fresh crank counters. Resuming keeps the same bike.
var retries := 0
var prior_strokes: Array[int] = [0, 0]
var prior_best := 0
var layout: Layout
const TRIAL_START := 4
const TRIAL_END := 6
var resumed_cp := 0
var trial := false
var trial_failure := ""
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

func continue_at(path: Array) -> void:
	# Already checked by CoopProgress against the exact route revision.
	for part in path.slice(1):
		trail.completed_m += trail.current.length_m()
		trail.current = trail.route.find(part)
		trail.history.append(trail.current.segment_id)
	resumed_cp = path.size()-1
	checkpoint = resumed_cp
	gate = checkpoint
	trail.restore()

func start_trial() -> void:
	# Rebuild the unique prefix so recovery, fork selection and distances
	# use the same cursor as a full run. Do not credit any skipped splits.
	assert(trail and trail.route.route_id == Forest.ID and checkpoint == 0)
	while checkpoint < TRIAL_START:
		trail.completed_m += trail.current.length_m()
		trail.current = trail.route.find(trail.current.successors[0])
		trail.history.append(trail.current.segment_id)
		checkpoint += 1
	gate = checkpoint
	trail.preferred_exit = &"creek"
	trail.restore()
	trial = true

func end_trial(cause: String) -> void:
	trial_failure = cause
	stats.record_cause(checkpoint, cause, trail.s)
	split_ticks.append(ride_ticks)
	finished = true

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

func retire_attempt(crank: Bike.Crank, cause: String) -> void:
	if trail and trail.route.route_id == Forest.ID:
		stats.retry(checkpoint, cause, trail.s)
		if checkpoint == 4:
			if gate_relay.normal_phase >= 0:
				timber_phase = gate_relay.normal_phase
			gate_relay = Relay.new()
	retries += 1
	for side in 2:
		prior_strokes[side] += crank.accepted[side]
	prior_best = maxi(prior_best, crank.best)

func team_result(crank: Bike.Crank) -> Dictionary:
	return {"left":prior_strokes[0] + crank.accepted[0], "right":prior_strokes[1] + crank.accepted[1],
		"best":maxi(prior_best, crank.best), "retries":retries}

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
		if trail and trail.route.route_id == Forest.ID:
			var row: Dictionary = stats.rows[previous_cp]
			last_split = PackedInt32Array([row.misses,row.windows,row.unlocks])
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
			var waiting := trail.current.segment_id == &"gate" and timber_phase >= Timber.WARN \
					and trail.s < Timber.AT and bike.brakes.has(true) and bike.linear_velocity.length() < 0.25
			stats.step(checkpoint, ride_ticks, trail.s, bike.crank, waiting)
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
		if trail.route.route_id == Forest.ID and trail.current.segment_id == &"gate":
			var previous := gate_relay.state
			timber_phase = gate_relay.step(trail.s, bike.linear_velocity.dot(-bike.basis.z),
				bike.brakes.count(true) if grounded else -1, bike.crank, timber_phase)
			if previous != gate_relay.state:
				var row: Dictionary = stats.rows[checkpoint]
				if gate_relay.state == Relay.ARMED:
					row.windows += 1
				elif gate_relay.state == Relay.WON:
					row.unlocks += 1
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
		finished = trail.done or (trial and checkpoint == TRIAL_END)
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
			frame.trail.last_split = last_split
			if trail.current.segment_id == &"gate":
				frame.trail.coop = gate_relay.summary()
		frame.trail.merge(trail.guidance(frame.speed))
		frame.meters = trail.completed_m+trail.s
		if trial:
			# The trial ends at the entry line of summit, not its finish line.
			frame.trail.total -= trail.route.find(&"summit").length_m() - Trail.Route.FINISH_MARGIN - Trail.Route.ENTRY
			if finished:
				frame.trial_failure = trial_failure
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
