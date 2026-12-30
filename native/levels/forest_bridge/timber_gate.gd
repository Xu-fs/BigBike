extends RefCounted
## Phase in authority physics ticks. No local wall clock on either display.
const AT := 58.0
const WARN := 300
const LOWER := 420
const RAISE := 600
const PERIOD := 660
const TRAVEL := 60

static func clearance(phase: int) -> float:
	if phase < LOWER:
		return 1.0
	if phase < RAISE:
		return 1.0 - smoothstep(LOWER, LOWER + TRAVEL, phase)
	return smoothstep(RAISE, PERIOD, phase)

static func signal_name(phase: int) -> String:
	if phase < WARN:
		return "绿灯 · 通行"
	if phase < LOWER:
		return "黄灯 · 即将关闭"
	if phase >= RAISE:
		return "抬闸 · 等绿灯"
	return "红灯 · 停车"

static func advance(phase: int, segment: StringName, s: float) -> int:
	# A bike already entering on amber has priority until its rear clears.
	if phase == LOWER - 1 and segment == &"gate" and absf(s - AT) <= 1.1:
		return phase
	return (phase + 1) % PERIOD

static func blocked(phase: int, before: float, after: float) -> bool:
	# Sweep the front wheel through the barrier, even at high speed.
	return phase >= LOWER and before < AT - 0.9 and after >= AT - 0.9

static func should_brake(phase: int, s: float, speed: float) -> bool:
	var distance := AT - s
	if distance <= 1.1 or phase < WARN:
		return false
	if phase < LOWER and (distance + 1.1) * 60 < speed * (LOWER - phase):
		return false
	return distance < 3.0 + speed * speed / 4.0
