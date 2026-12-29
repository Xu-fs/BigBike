extends Node

signal changed
const CONNECT_MS := 5000
const Info = preload("res://build_info.gd")
const PORT := 27431
enum State { HOME, CONNECTING, LOBBY, COUNTDOWN, RUNNING }
var state := State.HOME
var server := false
var guest := 0
var seats: Array[int] = [0, 0] # 0 = unassigned, 1 = left, 2 = right
var ready_flags: Array[bool] = [false, false]
var pressed: Array[bool] = [false, false]
var countdown := 0
var notice := ""
var strokes := 0
var last_side := 0
var port := PORT
var protocol := Info.PROTOCOL
const Bike = preload("res://physics/bike.gd")
var bike: Bike
const Park = preload("res://physics/park.gd")
var attempt := 0
var assist := 2
var checkpoint := 0
var gate := 0
var falls := 0
var votes: Array[int] = [0,0]
var received: Array[int] = [-1,-1]
var reason := ""
var flight := 0
var jumps := 0
var wet_stop := false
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

func _begin(as_host: bool, address := "") -> void:
	started = Time.get_ticks_msec()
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
		if state == State.RUNNING:
			act("pedal", 0)
			act("lean", 0)
			act("brake", 0)
			act("crouch", 0)

func _ready() -> void:
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost)
	multiplayer.peer_disconnected.connect(_departed)
	multiplayer.peer_connected.connect(_pending)

func _save_progress() -> void:
	if sample.is_empty():
		return
	var path := "user://progress.json"
	if "--bb-test" in OS.get_cmdline_user_args():
		path = OS.get_environment("BB_QA_DIR").path_join("progress.json")
	var file := FileAccess.open(path,FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({"cp":checkpoint,"gate":gate,"attempt":attempt,
			"falls":falls,"finished":sample.done,"valid":sample.valid}))

func _reset_room() -> void:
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
	checkpoint = 0
	gate = 0
	falls = 0
	jumps = 0
	wet_stop = false
	attempt = 0
	guest = 0
	seats.assign([0, 0])
	ready_flags.assign([false, false])
	pressed.assign([false, false])
	countdown = 0
	strokes = 0
	last_side = 0

func leave(message := "") -> void:
	_save_progress()
	if server or message.is_empty():
		resume_key = ""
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
		_hello.rpc_id(1, protocol, Info.BUILD, resume_key if resume_address==retry_address else "")

func _failed() -> void:
	if state == State.CONNECTING:
		leave("连接失败，请检查房主地址、局域网与 UDP %d。" % port)

func _lost() -> void:
	if not server and state != State.HOME:
		leave("房主已退出或连接中断，请确认房间后重试。")

func _departed(id: int) -> void:
	pending.erase(id)
	if not server or id != guest:
		return
	if bike and (paused or not bike.freeze):
		guest = 0
		reserve_until = Time.get_ticks_msec()+30000
		_pause()
		return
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
	if version != protocol or build != Info.BUILD:
		_reject.rpc_id(id, "版本不匹配，请使用相同构建")
	elif guest != 0 or (paused and key != resume_key):
		_reject.rpc_id(id, "房间已满")
	else:
		pending.erase(id)
		guest = id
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
			_restore.rpc_id(id,snapshot())

@rpc("authority","call_remote","reliable")
func _ticket(key: String) -> void:
	resume_key = key
	resume_address = retry_address

@rpc("authority","call_remote","reliable")
func _restore(frame: Dictionary) -> void:
	if paused and frame.attempt==attempt:
		playback.clear(attempt)
		_accept(frame)

@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	if state == State.CONNECTING:
		leave(reason)

func local_index() -> int:
	return 0 if server else 1

func act(action: String, value := 0) -> void:
	if state < State.LOBBY:
		return
	if state == State.RUNNING:
		if action in Inputs.ACTIONS:
			_send_input(action,value)
		return
	outgoing += 1
	if server:
		_apply(0, action, value, outgoing, attempt)
	else:
		_request.rpc_id(1, action, value, outgoing, attempt)

@rpc("any_peer", "call_remote", "reliable")
func _request(action: String, value: int, seq: int, token: int) -> void:
	if state == State.LOBBY and server and guest != 0 and multiplayer.get_remote_sender_id() == guest:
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
	if state == State.LOBBY:
		if paused and action!="ready":
			return
		if action == "assist" and index==0 and value in [0,1,2]:
			assist = value
			ready_flags.fill(false)
		elif action == "seat" and value in [0, 1, 2] and (value == 0 or value != seats[1-index]):
			seats[index] = value
			ready_flags[index] = false
		elif action == "ready" and seats[index] != 0 and guest != 0:
			ready_flags[index] = bool(value)
			if ready_flags[0] and ready_flags[1]:
				state = State.COUNTDOWN
				_mark("both_ready")
				countdown = 3
				tick_at = Time.get_ticks_msec() + 1000
		else:
			return
	elif state == State.RUNNING and action == "reset" and value == 1:
		votes[index] = bike.frames + 300
		return
	elif state == State.RUNNING and action in ["lean","brake","crouch"] and value in [0, 1]:
		if bike and not bike.freeze:
			var side := seats[index]-1
			if action == "lean":
				bike.handling.lean_keys[side] = bool(value)
			elif action == "crouch":
				bike.crouch[side] = bool(value)
			else:
				bike.brakes[side] = bool(value)
		return
	elif state == State.RUNNING and action == "pedal" and value >= 0 and value <= 1000:
		if not bike or bike.freeze:
			return
		var side := seats[index]-1
		if seq <= bike.crank.serial[side]:
			return
		bike.crank.input(side, seq, value / 1000.0)
		if pressed[index] == (value > 0):
			return
		pressed[index] = value > 0
		if value > 0:
			strokes += 1
			last_side = seats[index]
		return
	else:
		return
	_publish()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if paused and not guest and reserve_until and now>=reserve_until:
		_save_progress()
		_reset_room()
		notice = "重连等待结束，可重新选腿"
		changed.emit()
	if guest and now >= next_probe and not muted:
		next_probe = now + 300
		_probe.rpc_id(_peer(),now)
	if state == State.CONNECTING and now - started >= CONNECT_MS:
		leave("连接超时，请检查地址、同网段与 UDP %d。" % port)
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
	var side := seats[1]-1
	var input: Inputs = streams[1]
	input.queue.clear()
	# Retain the prior state so a held key cannot create a fresh edge on return.
	bike.crank.input(side, input.applied+1,0)
	bike.handling.lean_keys[side] = false
	bike.crouch[side] = false
	bike.brakes[side] = false
	pressed[1] = false
	votes[1] = 0
	unloaded = true

func _pause() -> void:
	paused = true
	state = State.LOBBY
	bike.set_physics_process(false)
	bike.freeze = true
	ready_flags.fill(false)
	pressed.fill(false)
	votes.fill(0)
	strokes = 0
	_clear_controls()
	sample = snapshot()
	notice = "骑行暂停，等待队友重新连接"
	_publish()
	if guest:
		_restore.rpc_id(guest,snapshot())

func _clear_controls() -> void:
	local_down = false
	local_seq = 0
	streams = [Inputs.new(),Inputs.new()]
	received.fill(-1)
	bike.brakes.fill(false)
	bike.crouch.fill(false)
	bike.handling.lean_keys.fill(false)
	bike.crank.held.fill(0.0)
	bike.crank.serial.fill(-1)
	bike.crank.released = true
	bike.crank.pending = -1
	bike.crank.result.fill("等待踩踏")

func _resume() -> void:
	paused = false
	attempt += 1
	last_signal = Time.get_ticks_msec()
	unloaded = false
	_clear_controls()
	bike.freeze = false
	bike.linear_velocity = Vector3.ZERO
	bike.angular_velocity = Vector3.ZERO
	bike.set_physics_process(true)
	reason = "resume"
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
		bike.free()
	attempt += 1
	streams = [Inputs.new(), Inputs.new()]
	reason = cause
	flight = 0
	votes.fill(0)
	received.fill(-1)
	pressed.fill(false)
	strokes = 0
	last_side = 0
	gate = mini(checkpoint,2) * Park.COUNT
	bike = Bike.new()
	bike.cfg.assist = assist
	add_child(bike)
	bike.place([0, Park.CROSS, Park.CROSS, 57, 90][checkpoint],0,0,true)
	playback.clear(attempt)
	sample = snapshot()
	_mark("attempt=%d cp=%d cause=%s" % [attempt, checkpoint, reason])

func snapshot() -> Dictionary:
	var f := bike.snapshot()
	f.merge({"stamp":Time.get_ticks_msec(),"velocity":bike.linear_velocity,
		"wheel_rate":f.speed/bike.cfg.radius, "down":pressed.duplicate(),"count":strokes,"last":last_side,
		"ack":[streams[0].applied,streams[1].applied], "attempt":attempt, "cp":checkpoint, "gate":gate, "falls":falls, "jumps":jumps,
		"reason":reason, "votes":2-votes.count(0), "wet_stop":wet_stop, "tick":bike.frames})
	return f

func _advance_course() -> void:
	var m := -bike.position.z
	var grounded: bool = bike.loads.min()>0
	for i in 2:
		if votes[i] <= bike.frames:
			votes[i] = 0
	var crash := bike.position.y < -1.4 or bike.basis.y.y < 0.43 or absf(bike.handling.roll)>0.95
	var missed := gate < 2*Park.COUNT and m>27
	if crash or votes.min()>0 or missed:
		falls += int(crash)
		spawn("fall" if crash else ("miss" if missed else "reset"))
		_publish()
		return
	if gate < 2*Park.COUNT:
		var target := Park.gate(gate)
		if grounded and bike.position.slide(Vector3.UP).distance_to(target) < 2.65:
			gate += 1
			checkpoint = gate / Park.COUNT
	elif grounded:
		if m >= 37 and m < 55 and bike.linear_velocity.length()<0.09 and bike.brakes.has(true):
			wet_stop = true
		if m >= 57:
			checkpoint = maxi(checkpoint,3)
		if m >= 90:
			checkpoint = 4
		if m >= Park.FINISH:
			bike.freeze = true
			bike.set_physics_process(false)
	if bike.frames > 2 and bike.loads.max()==0:
		if flight == 0:
			_mark("takeoff attempt=%d tick=%d m=%.2f" % [attempt,bike.frames,m])
		flight += 1
	elif flight > 0:
		if flight >= 3 and m > 73 and m < 89:
			jumps += 1
		_mark("landing attempt=%d tick=%d m=%.2f air_ticks=%d" % [attempt,bike.frames,m,flight])
		flight = 0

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
	var old_cp := checkpoint
	var old_attempt := attempt
	if attempt > 0:
		for i in 2:
			streams[i].drain(Time.get_ticks_msec(),bike.frames,_scheduled.bind(i))
		_advance_course()
	sample = snapshot()
	sample.done = bike.freeze
	if bike.freeze:
		_event("finish")
	elif attempt!=old_attempt:
		_event("reset")
	elif checkpoint!=old_cp:
		_event("checkpoint")
	elif guest and Engine.get_physics_frames() % (60 / Playback.HZ) == 0:
		_motion.rpc_id(guest,sample)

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
	pressed.assign(frame.down)
	strokes = frame.count
	last_side = frame.last
	checkpoint = frame.cp
	falls = frame.falls
	gate = frame.gate
	jumps = frame.jumps
	wet_stop = frame.wet_stop

func render_frame() -> Dictionary:
	if server or sample.is_empty() or sample.done:
		return sample
	return playback.view(host_time()-clock.delay()-Playback.BUFFER_MS)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _motion(frame: Dictionary) -> void:
	if not server and state == State.RUNNING and not muted:
		_accept(frame)

func _publish() -> void:
	if guest:
		_sync.rpc_id(guest, state, seats, ready_flags, pressed, countdown, strokes, last_side, attempt, assist, paused)
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func _sync(stage: int, roles: Array, flags: Array, inputs: Array, seconds: int, total: int, side: int, token: int, level: int, suspended := false) -> void:
	if server or state == State.HOME:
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
		sample = {}
		local_down = false
		local_seq = 0
		streams = [Inputs.new(), Inputs.new()]
		attempt = token
		playback.clear(attempt)
	seats.assign(roles)
	ready_flags.assign(flags)
	pressed.assign(inputs)
	countdown = seconds
	strokes = total
	last_side = side
	notice = ""
	changed.emit()
