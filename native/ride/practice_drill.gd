extends RefCounted
## Local goals on the active park. The course still owns gate order, contacts and falls.
const Bike = preload("res://physics/bike.gd")
const Run = preload("res://ride/course_run.gd")
const Line = preload("res://ride/riding_line.gd")
const Layout = preload("res://levels/park_layout.gd")

enum { FULL, RELAY, TURN, STOP, JUMP }
const TITLES := ["全程练习", "轮踩接力", "单圈压弯", "湿地刹停", "跳台落地"]
const TASKS := [
	"左右脚交替发力，骑过双圈和跳台",
	"左脚先踩，连续接力两轮，避免空踩",
	"沿自己一侧绕一圈，依次通过所有标记门",
	"在湿木板上按住 S，让 AI 和你一起刹停",
	"坡前按住 W，在坡唇松开并完成落地",
]
const STREAK := 4
var mode := FULL
var ticks := 0
var passed := false
var result := ""
var lean_held := false
var _loaded := false
var _released := false
var _held := false
var _start_gate := 0

func prepare(run: Run, leg: int) -> void:
	# Full-course timing spans checkpoint respawns. Drills time each attempt.
	if mode != FULL:
		ticks = 0
	result = ""
	passed = false
	lean_held = false
	_loaded = false
	_released = false
	_held = false
	match mode:
		RELAY: run.checkpoint = 0
		TURN: run.checkpoint = leg
		STOP: run.checkpoint = 2
		JUMP: run.checkpoint = 3
	_start_gate = mini(run.checkpoint, 2) * run.layout.gates_per_loop
	if mode != FULL:
		run.wet_stop = false
		run.jumps = 0

func _end(success: bool, message: String) -> void:
	passed = success
	result = message

func release_keys() -> void:
	lean_held = false
	# Losing focus is not a timed jump release.
	_held = false

func assisted_lean(f: Dictionary, course: Layout, leg: int) -> int:
	# Limit the learner's steering pulses only while their own key is held.
	if not lean_held:
		return 0
	var error: float = Line.steer(f, course) - f.steer
	return int(error > 0.012 if leg == 0 else error < -0.012)

func advance(run: Run, bike: Bike, leg: int) -> void:
	ticks += 1
	var m := -bike.position.z
	var course := run.layout
	match mode:
		RELAY:
			if bike.crank.streak >= STREAK and bike.crank.active == -1:
				_end(true, "两轮接力完成，下一步试试压弯")
			elif m >= course.crossing + 1:
				_end(false, "等轮到你的提示再按下，换脚时记得松开")
		TURN:
			if run.gate - _start_gate >= course.gates_per_loop:
				_end(true, "本圈标记门全部通过")
		STOP:
			if run.wet_stop and bike.brakes[leg]:
				_end(true, "已在湿木板上与 AI 合力刹停")
			elif m >= course.wet_end - 1:
				_end(false, "越过刹停区，下次进入湿木板后提早按 S")
		JUMP:
			if bike.crouch[leg] and m >= course.ramp_start - 4 and m < course.lip and bike.compression > 0.04:
				_loaded = true
			if _loaded and _held and not bike.crouch[leg] and m >= course.ramp_start and m <= course.lip:
				_released = true
			_held = bike.crouch[leg]
			if run.jumps > 0:
				if not _loaded:
					_end(false, "下压不足，靠近坡道时按住 W")
				elif not _released:
					_end(false, "在上坡后、离开坡唇前松开 W")
				else:
					_end(true, "压车、释放和落地全部完成")
			elif m >= course.landing_end + 1:
				_end(false, "没有完成腾空，进入坡道前继续轮踩加速")

func progress(f: Dictionary, course: Layout) -> float:
	if passed:
		return 1.0
	var ratio := 0.0
	match mode:
		RELAY: ratio = float(f.streak) / STREAK
		TURN: ratio = float(f.gate - _start_gate) / course.gates_per_loop
		STOP: ratio = inverse_lerp(course.crossing, course.wet_end - 1, f.meters)
		JUMP: ratio = inverse_lerp(course.spawn_distance(3), course.landing_end, f.meters)
	return clampf(ratio, 0, 1)

func guidance(f: Dictionary, course: Layout, leg: int, beginner: bool) -> String:
	var m: float = f.meters
	match mode:
		RELAY:
			return "连续有效 %d / %d    ·    看换脚提示，松开再踩" % [mini(STREAK, f.streak), STREAK]
		TURN:
			var key := "A" if leg == 0 else "D"
			var sign_leg := 1 if leg == 0 else -1
			var delta: float = sign_leg * (Line.steer(f, course) - f.steer)
			var hint := "短按 " + key + " 压弯" if delta > 0.04 else "松开 " + key + " 回正"
			if beginner:
				hint = "按住 %s 压弯，入门档限制转角" % key
			return "本圈 %02d / %02d    ·    %s" % [f.gate-_start_gate, course.gates_per_loop, hint]
		STOP:
			if m < course.wet_start + 1:
				return "距刹停区 %.1f m    ·    继续轮踩" % (course.wet_start + 1 - m)
			return "按住 S 刹停    ·    剩余 %.1f m" % maxf(0, course.wet_end - 1 - m)
		JUMP:
			if m < course.ramp_start - 4:
				return "继续加速    ·    距下压点 %.1f m" % (course.ramp_start - 4 - m)
			if m < course.ramp_start:
				return "按住 W 下压，保持速度"
			return "松开 W，准备落地" if m <= course.lip else "保持车身平稳，等待落地"
	return ""
