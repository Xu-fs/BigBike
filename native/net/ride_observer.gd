extends Node
## Opt in with -- --bb-observe. Only emit ride metrics, never tickets or addresses.
const Room = preload("res://session.gd")
var room: Room
var next_ms := 0
var previous := []
var current := ""
var baseline := {}
var initial_settlements := 0
var pending := {}
var terminal_identity := []

var network := "unspecified"

func _ready() -> void:
	var kind := OS.get_environment("BB_FIELD_NETWORK")
	if "--bb-field" in OS.get_cmdline_user_args() and kind in ["mobile","wired","wifi","lan"]:
		network = kind
	room.ride_sync.receiver.updated.connect(_confirmed)
	room.recorder.store.saved.connect(_saved)

func _confirmed(head: Dictionary) -> void:
	if head.meta.practice:
		current = ""
		return
	var profile := room.recorder.profile.snapshot()
	if head.run_id != current:
		# Only a newly accepted opening starts a log. Resume retains the same
		# identity, even after returning to the home screen and rejoining.
		current = head.run_id
		baseline = profile.totals
		initial_settlements = room.settlements
		terminal_identity.clear()
		previous.clear()
		print("BB_RUN ", current)
	if head.status != "finished" or profile.cursor.get("status") != "finished" \
			or profile.cursor.run_id != current:
		return
	var evidence := {"host":room.server, "seat":profile.cursor.local_leg + 1,
		"run_id":current, "config":head.meta.config, "revision":profile.revision,
		"finishes":profile.totals.finishes - baseline.finishes, "personal":{}}
	for key in Room.RideSync.TOTALS:
		evidence[key] = head[key]
	for key in ["ticks","mm","valid","rescues"]:
		evidence.personal[key] = profile.totals[key] - baseline[key]
	pending[profile.revision] = evidence

func _saved(revision: int, error: int, _elapsed_usec: int) -> void:
	if error != OK or not pending.has(revision):
		return
	# Successful writes publish the per-run index before notifying the main thread.
	var evidence: Dictionary = pending[revision]
	pending.erase(revision)
	var path := Room.RideRecorder.storage_path().path_join("ride-history/index.json")
	var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not index is Dictionary:
		return
	var archived: Dictionary = index.runs.get(evidence.run_id,{})
	if archived.get("revision") != revision or archived.local_leg != evidence.seat - 1 \
			or archived.summary.run_id != evidence.run_id:
		return
	var normalized: Dictionary = JSON.parse_string(JSON.stringify(evidence))
	for key in Room.RideSync.TOTALS:
		if archived.summary[key] != normalized[key]:
			return
	evidence.archives = index.runs.values().filter(func(row): return row.run_id == evidence.run_id).size()
	evidence.track_gaps = archived.gaps.filter(func(gap): return gap.track).size()
	print("BB_FOUNDATION ", JSON.stringify(evidence))

func _process(_delta: float) -> void:
	var row := _sample()
	if not row.is_empty():
		print("BB_PAIR ", JSON.stringify(row))

func _sample() -> Dictionary:
	# Leaving resets the guest's session counter, even when the player
	# subsequently rejoins the same rematch. Keep the ride baseline intact.
	if room.settlements < initial_settlements:
		initial_settlements = 0
	if current.is_empty() or room.practice or room.attempt == 0 or room.sample.is_empty():
		if not terminal_identity.is_empty():
			current = ""
		previous.clear()
		return {}
	var f := room.sample
	var seat := room.seats[room.local_index()]
	if f.attempt != room.attempt or seat == 0 or current != room.ride_sync.head.get("run_id"):
		return {}
	if not terminal_identity.is_empty():
		# A second settlement must remain visible to the offline comparator.
		# Lobby transitions and an old finish frame cannot extend this ride.
		if not f.done or room.state != Room.State.RUNNING or room.paused \
				or terminal_identity != [current, room.server, seat, room.attempt, room.room_config] \
				or previous.back() == room.settlements:
			return {}
	var now := Time.get_ticks_msec()
	var marker := [room.state, room.attempt, room.paused, f.gate, f.cp, f.done, room.settlements]
	if previous == marker and (now < next_ms or f.done or room.paused):
		return {}
	next_ms = now + 100
	previous = marker
	if f.done:
		terminal_identity = [current, room.server, seat, room.attempt, room.room_config]
	return {
		"build": Room.Info.BUILD, "protocol": room.protocol, "config": room.room_config,
		"os": OS.get_name(), "host": room.server, "seat": room.seats[room.local_index()],
		"network":network, "transport":"wss" if room.room_tls else "enet", "slot":room.local_index(), "trial":room.run.trial, "route":f.get("trail",{}).get("route",""),
		"elapsed":int(f.experience[0]), "branch":f.get("trail",{}).get("path",[]),
		"at": room.host_time(), "tick": f.tick, "attempt": f.attempt, "paused": room.paused,
		"rtt": snappedf(room.clock.rtt,0.1), "phase": get_parent().get_node("Rider").phase,
		"source": f.angle, "valid": f.valid, "gate": f.gate, "cp": f.cp,
		"reason": f.reason, "falls": f.falls, "wet": f.wet_stop, "jumps": f.jumps,
		"settlements": room.settlements - initial_settlements, "done": f.done
	}
