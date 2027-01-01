extends Node

signal changed
const CONNECT_MS := 5000
const RESERVE_MS := 30000
const EXPIRED := "原座位已失效，请重新加入并选腿"
const Info = preload("res://build_info.gd")
const PORT := 27431
enum State { HOME, CONNECTING, LOBBY, COUNTDOWN, RUNNING }
var state := State.HOME
var server := false
var guest := 0
var seats: Array[int] = [0, 0] # 0 = unassigned, 1 = left, 2 = right
var ready_flags: Array[bool] = [false, false]
const RideControls = preload("res://ride/ride_controls.gd")
const RideFacts = preload("res://ride/ride_facts.gd")
var facts := RideFacts.new()
const Partner = preload("res://ride/practice_partner.gd")
const Drill = preload("res://ride/practice_drill.gd")
const Records = preload("res://ride/practice_records.gd")
var records := Records.new()
var drill := Drill.new()
var practice := false
var _paused_velocity := Vector3.ZERO
var _paused_spin := Vector3.ZERO
var controls := RideControls.new()
var pressed: Array[bool]:
	get: return controls.pressed
var countdown := 0
var notice := ""
var strokes: int:
	get: return controls.strokes
var last_side: int:
	get: return controls.last_side
var port := PORT
var protocol := Info.PROTOCOL
const Bike = preload("res://physics/bike.gd")
const Config = preload("res://net/ride_config.gd")
var tuning := Config.Tuning.new()
var room_config := ""
var bike: Bike
const Park = preload("res://physics/park.gd")
var attempt := 0
var assist := 2
const CourseRun = preload("res://ride/course_run.gd")
const ProgressStore = preload("res://ride/progress_store.gd")
var layout: Park.Layout
const TrailRoute = preload("res://levels/trail_route.gd")
const TrailRoad = preload("res://levels/trail_road.gd")
var route: TrailRoute
var run: CourseRun
const RideSync = preload("res://net/ride_sync.gd")
var ride_sync := RideSync.new()
const RideRecorder = preload("res://ride/ride_recorder.gd")
var recorder := RideRecorder.new()
var _ride_rows := []
var received: Array[int] = [-1, -1]
var sample := {}
const SyncClock = preload("res://net/clock.gd")
const Inputs = preload("res://net/inputs.gd")
var clock := SyncClock.new()
var streams := [Inputs.new(), Inputs.new()]
const Playback = preload("res://net/playback.gd")
var playback := Playback.new()
var event_id := 0
var settlements := 0
var paused := false
var resume_key := ""
var resume_address := ""
var _returning_guest := false
var reserve_until := 0
var last_signal := 0
var unloaded := false
var muted := false # Explicit test harness only.
var local_down := false
var local_seq := 0
var next_probe := 0
var outgoing := 0
var tick_at := 0
var started := 0
var pending := {}
var retry_address := ""
var host_retry := false

func _mark(event: String) -> void:
	print("BB ", event, " t_ms=", Time.get_ticks_msec(), " elapsed_ms=", Time.get_ticks_msec() - started)

func config_id() -> String:
	var base := Config.signature(layout, tuning)
	return base if not route else (base + route.signature()).sha256_text()

func _begin(as_host: bool, address := "") -> void:
	started = Time.get_ticks_msec()
	room_config = config_id()
	host_retry = as_host
	retry_address = address
	_mark("host" if as_host else "join")

func retry() -> void:
	if host_retry:
		host()
	elif not retry_address.is_empty():
		join(retry_address)

func _pending(id: int) -> void:
	if server:
		pending[id] = Time.get_ticks_msec() + CONNECT_MS

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if practice:
			pause_practice()
			return
		if state == State.RUNNING:
			act("pedal", 0)
			act("lean", 0)
			act("brake", 0)
			act("crouch", 0)

func _ready() -> void:
	ride_sync.name = "RideSync"
	add_child(ride_sync)
	recorder.warning.connect(_save_warning)
	var path := RideRecorder.storage_path()
	var err := recorder.attach(ride_sync.receiver,path)
	if err != OK:
		_save_warning("测试目录无效，骑行档案已禁写" if path.is_empty() else "骑行档案只读，无法保存进度")
	if layout == null:
		layout = load(Park.DEFAULT_PATH)
	_new_run()
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost)
	multiplayer.peer_disconnected.connect(_departed)
	multiplayer.peer_connected.connect(_pending)

func _save_warning(message: String) -> void:
	push_warning(message)
	notice = message
	if ride_sync.is_inside_tree():
		changed.emit()

func _exit_tree() -> void:
	ride_sync.guest = 0
	_flush_ride()
	if recorder.shutdown() != OK:
		push_warning("退出时未能保存全部骑行进度")

func _new_run() -> void:
	facts.detach()
	run = CourseRun.new(layout,route)
	run.flight_event.connect(_on_flight)
	_ride_rows.clear()
	ride_sync.clear_sender()
	run.events.recorded.connect(_ride_rows.append)
	run.history.sampled.connect(ride_sync.sample)

func _flush_ride() -> void:
	if server:
		recorder.path = sample.get("trail",{}).get("path",[])
		ride_sync.publish(run.events.summary(), _ride_rows, [])
		_ride_rows.clear()

func _on_flight(kind: String, tick: int, meters: float, air_ticks: int) -> void:
	run.events.append(run.ride_ticks, kind, -1, {"meters":meters, "air_ticks":air_ticks})
	var suffix := " air_ticks=%d" % air_ticks if air_ticks else ""
	_mark("%s attempt=%d tick=%d m=%.2f%s" % [kind, attempt, tick, meters, suffix])

func _reset_room() -> void:
	ride_sync.guest = 0
	_returning_guest = false
	if server:
		resume_key = ""
	practice = false
	drill = Drill.new()
	paused = false
	reserve_until = 0
	local_down = false
	local_seq = 0
	unloaded = false
	last_signal = 0
	if is_instance_valid(bike):
		bike.queue_free()
		bike = null
	sample = {}
	clock = SyncClock.new()
	playback.clear(0)
	event_id = 0
	settlements = 0
	next_probe = 0
	streams = [Inputs.new(), Inputs.new()]
	assist = 2
	_new_run()
	attempt = 0
	guest = 0
	seats.assign([0, 0])
	ready_flags.assign([false, false])
	controls = RideControls.new()
	countdown = 0

func leave(message := "") -> void:
	ride_sync.guest = 0
	_flush_ride()
	if not practice:
		ProgressStore.save(sample)
	if server or message.is_empty() or (state == State.LOBBY and not paused):
		resume_key = ""
	if resume_key.is_empty():
		recorder.close_incomplete()
	state = State.HOME
	pending.clear()
	if message.is_empty():
		retry_address = ""
		host_retry = false
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_room()
	server = false
	notice = message
	changed.emit()

func start_practice() -> void:
	if state != State.HOME:
		return
	# Remain on OfflineMultiplayerPeer. No socket, fake guest ID or RPCs.
	started = Time.get_ticks_msec()
	server = true
	practice = true
	records.open(layout, config_id())
	resume_key = ""
	notice = ""
	state = State.LOBBY
	act("seat", 1)

func pause_practice() -> void:
	if not practice:
		return
	if state == State.RUNNING and not run.finished:
		_pause()
	elif state == State.COUNTDOWN:
		countdown = 0
		state = State.LOBBY
		ready_flags[0] = false
		changed.emit()

func repeat_practice() -> void:
	if not practice or not run.finished:
		return
	var side := seats[0]
	var level := assist
	var preferred := run.trail.preferred_exit if run.trail else &""
	var selection := drill.mode
	_reset_room()
	assist = level
	drill.mode = selection
	if run.trail:
		run.trail.preferred_exit = preferred
	practice = true
	state = State.LOBBY
	act("seat", side)

func quick_replay() -> void:
	if state != State.RUNNING or not sample.get("done", false):
		return
	if practice:
		repeat_practice()
		act("ready", 1)
	else:
		act("rematch", int(not ready_flags[local_index()]))

func _rematch(index: int, value: int) -> void:
	if not server or practice or not guest or state != State.RUNNING or not run.finished or value not in [0, 1]:
		return
	ready_flags[index] = bool(value)
	if ready_flags[0] and ready_flags[1]:
		if config_id() != room_config:
			leave(Config.MISMATCH)
			return
		# Keep the ENet room, seats, assist and monotonically increasing attempt/event ids.
		if is_instance_valid(bike):
			bike.queue_free()
			bike = null
		_new_run()
		controls = RideControls.new()
		streams = [Inputs.new(), Inputs.new()]
		received.fill(-1)
		local_seq = 0
		local_down = false
		sample = {}
		playback.clear(attempt)
		state = State.COUNTDOWN
		countdown = 3
		tick_at = Time.get_ticks_msec() + 1000
	_publish()

func cycle_drill(direction: int) -> void:
	if not route and practice and state == State.LOBBY and not paused:
		drill.mode = posmod(drill.mode + direction, Drill.TITLES.size())
		changed.emit()

func host() -> void:
	if state != State.HOME:
		return
	_begin(true)
	var peer := ENetMultiplayerPeer.new()
	# Allow a pending handshake to receive an explicit room-full response.
	if peer.create_server(port, 3) != OK:
		leave("无法建房，UDP %d 可能被占用或受限。" % port)
		return
	multiplayer.multiplayer_peer = peer
	server = true
	notice = ""
	state = State.LOBBY
	changed.emit()

func join(address: String) -> void:
	if state != State.HOME:
		return
	if not address.is_valid_ip_address() or ":" in address or address in ["0.0.0.0", "255.255.255.255"]:
		retry_address = ""
		host_retry = false
		leave("请输入房主的 IPv4 地址，例如 192.168.1.8。")
		return
	_begin(false, address)
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, port) != OK:
		leave("无法初始化网络，请检查网络连接。")
		return
	state = State.CONNECTING
	multiplayer.multiplayer_peer = peer
	notice = "连接中…"
	changed.emit()

func _connected() -> void:
	if state == State.CONNECTING:
		# Keep three arguments so protocol 4 peers can still report a version error.
		_hello.rpc_id(1, protocol, Info.BUILD + "|" + room_config, resume_key if resume_address==retry_address else "")

func _failed() -> void:
	if state == State.CONNECTING:
		leave("连接失败，请检查房主地址、局域网与 UDP %d。" % port)

func _lost() -> void:
	if not server and state != State.HOME:
		# The reliable opening is sent just before the RUNNING sync assigns attempt.
		var unopened := attempt == 0 and not recorder.has_active_run()
		if state != State.CONNECTING and (unopened or sample.get("done", false)):
			resume_key = ""
		if not resume_key.is_empty():
			recorder.suspend_run(Time.get_ticks_msec() + RESERVE_MS,true)
		leave("房主已退出或连接中断，请确认房间后重试。")

func _departed(id: int) -> void:
	pending.erase(id)
	if not server or id != guest:
		return
	ride_sync.guest = 0
	if bike and (paused or not bike.freeze):
		guest = 0
		reserve_until = Time.get_ticks_msec() + RESERVE_MS
		_pause()
		return
	if run.finished:
		ProgressStore.save(sample)
	_flush_ride()
	recorder.close_incomplete()
	var keep := seats[0]
	_reset_room()
	seats[0] = keep
	state = State.LOBBY
	notice = "队友已离开"
	changed.emit()

@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, build: String, key: String) -> void:
	if not server:
		return
	var id := multiplayer.get_remote_sender_id()
	if guest == id:
		return
	# RPCs can arrive before this frame's timeout processing.
	_expire_reservation(Time.get_ticks_msec())
	if version != protocol or build.get_slice("|", 0) != Info.BUILD:
		_reject.rpc_id(id, "版本不匹配，请使用相同构建")
	elif build != Info.BUILD + "|" + room_config or config_id() != room_config:
		_reject.rpc_id(id, Config.MISMATCH)
	elif not paused and not key.is_empty():
		_reject.rpc_id(id, EXPIRED)
	elif guest != 0 or (paused and (key.is_empty() or key != resume_key)):
		_reject.rpc_id(id, "房间已满")
	else:
		pending.erase(id)
		guest = id
		ride_sync.guest = id
		clock = SyncClock.new()
		last_signal = Time.get_ticks_msec()
		reserve_until = 0
		if not paused:
			resume_key = Crypto.new().generate_random_bytes(16).hex_encode()
		_ticket.rpc_id(id,resume_key)
		_mark("handshake")
		notice = ""
		_publish()
		if paused:
			recorder.resume_run(ride_sync.head.get("run_id",""))
			ride_sync.reopen()
			_restore.rpc_id(id,snapshot())

@rpc("authority","call_remote","reliable")
func _ticket(key: String) -> void:
	if state != State.CONNECTING:
		return
	_returning_guest = not key.is_empty() and key == resume_key and resume_address == retry_address
	if not _returning_guest:
		recorder.close_incomplete()
	resume_key = key
	resume_address = retry_address

@rpc("authority","call_remote","reliable")
func _restore(frame: Dictionary) -> void:
	if paused and frame.attempt==attempt:
		recorder.resume_run(ride_sync.head.get("run_id",""),_returning_guest)
		_returning_guest = false
		ride_sync.resume()
		playback.clear(attempt)
		_accept(frame)

@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	if state == State.CONNECTING:
		if reason == EXPIRED:
			resume_key = ""
		leave(reason)

func local_index() -> int:
	return 0 if server else 1

func act(action: String, value := 0) -> void:
	if state < State.LOBBY:
		return
	if state == State.RUNNING:
		if action == "rematch" and not practice and sample.get("done", false):
			if server:
				_rematch(0, value)
			else:
				outgoing += 1
				_request.rpc_id(1, action, value, outgoing, attempt, assist)
			return
		if action in Inputs.ACTIONS and not run.finished:
			if action == "lean" and practice and drill.mode == Drill.TURN and assist == 2:
				drill.lean_held = value == 1
			else:
				_send_input(action,value)
		return
	if not practice and action == "ready" and config_id() != room_config:
		leave(Config.MISMATCH)
		return
	outgoing += 1
	if server:
		_apply(0, action, value, outgoing, attempt)
	else:
		_request.rpc_id(1, action, value, outgoing, attempt, assist)

@rpc("any_peer", "call_remote", "reliable")
func _request(action: String, value: int, seq: int, token: int, level: int) -> void:
	if server and guest != 0 and multiplayer.get_remote_sender_id() == guest and state == State.RUNNING and action == "rematch":
		if token == attempt and level == assist:
			_rematch(1, value)
		return
	if state == State.LOBBY and server and guest != 0 and multiplayer.get_remote_sender_id() == guest:
		if token != attempt or (action == "ready" and level != assist):
			_publish()
			return
		_apply(1, action, value, seq, token)

func _peer() -> int:
	return guest if server else 1

@rpc("any_peer","call_remote","unreliable",3)
func _probe(sent: int) -> void:
	var now := Time.get_ticks_msec()
	if not muted and guest and multiplayer.get_remote_sender_id()==_peer():
		_echo.rpc_id(_peer(),sent,now,Time.get_ticks_msec())

@rpc("any_peer","call_remote","unreliable",3)
func _echo(sent: int, arrived: int, echoed: int) -> void:
	if not muted and guest and multiplayer.get_remote_sender_id()==_peer():
		clock.observe(sent,arrived,echoed,Time.get_ticks_msec())

func host_time() -> int:
	var now := Time.get_ticks_msec()
	return now if server else clock.peer_time(now)

func _send_input(action: String, value: int) -> void:
	var stream: Inputs = streams[local_index()]
	var packet := stream.capture(attempt,host_time(),action,value)
	if action=="pedal":
		local_down = value>0
		local_seq = packet[1]
	if muted:
		return
	if server:
		stream.enqueue(packet,attempt,Time.get_ticks_msec(),clock.delay())
	else:
		_inputs.rpc_id(1,stream.history.slice(-Playback.COPIES))

@rpc("any_peer","call_remote","unreliable",2)
func _inputs(batch: Array) -> void:
	if not server or not guest or state!=State.RUNNING or multiplayer.get_remote_sender_id()!=guest:
		return
	var now := Time.get_ticks_msec()
	for p in batch.slice(0,4):
		if p is PackedInt64Array:
			if streams[1].enqueue(p,attempt,now,clock.delay()):
				last_signal = now
				unloaded = false

func _scheduled(action: String,value: int,seq: int,token: int,index: int) -> void:
	_apply(index,action,value,seq,token,true)

func _apply(index: int, action: String, value: int, seq: int, token: int, scheduled := false) -> void:
	if state == State.RUNNING:
		if token != attempt or (not scheduled and seq <= received[index]) or not bike or bike.freeze:
			return
		received[index] = seq
		if action == "reset" and value == 1:
			run.request_reset(index, bike.frames)
		else:
			controls.apply(bike, index, seats[index], action, value, seq)
	elif state == State.LOBBY:
		_apply_lobby(index, action, value)

func _apply_lobby(index: int, action: String, value: int) -> void:
	if paused and action!="ready":
		return
	if action == "assist" and index==0 and value in [0,1,2]:
		assist = value
		ready_flags.fill(false)
		ready_flags[1] = practice
	elif practice and action == "seat" and index == 0 and value in [1, 2]:
		seats.assign([value, 3-value])
		ready_flags.assign([false, true])
	elif action == "seat" and value in [0, 1, 2] and (value == 0 or value != seats[1-index]):
		seats[index] = value
		ready_flags[index] = false
	elif action == "ready" and seats[index] != 0 and (guest != 0 or practice):
		ready_flags[index] = bool(value)
		if ready_flags[0] and ready_flags[1]:
			if not practice and config_id() != room_config:
				leave(Config.MISMATCH)
				return
			state = State.COUNTDOWN
			_mark("both_ready")
			countdown = 3
			tick_at = Time.get_ticks_msec() + 1000
	else:
		return
	_publish()

func _expire_reservation(now: int) -> void:
	if not server or not paused or guest or not reserve_until or now < reserve_until:
		return
	recorder.close_incomplete()
	ProgressStore.save(sample)
	_reset_room()
	notice = "重连等待结束，可重新选腿"
	changed.emit()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	_expire_reservation(now)
	recorder.tick(now)
	if guest and now >= next_probe and not muted:
		next_probe = now + 300
		_probe.rpc_id(_peer(),now)
	if state == State.CONNECTING and now - started >= CONNECT_MS:
		leave("连接超时，请检查地址、同网段与 UDP %d。请确认两端协议均为 %d。" % [port,protocol])
		return
	if not server:
		return
	for id: int in pending.keys():
		if now >= pending[id]:
			pending.erase(id)
			multiplayer.multiplayer_peer.disconnect_peer(id)
	if state == State.COUNTDOWN and now >= tick_at:
		countdown -= 1
		tick_at += 1000
		if countdown == 0:
			if not practice and config_id() != room_config:
				leave(Config.MISMATCH)
				return
			state = State.RUNNING
			if paused:
				_resume()
			else:
				spawn("start")
			_publish()
			_event("start")
			_mark("ride_ready")
			return
		_publish()

func _release_remote() -> void:
	var input: Inputs = streams[1]
	input.unload()
	# The next pedal edge must follow a release, even for an analog trigger.
	var serial: int = bike.crank.serial[seats[1]-1]
	controls.release(bike, 1, seats[1], maxi(input.applied, serial) + 1)
	run.votes[1] = 0
	unloaded = true

func _pause() -> void:
	# A second disconnect during the resume countdown must not overwrite
	# the pre-freeze velocity. Preserve flight through a network pause.
	if not paused:
		var keep_motion: bool = practice or (bike.frames > 2 and bike.loads.max() == 0)
		_paused_velocity = bike.linear_velocity if keep_motion else Vector3.ZERO
		_paused_spin = bike.angular_velocity if keep_motion else Vector3.ZERO
	paused = true
	countdown = 0
	state = State.LOBBY
	bike.set_physics_process(false)
	bike.freeze = true
	ready_flags.assign([false, practice])
	run.votes.fill(0)
	_clear_controls()
	sample = snapshot()
	_flush_ride()
	recorder.suspend_run(reserve_until)
	notice = "练习已暂停" if practice else "骑行暂停，等待队友重新连接"
	_publish()
	if guest:
		_restore.rpc_id(guest,snapshot())

func _clear_controls() -> void:
	drill.release_keys()
	local_down = false
	local_seq = 0
	streams = [Inputs.new(),Inputs.new()]
	received.fill(-1)
	controls.suspend(bike, "pause")

func _resume() -> void:
	paused = false
	attempt += 1
	last_signal = Time.get_ticks_msec()
	unloaded = false
	_clear_controls()
	bike.freeze = false
	bike.linear_velocity = _paused_velocity
	bike.angular_velocity = _paused_spin
	bike.set_physics_process(true)
	run.reason = "resume"
	sample = snapshot()

func predict_leg(now: int) -> int:
	if sample.is_empty() or sample.active<0:
		return -1 if sample.is_empty() else sample.leg
	var horizon := clampi(now-sample.stamp+clock.delay(),0,120)
	var phase := fposmod(sample.angle,PI)
	return 1-sample.leg if phase+sample.rpm*TAU/60*horizon/1000.0 >= PI else sample.leg

func spawn(cause: String) -> void:
	local_down = false
	local_seq = 0
	last_signal = Time.get_ticks_msec()
	unloaded = false
	if bike:
		controls.suspend(bike, "respawn")
		if server and cause not in ["start","resume"]:
			var tick := maxi(run.ride_ticks, run.events.summary().tick)
			run.events.locate(str(run.trail.current.segment_id) if run.trail else "park", run.checkpoint, bike.position)
			run.events.append(tick, "retry", -1, {"reason":cause, "falls":run.falls})
		facts.detach()
		bike.free()
	attempt += 1
	streams = [Inputs.new(), Inputs.new()]
	if practice:
		drill.prepare(run, seats[0]-1)
	var distance := run.begin_attempt(cause)
	received.fill(-1)
	controls = RideControls.new()
	bike = Bike.new()
	bike.cfg = tuning.duplicate()
	bike.cfg.assist = assist
	add_child(bike)
	if run.trail:
		TrailRoad.enable_rails(bike)
		var origin := run.trail.spawn_frame()
		bike.basis = Basis.looking_at(origin.forward,origin.up)
		bike.position = origin.center + origin.up*bike.cfg.center_height
	else:
		bike.place(distance, 0, 0, true)
	if server and cause == "start":
		recorder.bind_seat(local_index(),seats)
		var config := config_id()
		run.events.locate(str(run.trail.current.segment_id) if run.trail else "park", run.checkpoint, bike.position)
		run.events.begin({"config":config, "route":str(route.route_id) if route else "park",
			"route_version":route.signature() if route else config, "practice":practice,
			"mode":drill.mode, "seats":seats, "assist":assist})
	if server:
		facts.bind(bike, controls, run)
		_flush_ride()
	playback.clear(attempt)
	sample = snapshot()
	_mark("attempt=%d cp=%d cause=%s" % [attempt, run.checkpoint, cause])

func snapshot() -> Dictionary:
	var f := bike.snapshot()
	f.merge({"stamp":Time.get_ticks_msec(),"velocity":bike.linear_velocity,
		"wheel_rate":f.speed/bike.cfg.radius, "down":pressed.duplicate(),"count":strokes,"last":last_side,
		"ack":[streams[0].applied,streams[1].applied], "attempt":attempt, "tick":bike.frames})
	run.write_frame(f, -bike.position.z)
	if practice:
		f.streak = bike.crank.streak
	return f

func _physics_process(_dt: float) -> void:
	if state != State.RUNNING:
		return
	if not server:
		# A one-way outage must also stop the authority. Stop heartbeats when blind.
		if not sample.is_empty() and host_time()-sample.stamp > 500:
			return
		if Engine.get_physics_frames() % 2 == 0 and not sample.get("done",false):
			_send_input("",0)
		return
	if not bike or bike.freeze:
		return
	if guest:
		var gap := Time.get_ticks_msec()-last_signal
		if gap>=1500:
			_pause()
			return
		if gap>=350 and not unloaded:
			_release_remote()
	var old_cp := run.checkpoint
	var old_attempt := attempt
	if attempt > 0:
		if practice and drill.mode == Drill.TURN and assist == 2:
			var lean := drill.assisted_lean(sample, layout, seats[0]-1)
			if lean != streams[0].keys[Inputs.ACTIONS.find("lean")]:
				_send_input("lean", lean)
		for i in 2:
			if practice and i == 1:
				# Read the human's brake/reset after consuming this tick's local events.
				Partner.queue_actions(sample, seats[1]-1, layout, streams[1], Time.get_ticks_msec(),
					bike.brakes[seats[0]-1], run.votes[0] > 0, drill.mode == Drill.STOP)
			streams[i].drain(Time.get_ticks_msec(),bike.frames,_scheduled.bind(i))
		var cause := run.advance(bike)
		if practice and drill.mode == Drill.FULL:
			drill.ticks += 1
		if practice and drill.mode != Drill.FULL and cause.is_empty():
			drill.advance(run, bike, seats[0]-1)
			if not drill.result.is_empty():
				run.finished = true
		if not cause.is_empty():
			spawn(cause)
			_publish()
		elif run.finished:
			if practice and drill.mode != Drill.FULL:
				run.events.append(run.ride_ticks, "drill", -1, {"passed":drill.passed})
			else:
				run.events.append(run.ride_ticks, "finish", -1, {})
			bike.freeze = true
			bike.set_physics_process(false)
	sample = snapshot()
	if run.finished or run.checkpoint != old_cp or run.ride_ticks % 60 == 0 \
			or (run.ride_ticks % 6 == 0 and not _ride_rows.is_empty()):
		_flush_ride()
	if run.finished:
		if practice and (drill.mode == Drill.FULL or drill.passed):
			records.record(drill.mode, seats[0], assist, drill.ticks)
		if not practice:
			ready_flags.fill(false)
			_publish()
		_event("finish")
	elif attempt!=old_attempt:
		_event("reset")
	elif run.checkpoint != old_cp:
		_event("checkpoint")
	elif guest and Engine.get_physics_frames() % (60 / Playback.HZ) == 0:
		_motion.rpc_id(guest,RideSync.encode_motion(_motion_payload()))

# Keep the high-rate channel under ENet's MTU. Shared route data is
# reconstructed locally, reliable checkpoint/restore messages stay complete.
func _motion_payload() -> Dictionary:
	if not route:
		return sample
	var frame := sample.duplicate()
	# Derivable wheel rate and authority-only velocity are not needed on
	# the high-rate trail channel. Keep them on reliable full snapshots.
	frame.erase("velocity")
	frame.erase("wheel_rate")
	var t: Dictionary = frame.trail
	frame.trail = [t.path,t.s,t.aim,t.marker,t.exit,t.total]
	if t.has("timber"):
		frame.trail.append(t.timber)
	frame.trail.append(frame.experience)
	frame.erase("experience")
	return frame

func _event(kind: String) -> void:
	event_id += 1
	if kind == "finish":
		settlements += 1
	if guest:
		_critical.rpc_id(guest,event_id,kind,sample)

@rpc("authority","call_remote","reliable")
func _critical(id: int, kind: String, frame: Dictionary) -> void:
	if server or state!=State.RUNNING or id<=event_id or frame.attempt!=attempt:
		return
	event_id = id
	if kind=="finish":
		settlements += 1
	_accept(frame)

func _accept(frame: Dictionary) -> void:
	if not playback.push(frame):
		return
	sample = frame
	recorder.path = sample.get("trail",{}).get("path",[])
	controls.sync(frame.down, frame.count, frame.last)

func render_frame() -> Dictionary:
	if server or sample.is_empty() or sample.done:
		return sample
	return playback.view(host_time()-clock.delay()-Playback.BUFFER_MS)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _motion(frame: Dictionary) -> void:
	if not server and state == State.RUNNING and not muted:
		frame = RideSync.decode_motion(frame)
		if route and frame.get("trail") is Array:
			var t: Array = frame.trail
			var segment := route.find(t[0].back())
			var spawn := TrailRoute.START if t[0].size()==1 else TrailRoute.ENTRY
			frame.trail = {"route":route.route_id,"segment":segment.segment_id,"path":t[0],
				"s":t[1],"aim":t[2],"marker":t[3],"exit":t[4],"total":t[5],"spawn_m":spawn,
				"forward":segment.sample(spawn).forward,"left":segment.length_m()-t[1],
				"fork":segment.successors.size()>1,"last":segment.successors.is_empty()}
			if route.route_id == CourseRun.Forest.ID:
				frame.trail.timber = t[6]
			frame.experience = t.back()
			frame.wheel_rate = frame.speed/tuning.radius
		_accept(frame)

func _publish() -> void:
	if guest:
		_sync.rpc_id(guest, state, seats, ready_flags, pressed, countdown, strokes, last_side, attempt, assist, paused)
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func _sync(stage: int, roles: Array, flags: Array, inputs: Array, seconds: int, total: int, side: int, token: int, level: int, suspended := false) -> void:
	if server or state == State.HOME:
		return
	if stage == State.COUNTDOWN and config_id() != room_config:
		leave(Config.MISMATCH)
		return
	if state == State.CONNECTING:
		_mark("handshake")
	elif state == State.LOBBY and stage == State.COUNTDOWN:
		_mark("both_ready")
	elif state == State.COUNTDOWN and stage == State.RUNNING:
		_mark("ride_ready")
	guest = multiplayer.get_unique_id()
	state = stage
	assist = level
	paused = suspended
	if attempt != token or state != State.RUNNING:
		# Keep the restored snapshot while both riders confirm their seats.
		if not suspended or attempt != token:
			sample = {}
		local_down = false
		local_seq = 0
		streams = [Inputs.new(), Inputs.new()]
		attempt = token
		playback.clear(attempt)
	seats.assign(roles)
	recorder.bind_seat(local_index(),seats)
	if paused:
		recorder.flush("pause")
	ready_flags.assign(flags)
	controls.sync(inputs, total, side)
	countdown = seconds
	notice = ""
	changed.emit()
