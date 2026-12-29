extends SceneTree
const Room = preload("res://session.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.state = Room.State.RUNNING
	room.seats.assign([1,2])
	room.spawn("start")
	room.clock.rtt = 150
	room.act("pedal",1000)
	var packet: PackedInt64Array = room.streams[0].history.back()
	var ok: bool = room.local_down and room.bike.crank.accepted==[0,0]
	room.streams[0].drain(packet[2]+74,4,room._scheduled.bind(0))
	ok = ok and room.strokes==0
	room.streams[0].drain(packet[2]+75,5,room._scheduled.bind(0))
	ok = ok and room.bike.crank.accepted==[1,0]
	room.sample = room.snapshot()
	room.sample.rpm = 60.0
	room.sample.angle = PI - 0.6
	var stamp: int = room.sample.stamp
	ok = ok and room.predict_leg(stamp)==0 and room.predict_leg(stamp+30)==1
	room.sample.angle = PI - 0.9
	ok = ok and room.predict_leg(stamp+1000)==0
	print("local=",room.local_down," applied=",room.bike.crank.accepted," bounded_prediction=",ok)
	room.free()
	quit(int(not ok))
