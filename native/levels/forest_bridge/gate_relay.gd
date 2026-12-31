extends RefCounted
## Optional cooperation at CP04. Only accepted crank strokes advance the window.
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
const Crank = preload("res://physics/crank.gd")
enum { APPROACH, ARMED, WON, MISSED }
const START := 22.0
const END := 36.0
const LIMIT := 48.0
const MAX_SPEED := 4.4
const HOLD := 9
const WINDOW := 240
const GOAL := 4
const EXTRA_GREEN := 180
var state := APPROACH
var progress := 0
var remaining := 0
var _held := 0
var _start_count := 0
var _misses := 0
var normal_phase := -1

func step(s: float, speed: float, brakes: int, crank: Crank, phase: int) -> int:
	if state == WON:
		normal_phase = Timber.advance(normal_phase, &"gate", s)
		if phase < Timber.WARN and remaining > 0:
			remaining -= 1
			return 0
		return phase
	if state == APPROACH:
		if s < START or s > END:
			_held = 0
			return phase
		_held = _held + 1 if brakes == 2 and speed >= 0 and speed <= MAX_SPEED else 0
		if _held >= HOLD:
			state = ARMED
			remaining = WINDOW
			_start_count = crank.accepted[0] + crank.accepted[1]
			_misses = crank.misses
		return phase
	if state != ARMED:
		return phase
	remaining -= 1
	if remaining <= 0 or s > LIMIT or crank.misses != _misses:
		state = MISSED
		remaining = 0
		return phase
	var total: int = crank.accepted[0] + crank.accepted[1]
	if brakes != 0:
		# Strokes made against either brake cannot unlock the gate.
		_start_count = total - progress
		return phase
	progress = total - _start_count
	if progress < GOAL:
		return phase
	state = WON
	remaining = EXTRA_GREEN
	normal_phase = phase
	# Reverse a descending arm at its current height. Never drop a raised arm.
	if phase > Timber.LOWER and phase < Timber.RAISE:
		return Timber.RAISE + maxi(0, Timber.TRAVEL - (phase - Timber.LOWER))
	return phase if phase >= Timber.RAISE else 0

func summary() -> PackedInt32Array:
	return PackedInt32Array([state, progress, remaining])

static func hint(t: Dictionary, pad: bool) -> String:
	if not t.has("coop") or t.s > Timber.AT + 1.1:
		return ""
	var info: PackedInt32Array = t.coop
	match info[0]:
		APPROACH:
			if t.s > END:
				return ""
			if t.s < START:
				return "选做 · %d m 后双人合刹，再轮踩抢绿灯\n也可按灯通行，过闸左转走缓坡" % ceili(START - t.s)
			return "选做 · 同按 %s 减至 15 km/h 内\n松刹后连续轮踩 4 脚，空踩失效" % ("LT" if pad else "S")
		ARMED:
			return "松刹轮踩   %d / 4 脚  ·  %.1f 秒\n在距闸 10 m 前完成，空踩失效" % [info[1],ceilf(info[2]/6.0)/10.0]
		WON:
			if t.timber >= Timber.RAISE:
				return "配合成功 · 正在抬闸\n等绿灯亮起再通过"
			if t.timber < Timber.WARN:
				return "配合成功 · 绿灯剩余 %.1f 秒\n过闸左转缓坡，直行断桥" % ((info[2]+Timber.WARN-t.timber)/60.0)
		MISSED:
			return "本次配合未完成 · 仍可通行\n留意闸灯，红灯停车等绿灯"
	return ""
