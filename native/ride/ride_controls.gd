extends RefCounted
## Input is indexed by player, but the bike always uses anatomical left/right.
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
	elif value in [0, 1]:
		match action:
			"lean": bike.handling.lean_keys[side] = bool(value)
			"crouch": bike.crouch[side] = bool(value)
			"brake": bike.brakes[side] = bool(value)

func release(bike: Bike, player: int, seat: int, seq: int) -> void:
	var side := seat - 1
	bike.crank.input(side, seq, 0)
	bike.handling.lean_keys[side] = false
	bike.crouch[side] = false
	bike.brakes[side] = false
	pressed[player] = false

func suspend(bike: Bike) -> void:
	pressed.fill(false)
	strokes = 0
	bike.brakes.fill(false)
	bike.crouch.fill(false)
	bike.handling.lean_keys.fill(false)
	bike.crank.held.fill(0.0)
	bike.crank.serial.fill(-1)
	bike.crank.released = true
	bike.crank.pending = -1
	bike.crank.result.fill("等待踩踏")
