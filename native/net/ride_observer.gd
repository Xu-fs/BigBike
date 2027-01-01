extends Node
## Opt in with -- --bb-observe. Only emit ride metrics, never tickets or addresses.
const Room = preload("res://session.gd")
var room: Room
var next_ms := 0
var previous := []
var network := "unspecified"

func _ready() -> void:
	var kind := OS.get_environment("BB_FIELD_NETWORK")
	if "--bb-field" in OS.get_cmdline_user_args() and kind in ["mobile","wired","wifi","lan"]:
		network = kind

func _process(_delta: float) -> void:
	if room.practice or room.attempt == 0 or room.sample.is_empty():
		previous.clear()
		return
	var f := room.sample
	var now := Time.get_ticks_msec()
	var marker := [room.state, room.attempt, room.paused, f.gate, f.cp, f.done, room.settlements]
	if previous == marker and (now < next_ms or f.done or room.paused):
		return
	next_ms = now + 100
	previous = marker
	print("BB_PAIR ", JSON.stringify({
		"build": Room.Info.BUILD, "protocol": room.protocol, "config": room.room_config,
		"os": OS.get_name(), "host": room.server, "seat": room.seats[room.local_index()],
		"network":network, "transport":"wss" if room.room_tls else "enet", "slot":room.local_index(), "trial":room.run.trial, "route":f.get("trail",{}).get("route",""),
		"elapsed":int(f.experience[0]), "branch":f.get("trail",{}).get("path",[]),
		"at": room.host_time(), "tick": f.tick, "attempt": f.attempt, "paused": room.paused,
		"rtt": snappedf(room.clock.rtt,0.1), "phase": get_parent().get_node("Rider").phase,
		"source": f.angle, "valid": f.valid, "gate": f.gate, "cp": f.cp,
		"reason": f.reason, "falls": f.falls, "wet": f.wet_stop, "jumps": f.jumps,
		"settlements": room.settlements, "done": f.done
	}))
