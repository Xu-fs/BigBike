extends SceneTree
const Room = preload("res://session.gd")
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",label)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for name in ["localhost","play.example.test","one-2.demo"]:
		check(Room.Directory.valid_host(name),"allowed private host")
	for name in ["","game:443","a.b@c.d","https://game.test","a.b/x","-a.b","a.b-","x..b","1.2.3.4","a.b#x","x.y?","a.b\n"]:
		check(not Room.Directory.valid_host(name),"invalid private host")
	var limits := Room.new()
	limits.dedicated = true
	limits.connections.assign([10,20])
	for i in Room.RPC_CAPS.control:
		check(limits._allow(10,"control",0),"control budget")
	check(not limits._allow(10,"control",999) and limits._allow(20,"control",999),"isolated budgets")
	check(limits._allow(10,"input",999) and limits._allow(10,"control",1000),"control recovery")
	check(not limits._allow(30,"input",1000),"unknown peer")
	limits.free()
	var calls := Room.Signals.new()
	check(calls.apply(0, Room.Signals.COAST, -1, 0), "open signal")
	check(not calls.apply(0, Room.Signals.BRAKE, -1, 35), "cooldown")
	check(calls.apply(0, Room.Signals.BRAKE, -1, 36), "replace after cooldown")
	check(not calls.apply(1, Room.Signals.ACK, 240, 37), "reply to superseded request")
	check(not calls.apply(1, Room.Signals.ACK, 276, 276), "expired at exact tick")
	check(not calls.apply(0, 99, -1, 300), "reject unknown signal")
	var host := Room.new()
	root.add_child(host)
	host.server = true
	host.state = Room.State.RUNNING
	host.seats.assign([1,2])
	host.spawn("test")
	var stream = host.streams[1]
	var source := Room.Inputs.new()
	var p := source.capture(1,1000,"pedal",1000)
	host._apply(0,"pedal",1000,1,1)
	for i in 10:
		stream.enqueue(p,1,1000+i,0)
		stream.drain(1000+i,i,host._scheduled.bind(1))
	check(host.strokes==2 and host.bike.crank.attempts==[1,1],"duplicates")
	# Omit the release datagram. The next heartbeat includes the lost edge.
	source.capture(1,1040,"pedal",0)
	source.capture(1,1070)
	for copy in source.history.slice(-Room.Playback.COPIES):
		stream.enqueue(copy,1,1070,0)
	stream.drain(1070,12,host._scheduled.bind(1))
	check(host.pressed==[true,false] and host.bike.crank.held[1]==0,"release")
	var guest := Room.new()
	root.add_child(guest)
	guest.state = Room.State.RUNNING
	guest.attempt = 1
	guest.playback.clear(1)
	var a := host.snapshot()
	a.stamp = 1000
	a.angle = deg_to_rad(359)
	var b := a.duplicate()
	b.stamp = 1034
	b.tick = 2
	b.angle = deg_to_rad(1)
	b.position += Vector3.RIGHT
	guest._motion(a)
	guest._motion(b)
	guest._motion(a)
	var middle := guest.playback.view(1017)
	check(absf(angle_difference(middle.angle,0))<0.0001 and absf(middle.position.x-0.5)<0.001,"short arc")
	check(guest.sample.tick==2,"old snapshot")
	guest._sync(4,[1,2],[false,false],[false,false],0,0,0,2,2)
	guest._motion(b)
	check(guest.playback.frames.is_empty() and guest.sample.is_empty(),"teleport")
	var finish := host.snapshot()
	finish.attempt = 2
	guest._critical(6, "start", finish.duplicate(true))
	finish.done = true
	for i in 10:
		guest._critical(7,"finish",finish)
	check(guest.settlements==1 and guest.sample.done,"duplicate finish")
	guest._critical(8, "finish", finish)
	var late := finish.duplicate(true)
	late.tick += 1
	late.done = false
	guest._motion(late)
	check(guest.settlements == 1 and guest.sample.done, "same tick finish is final even with new event ids")
	print("attempts=",host.bike.crank.attempts," held=",host.bike.crank.held," mid_deg=",rad_to_deg(middle.angle)," settlements=",guest.settlements)
	guest.free()
	host.free()
	quit(int(failed))
