extends SceneTree
const Events = preload("res://ride/ride_events.gd")
const SYNC := "res://net/ride_sync.gd"
var failed := false
var packets := []
var peak := 0

class RiderStub extends Node:
	var phase := 0.0

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if not ResourceLoader.exists(SYNC):
		check(false, "missing RideSync.publish")
	else:
		var sync = load(SYNC).new()
		check(test_resend_boundary(sync), "test_resend_boundary completed")
		check(test_motion(sync), "test_motion completed")
		check(test_publication_clock(), "test_publication_clock completed")
		check(test_observer_settlements(), "test_observer_settlements completed")
		check(test_timeout_hint(), "test_timeout_hint completed")
		sync.free()
	if not failed:
		print("MAX_RIDE_ARGUMENTS ",peak)
		print("PASS b_sync")
	quit(int(failed))

func capture(method: StringName, key: String, payload: Variant) -> void:
	var size := var_to_bytes([key, payload]).size()
	peak = maxi(peak, size)
	check(size <= 1000, "bounded batches %s %d" % [method, size])
	packets.append([method, key, payload])

func test_resend_boundary(sync: Node) -> bool:
	var events := Events.new()
	var rows := []
	events.recorded.connect(rows.append)
	sync.outbound.connect(capture)
	sync.guest = 42
	var id := events.begin({"seats":[1,2], "config":"f".repeat(64), "route":"forest_bridge",
		"route_version":"f".repeat(64), "assist":2, "mode":0, "practice":false})
	sync.publish(events.summary(), rows, [])
	var opening: Dictionary = packets[0][2]
	rows.clear()
	for seq in range(2,301):
		events.append(seq, "stroke", seq % 2, {"rescue":true, "buffered":false})
	sync.publish(events.summary(), rows, [])
	packets.clear()
	sync.resend(41,id,44)
	sync.resend(42,id,301)
	sync.resend(42,"f".repeat(32),44)
	sync.resend(42,id,-2)
	check(packets.is_empty(), "guest only and valid cursor")
	sync.resend(42,id,44)
	var sent := []
	for packet in packets:
		if packet[0] == &"_rows":
			for row in packet[2]:
				sent.append(row.seq)
	check(sent == range(45,301) and packets.back()[1] == "resume", "within window")
	packets.clear()
	sync.resend(42,id,43)
	check(packets.size() == 1 and packets[0][1] == "repair", "outside window")
	var repair: Dictionary = packets[0][2]
	packets.clear()
	sync.resend(42,id,-1)
	check(packets.size() == 1 and packets[0][1] == "repair" and packets[0][2] == repair, "overflow repair")
	packets.clear()
	sync.resend(42,id,300)
	check(packets.size() == 1 and packets[0][1] == "resume", "current cursor only needs summary")
	var gaps := []
	var peer = load(SYNC).new()
	peer.receiver.gap.connect(func(a,b,track): gaps.append([a,b,track]))
	peer._head("open", opening)
	peer._rows(id, rows.slice(0,42))
	peer._head("repair", repair)
	check(peer.head == events.summary() and gaps == [[44,300,false]], "repair marks only missing rows")
	peer.free()
	return true

func test_motion(sync: Node) -> bool:
	var room = load("res://session.gd").new()
	room.route = load("res://levels/forest_bridge/forest_route.gd").build()
	root.add_child(room)
	room.server = true
	room.seats.assign([1,2])
	room.spawn("start")
	room.sample.trail.path = [&"start",&"rise",&"bends",&"logs",&"gate",&"creek",&"summit"]
	room.sample.experience = PackedInt32Array([14000,1800,3500,5400,7500,9000,11000,14000])
	room.sample.result = ["空踩 · 等待换脚","等待踏板进入发力区"]
	var frame: Dictionary = room._motion_payload()
	var wire: Dictionary = sync.encode_motion(frame)
	print("MOTION ", var_to_bytes(frame).size(), " -> ", var_to_bytes(wire).size())
	check(var_to_bytes(wire).size() < 1300, "motion below MTU")
	check(var_to_bytes(sync.decode_motion(wire)) == var_to_bytes(frame) and frame == room._motion_payload(),
		"motion fields unchanged")
	room.route = null
	room._new_run()
	room.spawn("start")
	frame = room._motion_payload()
	wire = sync.encode_motion(frame)
	check(var_to_bytes(sync.decode_motion(wire)) == var_to_bytes(frame), "park key and value types")
	room.free()
	return true

func test_publication_clock() -> bool:
	var room = load("res://session.gd").new()
	root.add_child(room)
	room.server = true
	room.state = room.State.RUNNING
	room.seats.assign([1,2])
	var sync = room.ride_sync
	sync.outbound.disconnect(sync._send)
	sync.outbound.connect(capture)
	sync.guest = 42
	packets.clear()
	room.spawn("start")
	var trace_ticks := []
	var header_ticks := []
	for tick in range(1,61):
		packets.clear()
		if tick == 13:
			room.run.events.append(tick, "brake", 1, {"down":true,"source":"input"})
		room._physics_process(1.0/60)
		for packet in packets:
			if packet[0] == &"_trace":
				trace_ticks.append(tick)
				check(packet[2].size() == 2, "two samples per batch")
			if packet[0] == &"_head":
				header_ticks.append(tick)
	check(trace_ticks == [24,48], "trace sent on second point %s" % [trace_ticks])
	check(header_ticks == [18,60], "event and coasting clock %s" % [header_ticks])
	packets.clear()
	room.run.finished = true
	room._physics_process(1.0/60)
	check(packets[-2][0] == &"_trace" and packets[-2][2].size() == 1 and packets.back()[1] == "close",
		"remaining sample before close")
	room.free()
	return true

func test_observer_settlements() -> bool:
	var room = load("res://session.gd").new()
	root.add_child(room)
	room.server = true
	room.state = room.State.RUNNING
	room.seats.assign([1,2])
	room.spawn("start")
	var fixture := Node.new()
	var rider := RiderStub.new()
	rider.name = "Rider"
	fixture.add_child(rider)
	var observer = load("res://net/ride_observer.gd").new()
	fixture.add_child(observer)
	observer.room = room
	observer.current = room.ride_sync.head.run_id
	room.run.finished = true
	room._physics_process(1.0/60)
	check(observer._sample().get("settlements") == 1, "first settlement observed")
	check(observer._sample().is_empty(), "unchanged settlement not repeated")
	room.settlements = 2
	check(observer._sample().get("settlements") == 2, "late duplicate settlement observed")
	room.settlements = 3
	room.sample.done = false
	check(observer._sample().is_empty(), "no nonterminal frame after finish")
	room.sample.done = true
	room.seats.assign([2,1])
	check(observer._sample().is_empty(), "no post-finish seat change")
	room.server = false
	check(observer._sample().is_empty(), "no post-finish host change")
	room.server = true
	room.seats.assign([1,2])
	room.attempt += 1
	room.sample.attempt = room.attempt
	check(observer._sample().is_empty(), "no post-finish attempt change")
	room.attempt -= 1
	room.sample.attempt = room.attempt
	room.ride_sync.head = {"run_id":"f".repeat(32)}
	check(observer._sample().is_empty(), "no post-finish run change")
	room.sample = {}
	check(observer._sample().is_empty() and observer.current == "", "no samples after leaving")
	fixture.free()
	room.free()
	return true

func test_timeout_hint() -> bool:
	var room = load("res://session.gd").new()
	root.add_child(room)
	room.state = room.State.CONNECTING
	room.started = Time.get_ticks_msec() - room.CONNECT_MS
	room._process(0)
	check("连接超时" in room.notice and "地址、同网段与 UDP" in room.notice
		and ("两端协议均为 %d" % room.protocol) in room.notice, "timeout retains network and protocol hints")
	room.free()
	return true
