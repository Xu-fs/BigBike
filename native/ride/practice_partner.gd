extends RefCounted
## A local second player. Reads a snapshot and emits key changes, never bike forces.
const Line = preload("res://ride/riding_line.gd")
const Layout = preload("res://levels/park_layout.gd")
const Inputs = preload("res://net/inputs.gd")

static func queue_actions(frame: Dictionary, side: int, layout: Layout, stream: Inputs,
		now: int, braking: bool, reset_requested: bool, follow_brake: bool) -> void:
	# In the stopping drill the learner chooses the braking point.
	var actions := Line.command(frame, side, layout, stream.keys[0] > 0, not follow_brake)
	if braking:
		actions.brake = 1
		actions.pedal = 0
	if reset_requested:
		actions.reset = 1
	for key: String in actions:
		var value: int = actions[key]
		if key != "reset" and stream.keys[Inputs.ACTIONS.find(key)] == value:
			continue
		var packet := stream.capture(frame.attempt, now, key, value)
		stream.enqueue(packet, frame.attempt, now, 0)
