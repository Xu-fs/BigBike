extends Node

signal changed
signal rejected(reason: String)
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
var tick_at := 0

func _ready() -> void:
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed)
	multiplayer.server_disconnected.connect(_lost)
	multiplayer.peer_disconnected.connect(_departed)

func _reset_room() -> void:
	guest = 0
	seats.assign([0, 0])
	ready_flags.assign([false, false])
	pressed.assign([false, false])
	countdown = 0
	strokes = 0
	last_side = 0

func leave(message := "") -> void:
	state = State.HOME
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
	var peer := ENetMultiplayerPeer.new()
	# Allow a pending handshake to receive an explicit room-full response.
	if peer.create_server(port, 3) != OK:
		leave("无法创建房间，请检查 UDP 端口 %d" % port)
		return
	multiplayer.multiplayer_peer = peer
	server = true
	notice = ""
	state = State.LOBBY
	changed.emit()

func join(address: String) -> void:
	if state != State.HOME:
		return
	var peer := ENetMultiplayerPeer.new()
	if not address.is_valid_ip_address() or peer.create_client(address, port) != OK:
		leave("地址无效")
		return
	state = State.CONNECTING
	multiplayer.multiplayer_peer = peer
	notice = "连接中…"
	changed.emit()

func _connected() -> void:
	if state == State.CONNECTING:
		_hello.rpc_id(1, protocol, Info.BUILD)

func _failed() -> void:
	leave("连接失败")

func _lost() -> void:
	leave("房主已退出或连接中断")

func _departed(id: int) -> void:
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
		guest = id
		notice = ""
		_publish()

@rpc("authority", "call_remote", "reliable")
func _reject(reason: String) -> void:
	leave(reason)
	rejected.emit(reason)

func local_index() -> int:
	return 0 if server else 1

func act(action: String, value := 0) -> void:
	if state < State.LOBBY:
		return
	if server:
		_apply(0, action, value)
	else:
		_request.rpc_id(1, action, value)

@rpc("any_peer", "call_remote", "reliable")
func _request(action: String, value: int) -> void:
	if server and guest != 0 and multiplayer.get_remote_sender_id() == guest:
		_apply(1, action, value)

func _apply(index: int, action: String, value: int) -> void:
	if state == State.LOBBY:
		if action == "seat" and value in [0, 1, 2] and (value == 0 or value != seats[1-index]):
			seats[index] = value
			ready_flags[index] = false
		elif action == "ready" and seats[index] != 0 and guest != 0:
			ready_flags[index] = not ready_flags[index]
			if ready_flags[0] and ready_flags[1]:
				state = State.COUNTDOWN
				countdown = 3
				tick_at = Time.get_ticks_msec() + 1000
		else:
			return
	elif state == State.RUNNING and action == "pedal" and value in [0, 1]:
		if pressed[index] == bool(value):
			return
		pressed[index] = bool(value)
		if value == 1:
			strokes += 1
			last_side = seats[index]
	else:
		return
	_publish()

func _process(_delta: float) -> void:
	if server and state == State.COUNTDOWN and Time.get_ticks_msec() >= tick_at:
		countdown -= 1
		tick_at += 1000
		if countdown == 0:
			state = State.RUNNING
		_publish()

func _publish() -> void:
	if guest:
		_sync.rpc_id(guest, state, seats, ready_flags, pressed, countdown, strokes, last_side)
	changed.emit()

@rpc("authority", "call_remote", "reliable")
func _sync(stage: int, roles: Array, flags: Array, inputs: Array, seconds: int, total: int, side: int) -> void:
	if server or state == State.HOME:
		return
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
