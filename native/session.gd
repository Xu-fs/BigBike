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

func _reset_room() -> void:
	if is_instance_valid(bike):
		bike.queue_free()
		bike = null
	sample = {}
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
		_hello.rpc_id(1, protocol, Info.BUILD)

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
	var keep := seats[0]
	_reset_room()
	seats[0] = keep
	state = State.LOBBY
	notice = "队友已离开"
	changed.emit()

@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, build: String) -> void:
	if not server:
		return
	var id := multiplayer.get_remote_sender_id()
	if guest == id:
		return
	if version != protocol or build != Info.BUILD:
		_reject.rpc_id(id, "版本不匹配，请使用相同构建")
	elif guest != 0:
		_reject.rpc_id(id, "房间已满")
	else:
		pending.erase(id)
		guest = id
		_mark("handshake")
		notice = ""
		_publish()

@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	if state == State.CONNECTING:
		leave(reason)

func local_index() -> int:
	return 0 if server else 1

func act(action: String, value := 0) -> void:
	if state < State.LOBBY:
		return
	outgoing += 1
	if server:
		_apply(0, action, value, outgoing, attempt)
	else:
		_request.rpc_id(1, action, value, outgoing, attempt)

@rpc("any_peer", "call_remote", "reliable")
func _request(action: String, value: int, seq: int, token: int) -> void:
	if server and guest != 0 and multiplayer.get_remote_sender_id() == guest:
		_apply(1, action, value, seq, token)

func _apply(index: int, action: String, value: int, seq: int, token: int) -> void:
	if state == State.RUNNING:
		if token != attempt or seq <= received[index] or not bike or bike.freeze:
			return
		received[index] = seq
	if state == State.LOBBY:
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
	else:
		return
	_publish()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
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
			spawn("start")
			_mark("ride_ready")
		_publish()

func spawn(cause: String) -> void:
	if bike:
		bike.free()
	attempt += 1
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
	sample = snapshot()
	_mark("attempt=%d cp=%d cause=%s" % [attempt, checkpoint, reason])

func snapshot() -> Dictionary:
	var f := bike.snapshot()
	f.merge({"attempt":attempt, "cp":checkpoint, "gate":gate, "falls":falls, "jumps":jumps,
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
	if server and state == State.RUNNING and bike:
		if attempt > 0 and not bike.freeze:
			_advance_course()
		sample = snapshot()
		sample.done = bike.freeze
		if guest and Engine.get_physics_frames() % 2 == 0:
			_motion.rpc_id(guest, sample)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _motion(frame: Dictionary) -> void:
	if not server and state == State.RUNNING and frame.attempt == attempt:
		if sample.is_empty() or frame.tick >= sample.tick:
			sample = frame

func _publish() -> void:
	if guest:
		_sync.rpc_id(guest, state, seats, ready_flags, pressed, countdown, strokes, last_side, attempt, assist)
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func _sync(stage: int, roles: Array, flags: Array, inputs: Array, seconds: int, total: int, side: int, token: int, level: int) -> void:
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
	if attempt != token or state != State.RUNNING:
		sample = {}
		attempt = token
	seats.assign(roles)
	ready_flags.assign(flags)
	pressed.assign(inputs)
	countdown = seconds
	strokes = total
	last_side = side
	notice = ""
	changed.emit()
