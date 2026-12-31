extends SceneTree
## Seeded two-way queue, using the actual room, controller and course. No sockets.
const Room = preload("res://session.gd")
const Guide = preload("res://turn_guide.gd")
const SEED := 42861
var failed := false
var legacy := "--legacy-guide" in OS.get_cmdline_user_args()
var interval := 3 if "--hz20" in OS.get_cmdline_user_args() else 2
var tape := {}
var path: Array[Dictionary] = []

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(Room.Park.new())
	await physics_frame
	for rtt in [0, 50, 100, 150]:
		for loss in [0, 1, 3]:
			for step in [6, 12]:
				var result := await replay(rtt, loss, step)
				print("HINT ", JSON.stringify(result))
	await replay_hidden()
	print("latency checks finished")
	quit(int(failed))

func replay(rtt: int, loss: int, step: int) -> Dictionary:
	var record := rtt == 150 and loss == 3 and step == 12
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.seats.assign([1,2])
	room.state = Room.State.RUNNING
	room.spawn("start")
	var random := RandomNumberGenerator.new()
	random.seed = SEED
	var sources := [Room.Inputs.new(), Room.Inputs.new()]
	var sinks := [Room.Inputs.new(), Room.Inputs.new()]
	var snapshots := []
	var packets := []
	var guest := {}
	var prompts := [0, 0]
	var gates := [-1, -1]
	var last := [0, 0]
	var seen := [0, 0]
	var stamp := [0, 0]
	var delays := []
	var flips := 0
	var handoff := 0
	var opposite := 0
	var ticks := 0
	var jitter := 20 if loss else 0
	var gate := 0
	var valid := 0
	var presses := 0
	for tick in 3600:
		var now := roundi(tick * 1000.0 / 60)
		var f := room.sample
		if f.attempt != 1:
			break
		gate = f.gate
		valid = f.valid[0] + f.valid[1]
		presses = f.count
		ticks = tick
		if gate == room.layout.gate_count:
			break
		if record:
			path.append(f)
		var down := maxi(0, rtt/2 + random.randi_range(-jitter,jitter))
		var up := maxi(0, rtt/2 + random.randi_range(-jitter,jitter))
		var lost_down := random.randf()*100 < loss
		var lost_up := random.randf()*100 < loss
		if tick%interval == 0 and not lost_down:
			snapshots.append([now+down,f])
		for item in snapshots.duplicate():
			if item[0] <= now:
				if guest.is_empty() or item[1].tick > guest.tick:
					guest = item[1]
				snapshots.erase(item)
		for i in 2:
			var view: Dictionary = f if i == 0 else guest
			if view.is_empty():
				continue
			if view.valid[i] > seen[i]:
				delays.append(now-stamp[i])
				seen[i] = view.valid[i]
			var target := Guide.target(view, room.layout)
			if gates[i] != view.gate:
				prompts[i] = 0
				gates[i] = view.gate
			var cue := Guide.steering_cue(target, view.steer, prompts[i])
			if legacy:
				cue = Guide.instruction(target-view.steer, prompts[i])
			prompts[i] = cue
			if cue != 0:
				if last[i] == -cue:
					flips += 1
					if absi(gate-room.layout.gates_per_loop) <= 1:
						handoff += 1
				last[i] = cue
			if tick % step != 0:
				continue
			var lean := int(cue == (1 if i == 0 else -1))
			if lean and cue*target < 0:
				opposite += 1
			var pedal := 1000 if i == view.leg and not Guide.coast(view,room.layout) else 0
			var source: Room.Inputs = sources[i]
			if pedal and not source.keys[0]:
				stamp[i] = now
			if source.keys[0] != pedal:
				source.capture(1, now, "pedal", pedal)
			if source.keys[1] != lean:
				source.capture(1, now, "lean", lean)
		if tick%2 == 0:
			for i in 2:
				var source: Room.Inputs = sources[i]
				if source.history.is_empty() or source.history.back()[2] != now:
					source.capture(1, now)
				if i == 0 or not lost_up:
					packets.append([now if i == 0 else now+up, i, source.history.slice(-Room.Playback.COPIES)])
		for packet in packets.duplicate():
			if packet[0] <= now:
				for edge in packet[2]:
					sinks[packet[1]].enqueue(edge,1,now,rtt/2)
					if record:
						if not tape.has(tick):
							tape[tick] = []
						tape[tick].append([packet[1],edge])
				packets.erase(packet)
		for i in 2:
			sinks[i].drain(now, tick, room._scheduled.bind(i))
		await physics_frame
	var passed := gate == room.layout.gate_count
	if not passed or valid < 2 or delays.is_empty() or valid > presses or (not legacy and opposite != 0):
		failed = true
	delays.sort()
	var result := {"rtt":rtt,"loss":loss,"step":step,"gate":gate,"ok":passed,
		"valid":valid,"miss":presses-valid,"flips":flips,"handoff":handoff,"opposite":opposite,
		"p95":delays[ceili(delays.size()*0.95)-1] if delays else -1,"ticks":ticks}
	room.free()
	return result

func replay_hidden() -> void:
	# Identical received input packets with no guide calculations at all.
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.seats.assign([1,2])
	room.state = Room.State.RUNNING
	room.spawn("start")
	var sinks := [Room.Inputs.new(), Room.Inputs.new()]
	for tick in path.size():
		for key in ["position", "heading", "angle", "steer", "gate", "valid", "attempt"]:
			if path[tick][key] != room.sample[key]:
				printerr("FAIL hidden replay ", tick, " ", key)
				failed = true
				room.free()
				return
		var now := roundi(tick * 1000.0 / 60)
		for pair in tape.get(tick, []):
			sinks[pair[0]].enqueue(pair[1],1,now,75)
		for i in 2:
			sinks[i].drain(now,tick,room._scheduled.bind(i))
		await physics_frame
	if path.is_empty() or room.run.gate != room.layout.gate_count:
		failed = true
	print("identical hidden playback ticks=", path.size(), " gates=", room.run.gate)
	room.free()
