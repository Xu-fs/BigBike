extends RefCounted

signal fact(kind: String, leg: int, data: Dictionary)

const Tuning = preload("res://physics/tuning.gd")
const START := 0.68
# Elapsed authority ticks since the last accepted stroke, including its power phase.
const WARN_TICKS := 90
const FALL_TICKS := WARN_TICKS + 42
var relay := -1
var cfg: Tuning
var angle := START
var omega := 0.0
var turn := 0
var active := -1
var accepted := [0,0]
var attempts := [0,0]
var held := [0.0,0.0]
var serial := [-1,-1]
var result := ["等待踩踏","等待踩踏"]
var strength := 0.0
var released := false
var elapsed := 0.0
var pending := -1
var remaining := 0.0
var streak := 0
var best := 0
var misses := 0

func miss(side: int, reason: String) -> void:
	misses += 1
	result[side] = "空踩 · 等待换脚"
	streak = 0
	fact.emit("miss", side, {"reason":reason})

func _init(settings: Tuning) -> void:
	cfg = settings

func next_leg() -> int:
	return turn % 2

func torque(side: int, force: float) -> float:
	return maxf(0.0, sin(angle + side * PI)) * cfg.crank_length * force

# side is anatomical (left=0), regardless of which peer hosts.
func input(side: int, seq: int, value: float, automatic := false) -> void:
	if seq <= serial[side]:
		return
	serial[side] = seq
	var down: bool = held[side] > 0
	held[side] = clampf(value, 0, 1)
	if held[side] == 0 and pending == side:
		pending = -1
		if automatic:
			result[side] = "等待踩踏"
		else:
			miss(side, "cancelled")
	if held[side] == 0 and active == side:
		released = true
	if down or held[side] == 0:
		return
	attempts[side] += 1
	if active != -1 and active != side and cfg.buffer_ms > 0:
		pending = side
		remaining = cfg.buffer_ms * 0.001
		result[side] = "等待踏板进入发力区"
		return
	if side != next_leg() or active != -1:
		miss(side, "busy" if active != -1 else "wrong_leg")
		return
	begin(side)

func begin(side: int) -> void:
	var rescue := relay >= WARN_TICKS
	var buffered := pending == side
	result[side] = "补踩成功" if rescue else "有效发力"
	relay = 0
	pending = -1
	active = side
	streak += 1
	best = maxi(best,streak)
	released = false
	elapsed = 0
	accepted[side] += 1
	fact.emit("stroke", side, {"rescue":rescue, "buffered":buffered})

func balance_step(suspended: bool) -> float:
	if relay < 0:
		return 0.0
	# A planned stop can pause the handoff, never cancel an existing warning.
	if not suspended or relay >= WARN_TICKS:
		relay = mini(relay + 1, FALL_TICKS)
		if relay == WARN_TICKS:
			fact.emit("danger", next_leg(), {"relay":relay})
	if relay < WARN_TICKS:
		return 0.0
	# Lean toward the weighted foot until the opposite foot takes over.
	var severity := inverse_lerp(WARN_TICKS, FALL_TICKS, relay)
	return (1.0 if next_leg() == 1 else -1.0) * lerpf(0.26, 0.86, severity)

func advance(dt: float, speed: float, rear_load: float) -> float:
	if pending >= 0:
		if remaining < -0.000001:
			miss(pending, "expired")
			pending = -1
		elif pending == next_leg() and active == -1:
			begin(pending)
		remaining -= dt
	var edge := (turn + 1) * PI
	if active == -1:
		# Limited unloaded indexing near dead centre, never driving the tyre.
		var correction := minf(START + turn*PI - angle, 3.0*dt)
		omega = maxf(0, correction / dt)
		angle += maxf(0, correction)
		return 0
	elapsed += dt
	strength = move_toward(strength, held[active], dt*9)
	var output := 0.0
	var travel_per_rad := cfg.gear * cfg.radius
	var free_rate := maxf(0, speed) / travel_per_rad
	var moment := torque(active, cfg.foot_force * strength) if not released else 0.0
	# The pawls engage only once the chain catches the wheel.
	var available := maxf(0, moment - maxf(0, free_rate-omega)*cfg.crank_inertia/dt)
	if rear_load > 0 and available > 0:
		output = minf(available * cfg.efficiency / travel_per_rad, cfg.friction * rear_load)
		omega = free_rate + dt * output / (cfg.mass_kg * travel_per_rad)
	else:
		omega = minf(14, omega + moment * dt / cfg.crank_inertia)
		if moment == 0:
			omega = move_toward(omega, 0, dt*3)
	# Recover from a stalled stroke without adding any extra propulsive force.
	if released or elapsed > 0.65 or edge-angle < 0.18:
		omega = maxf(omega, 4.6)
	if angle-turn*PI < 0.35:
		omega = maxf(omega, 3.0)
	angle += omega*dt
	if angle >= edge:
		turn += 1
		active = -1
		strength = 0
	return output
