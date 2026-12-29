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
		_apply(0, action, value, outgoing)
	else:
		_request.rpc_id(1, action, value, outgoing)

@rpc("any_peer", "call_remote", "reliable")
func _request(action: String, value: int, seq: int) -> void:
	if server and guest != 0 and multiplayer.get_remote_sender_id() == guest:
		_apply(1, action, value, seq)

func _apply(index: int, action: String, value: int, seq: int) -> void:
	if state == State.LOBBY:
		if action == "seat" and value in [0, 1, 2] and (value == 0 or value != seats[1-index]):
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
			bike = Bike.new()
			add_child(bike)
			bike.place()
			sample = bike.snapshot()
			state = State.RUNNING
			_mark("ride_ready")
		_publish()

func _physics_process(_dt: float) -> void:
	if server and state == State.RUNNING and bike:
		if -bike.position.z >= Bike.Course.FINISH:
			bike.freeze = true
			bike.set_physics_process(false)
		sample = bike.snapshot()
		if guest and Engine.get_physics_frames() % 2 == 0:
			_motion.rpc_id(guest, sample)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _motion(frame: Dictionary) -> void:
	if not server and state == State.RUNNING:
		sample = frame

func _publish() -> void:
	if guest:
		_sync.rpc_id(guest, state, seats, ready_flags, pressed, countdown, strokes, last_side)
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func _sync(stage: int, roles: Array, flags: Array, inputs: Array, seconds: int, total: int, side: int) -> void:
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
	seats.assign(roles)
	ready_flags.assign(flags)
	pressed.assign(inputs)
	countdown = seconds
	strokes = total
	last_side = side
	notice = ""
	changed.emit()
