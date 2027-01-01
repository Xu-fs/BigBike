extends RefCounted
## Input is indexed by player, but the bike always uses anatomical left/right.
signal fact(kind: String, leg: int, data: Dictionary)

const Bike = preload("res://physics/bike.gd")
var pressed: Array[bool] = [false, false]
var strokes := 0
var last_side := 0

func sync(down: Array, total: int, side: int) -> void:
	pressed.assign(down)
	strokes = total
	last_side = side

func apply(bike: Bike, player: int, seat: int, action: String, value: int, seq: int) -> void:
	var side := seat - 1
	if side < 0 or side > 1:
		return
	if action == "pedal":
		# Inputs drain before CourseRun evaluates the completed physics step.
		# A late press must not erase a fall that is already due.
		if bike.crank.relay >= Bike.Crank.FALL_TICKS:
			return
		if value < 0 or value > 1000 or seq <= bike.crank.serial[side]:
			return
		bike.crank.input(side, seq, value / 1000.0)
		if pressed[player] == (value > 0):
			return
		pressed[player] = value > 0
		if value > 0:
			strokes += 1
			last_side = seat
		else:
			fact.emit("release", side, {"source":"input"})
		if pressed[1-player]:
			fact.emit("overlap", -1, {"down":pressed[player], "source":"input"})
	elif value in [0, 1]:
		_key(bike, side, action, bool(value), "input")

func _key(bike: Bike, side: int, action: String, down: bool, source: String) -> void:
	var keys: Array
	match action:
		"lean": keys = bike.handling.lean_keys
		"crouch": keys = bike.crouch
		"brake": keys = bike.brakes
		_: return
	if keys[side] != down:
		keys[side] = down
		fact.emit(action, side, {"down":down, "source":source})

func release(bike: Bike, player: int, seat: int, seq: int) -> void:
	var side := seat - 1
	bike.crank.input(side, seq, 0, true)
	var was_down := pressed[player]
	pressed[player] = false
	if was_down:
		fact.emit("release", side, {"source":"auto"})
		if pressed[1-player]:
			fact.emit("overlap", -1, {"down":false, "source":"auto"})
	for action in ["lean","crouch","brake"]:
		_key(bike, side, action, false, "auto")

func suspend(bike: Bike, source := "pause") -> void:
	var overlap := pressed.count(true) == 2
	pressed.fill(false)
	strokes = 0
	for side in 2:
		if bike.crank.held[side] > 0:
			fact.emit("release", side, {"source":source})
		for action in ["lean","crouch","brake"]:
			_key(bike, side, action, false, source)
	if overlap:
		fact.emit("overlap", -1, {"down":false, "source":source})
	bike.crank.held.fill(0.0)
	bike.crank.serial.fill(-1)
	bike.crank.released = true
	bike.crank.pending = -1
	bike.crank.result.fill("等待踩踏")
