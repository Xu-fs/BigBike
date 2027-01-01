extends SceneTree
const Room = preload("res://session.gd")
var failed := false

# Exercise both players' ready votes without opening a socket.
class LocalHost extends Room:
	func _publish() -> void:
		changed.emit()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	check(test_one_id_per_start(), "practice fixture completed")
	check(test_rematch(), "rematch fixture completed")
	if not failed:
		print("PASS b_identity")
	quit(int(failed))

func countdown(room: Room) -> void:
	check(room.state == Room.State.COUNTDOWN, "waiting for countdown")
	for i in 3:
		room.tick_at = 0
		room._process(0)
	check(room.state == Room.State.RUNNING, "countdown completed")

func test_one_id_per_start() -> bool:
	var room := Room.new()
	root.add_child(room)
	room.records.path = ""
	room.start_practice()
	room.act("seat", 2)
	room.act("ready", 1)
	room.pause_practice()
	var cancelled: Dictionary = room.run.events.summary()
	var rows: Array[Dictionary] = []
	room.run.events.recorded.connect(func(row: Dictionary): rows.append(row))
	room.act("ready", 1)
	countdown(room)
	var first: Dictionary = room.run.events.summary()
	check(cancelled.run_id == "" and first.seq == 1, "start only")
	check(first.run_id.length() == 32 and first.run_id.is_valid_hex_number(), "hex identity")
	check(room.run.events.begin({}) == first.run_id and room.run.events.summary().seq == 1,
		"duplicate begin keeps first start")
	check(first.meta.config == room.config_id() and first.meta.practice
		and first.meta.seats == [2,1] and first.meta.assist == room.assist, "start metadata")
	var p := room.bike.position
	check(rows.size() == 1 and rows[0].kind == "start" and rows[0].leg == -1
		and rows[0].pos == [p.x,p.y,p.z] and rows[0].tick == 0, "placed bike")
	first.meta.seats.clear()
	first.valid[0] = 10
	check(room.run.events.summary().meta.seats == [2,1] and room.run.events.summary().valid == [0,0],
		"isolated summary")
	var one: Dictionary = room.run.events.append(room.run.ride_ticks, "edge", 0, {"a":[1]})
	rows[-1].data.a.clear()
	check(one.data.a == [1], "isolated signal")
	var two: Dictionary = room.run.events.append(room.run.ride_ticks, "edge", 1, {})
	check(two.seq == one.seq + 1 and two.tick == one.tick, "same-tick ordering")
	check(room.run.events.append(two.tick - 1, "old", -1, {}).is_empty()
		and room.run.events.append(two.tick, "bad", 2, {}).is_empty()
		and room.run.events.summary().seq == two.seq, "drop invalid events without gaps")
	room.spawn("reset")
	var reset: Dictionary = room.run.events.summary()
	room.pause_practice()
	room.act("ready", 1)
	countdown(room)
	var resumed: Dictionary = room.run.events.summary()
	check(first.run_id == reset.run_id and reset.run_id == resumed.run_id, "keep run")
	check(resumed.seq >= two.seq and room.attempt == 3, "resume keeps sequence")
	room.run.finished = true
	room.sample.done = true
	room.quick_replay()
	countdown(room)
	var replay: Dictionary = room.run.events.summary()
	check(replay.run_id != first.run_id and replay.seq == 1, "fresh replay")
	room.free()
	return true

func test_rematch() -> bool:
	var room := LocalHost.new()
	root.add_child(room)
	room.server = true
	room.room_config = room.config_id()
	room.seats.assign([1,2])
	room.state = Room.State.RUNNING
	room.spawn("start")
	var first: Dictionary = room.run.events.summary()
	room.guest = 7
	room.run.finished = true
	room._rematch(0, 1)
	check(room.run.events.summary().run_id == first.run_id, "one vote keeps run")
	room._rematch(1, 1)
	check(room.run.events.summary().run_id == "", "no identity during rematch countdown")
	room.guest = 0
	countdown(room)
	var replay: Dictionary = room.run.events.summary()
	check(replay.run_id != first.run_id and replay.seq == 1 and room.attempt == 2, "fresh rematch")
	room.free()
	return true
