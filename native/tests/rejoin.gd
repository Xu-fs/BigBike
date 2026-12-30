extends SceneTree
const Room = preload("res://session.gd")
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	# Expiration saves a progress summary. Never run this fixture on a player profile.
	if not "--bb-test" in OS.get_cmdline_user_args() or not OS.get_environment("BB_QA_DIR").is_absolute_path():
		quit(2)
		return
	var host := Room.new()
	root.add_child(host)
	host.server = true
	host.state = Room.State.RUNNING
	host.seats.assign([2, 1])
	host.spawn("start")
	var stream: Room.Inputs = host.streams[1]
	var remote := Room.Inputs.new()
	for i in 4:
		var force: int = [600, 800, 0, 900][i]
		var packet := remote.capture(1, 1000+i, "pedal", force)
		stream.enqueue(packet, 1, 1000+i, 0)
		stream.drain(1000+i, i, host._scheduled.bind(1))
		if i == 0:
			host._release_remote()
		if i == 1:
			check(host.strokes == 1 and not host.pressed[1], "held analog pedal after interruption")
	check(host.strokes == 2 and host.pressed[1], "release and re-engage")
	host.bike.frames = 90
	host.bike.linear_velocity = Vector3(1, 2, -7)
	host.bike.angular_velocity = Vector3(0.1, 0.2, 0)
	host.run.votes.assign([100, 0])
	host.guest = 7
	host._departed(7)
	check(host.paused and host.run.votes == [0,0] and host.bike.freeze, "in-flight disconnect")
	var frame := host.sample.duplicate(true)
	host.state = Room.State.COUNTDOWN
	host.countdown = 2
	host.guest = 8
	host._departed(8)
	check(host.countdown == 0 and host.ready_flags == [false,false], "second loss")
	host._resume()
	check(host.attempt == 2 and host.bike.linear_velocity == Vector3(1,2,-7), "resume flight")
	check(not host.streams[1].enqueue(remote.capture(1,1020),2,1020,0), "stale input")
	host.state = Room.State.RUNNING
	host.guest = 9
	host._departed(9)
	var until := host.reserve_until
	host._expire_reservation(until-1)
	check(host.paused and host.attempt == 2, "one ms before expiration")
	host._expire_reservation(until)
	check(not host.paused and not host.bike and host.seats == [0,0] and host.resume_key.is_empty(), "expired")
	var client := Room.new()
	root.add_child(client)
	client._begin(false,"127.0.0.1")
	client.state = Room.State.CONNECTING
	client._sync(2,[2,1],[false,false],[false,false],0,0,0,1,2,true)
	client._restore(frame)
	client._sync(3,[2,1],[true,true],[false,false],3,0,0,1,2,true)
	check(client.sample == frame, "restored frame retained in countdown")
	client._sync(4,[2,1],[true,true],[false,false],0,0,0,2,2,false)
	client._motion(frame)
	client._critical(99,"finish",frame)
	check(client.sample.is_empty() and client.settlements == 0, "stale snapshot and finish")
	host.free()
	client.free()
	print("rejoin checks finished")
	quit(int(failed))
