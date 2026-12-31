extends Control
## Local, read-only steering aid. Positive bike steer points left on screen.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Relay = preload("res://levels/forest_bridge/gate_relay.gd")
const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")
const Layout = preload("res://levels/park_layout.gd")
const Line = preload("res://ride/riding_line.gd")
const Map = preload("res://course_map.gd")
const LIMIT := 0.38
const INK := Color("081c23ef")
const MUTED := Color("b5cacc")
const WHITE := Color("f5faf7")
const COAST_SPEED := 4.2
var caption := Label.new()
var prompt := Label.new()
var next_gate := Label.new()
var desired := 0.0
var actual := 0.0
var color := WHITE
var direction := 0
var last_attempt := -1
var last_gate := -1

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(244, 115)
	for item: Label in [caption, prompt, next_gate]:
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_theme_font_size_override("font_size", 14 if item != prompt else 19)
		item.add_theme_color_override("font_color", MUTED)
		add_child(item)
	caption.position = Vector2(15, 9)
	next_gate.position = Vector2(15, 84)
	prompt.position = Vector2(48, 32)

static func lane(angle: float) -> float:
	return 122.0 - 102.0 * clampf(angle/LIMIT, -1, 1)

static func target(f: Dictionary, course: Layout) -> float:
	if f.gate >= course.gate_count:
		return 0.0
	return Line.steer(f, course)

static func coast(f: Dictionary, course: Layout) -> bool:
	if Line.relay_due(f):
		return false
	if f.has("trail") and f.trail.route == Forest.ID:
		if f.trail.has("coop") and f.trail.coop[0] == Relay.ARMED:
			return false
		var phase := Challenges.phase(f)
		if phase in [&"approach",&"load",&"release",&"sprint"]:
			return false
		return f.pending == -1 and f.speed >= Challenges.pace(f)
	if f.has("trail") and f.trail.segment == &"jump":
		return false
	return f.gate < course.gate_count and f.pending == -1 and f.speed >= COAST_SPEED

static func instruction(error: float, previous: int) -> int:
	# Hysteresis suppresses rapid alternating prompts around the target.
	if error > 0.047 or (previous == 1 and error > 0.012):
		return 1
	if error < -0.047 or (previous == -1 and error < -0.012):
		return -1
	return 0

static func steering_cue(goal: float, steer: float, previous: int) -> int:
	# Releasing both keys already centres the bars. Do not ask the other
	# rider to countersteer when we've only overshot the same bend.
	var cue := instruction(goal - steer, previous)
	return 0 if cue * goal <= 0 else cue

static func approach(f: Dictionary, course: Layout, turn_drill: bool) -> String:
	if f.gate == 0 and f.meters < course.crossing - 2:
		return "前方左弯    %.1f m" % (course.crossing - f.meters)
	if (f.gate + 1) % course.gates_per_loop == 0:
		if turn_drill:
			return "本圈最后一道门"
		return "过门后交给右腿" if f.gate + 1 == course.gates_per_loop else "过门后回正，进入直道"
	return "左圈    ·    蓝线" if f.gate < course.gates_per_loop else "右圈    ·    橙线"

func update_hint(f: Dictionary, course: Layout, leg: int, pad: bool, ai: bool,
		turn_drill: bool, beginner: bool) -> void:
	if f.attempt != last_attempt or f.gate != last_gate:
		direction = 0
		last_attempt = f.attempt
		last_gate = f.gate
	desired = target(f, course)
	actual = f.steer
	direction = steering_cue(desired, actual, direction)
	var marker: Vector3 = f.trail.marker if f.has("trail") else course.gate(f.gate)
	var distance: float = f.position.distance_to(marker)
	caption.text = approach(f, course, turn_drill)
	next_gate.text = "门 %02d    ·    %.1f m    ·    白点为转把" % [f.gate+1, distance]
	if f.has("trail"):
		caption.text = preload("res://levels/route_guide.gd").trail_hint(f)
		if pad:
			caption.text = caption.text.replace(" W"," A")
		next_gate.text = "距标记 %.1f m    ·    白点为转把" % distance
	var left := direction == 1
	var mine := direction == (1 if leg == 0 else -1)
	color = Map.CYAN if left else Map.GOLD
	var key := "A" if left else "D"
	if pad:
		key = "左方向键" if left else "右方向键"
	if turn_drill and beginner:
		key = ("左方向键" if leg == 0 else "右方向键") if pad else ("A" if leg == 0 else "D")
		prompt.text = "按住 %s 压弯" % key
		direction = 1 if leg == 0 else -1
		color = Map.CYAN if leg == 0 else Map.GOLD
	elif direction == 0:
		if absf(actual) > absf(desired) + 0.047:
			prompt.text = "松开，让车把回正"
		else:
			prompt.text = "转角合适，松开键" if absf(desired) > 0.04 else "回正，沿线骑行"
		color = WHITE
	elif mine:
		prompt.text = "轻点 %s 向%s" % [key, "左" if left else "右"]
	else:
		prompt.text = "松开，%s向%s压弯" % ["AI" if ai else "队友", "左" if left else "右"]
	prompt.add_theme_color_override("font_color", color)
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)
	draw_line(Vector2(16, 74), Vector2(228, 74), Color("46606a"), 4)
	for x in [20, 71, 122, 173, 224]:
		draw_line(Vector2(x, 70), Vector2(x, 78), MUTED, 1)
	var x := lane(desired)
	var tint := WHITE if absf(desired) < 0.01 else (Map.CYAN if desired > 0 else Map.GOLD)
	draw_line(Vector2(x-8, 74), Vector2(x+8, 74), tint, 9)
	draw_circle(Vector2(lane(actual), 74), 6, INK)
	draw_circle(Vector2(lane(actual), 74), 4, WHITE)
	if direction:
		var d := direction * 7.0
		for center in [23, 32]:
			draw_polyline(PackedVector2Array([Vector2(center+d,38),Vector2(center,45),Vector2(center+d,52)]),color,3,true)
	else:
		draw_line(Vector2(26, 54), Vector2(26, 36), color, 3)
		draw_polyline(PackedVector2Array([Vector2(19,43),Vector2(26,36),Vector2(33,43)]),color,3,true)
