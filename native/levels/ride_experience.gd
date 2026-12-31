extends RefCounted
## Presentation queries only; all timing comes from the authority.
const Route = preload("res://levels/trail_route.gd")
const Layout = preload("res://levels/park_layout.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")

static func remaining(layout: Layout, f: Dictionary) -> float:
	if f.get("done", false):
		return 0.0
	if f.has("trail"):
		return maxf(0, f.trail.total - f.meters)
	var left := maxf(0, layout.finish - maxf(layout.crossing, f.meters))
	if f.gate < layout.gate_count:
		for loop in 2:
			var gates := clampi(f.gate-loop*layout.gates_per_loop, 0, layout.gates_per_loop)
			left += TAU * layout.radii[loop] * (1.0 - float(gates)/layout.gates_per_loop)
		left += maxf(0, layout.crossing-f.meters) if f.gate == 0 else 0.0
	return left

static func turn(route: Route, layout: Layout, f: Dictionary) -> Dictionary:
	if f.get("done", false):
		return {}
	if not f.has("trail"):
		if f.gate >= layout.gate_count:
			return {}
		var loop := int(f.gate / layout.gates_per_loop)
		var dist := maxf(0, layout.crossing-f.meters) if f.gate == 0 else 0.0
		if dist <= maxf(12, f.speed*3):
			return {"left":loop == 0, "distance":dist, "sharp":true}
		return {}
	if not route:
		return {}
	var segment := route.find(f.trail.segment)
	if not segment:
		return {}
	var at: float = f.trail.s
	var horizon := clampf(f.speed * 3.5, 16, 42)
	# Compare horizontal headings over a short moving window, including a legal
	# unambiguous successor. Do not guess which branch a player will choose.
	for offset in range(0, int(horizon)+1, 2):
		var s := at + offset
		var current := segment
		if s > segment.length_m():
			if segment.successors.size() != 1:
				break
			current = route.find(segment.successors[0])
			s -= segment.length_m()
		var a: Vector3 = current.sample(s).forward
		var b: Vector3 = current.sample(s+7.0).forward
		a.y = 0
		b.y = 0
		var angle := a.normalized().signed_angle_to(b.normalized(), Vector3.UP)
		if absf(angle) >= 0.20:
			return {"left":angle > 0, "distance":float(offset), "sharp":absf(angle) >= 0.38}
	return {}

static func reason(cause: String) -> String:
	match cause:
		"relay": return "接力超时摔车 · 已回到检查点，左脚先踩"
		"timber": return "撞上木闸 · 观察红灯并合力制动"
		"gap": return "断桥飞跃失败 · 提前加速并在坡唇松开下压"
		"fall": return "失去平衡或跌离路面 · 减速并保持车身稳定"
		"miss": return "偏离规定路线或漏过标记门 · 沿路线箭头行驶"
		"reset": return "主动复位 · 已返回检查点"
		"resume": return "恢复连接或练习 · 继续当前进度"
		_: return ""

static func time_text(ticks: int) -> String:
	var seconds := maxi(0,ticks) / 60.0
	return "%02d:%05.2f" % [int(seconds/60), fmod(seconds,60)]

static func split_text(ticks: Array) -> PackedStringArray:
	var result := PackedStringArray()
	var previous := 0
	for tick in ticks:
		result.append(time_text(int(tick)-previous))
		previous = int(tick)
	return result

static func record_revision(config: String, frame: Dictionary, practice: bool) -> String:
	var path := PackedStringArray()
	if frame.has("trail"):
		for id in frame.trail.path:
			path.append(str(id))
	return "experience-v1/%s/%s/%s" % [config, "ai" if practice else "coop", "/".join(path)]

static func checkpoint_summary(f: Dictionary) -> String:
	if not f.has("trail") or not f.trail.has("last_split"):
		return ""
	var stats: PackedInt32Array = f.trail.last_split
	var text := "  ·  空踩 %d" % stats[0]
	if f.cp == 5:
		text += "  ·  开闸 %d/%d" % [stats[2], stats[1]] if stats[1] else "  ·  常规通行"
		text += "  ·  断桥" if f.trail.segment == Forest.SHORT else "  ·  缓坡"
	return text

static func advice(rows: Array) -> String:
	var errors := {}
	var worst := 0
	var misses := 0
	for i in rows.size():
		var row: Dictionary = rows[i]
		for cause in row.causes:
			errors[cause] = errors.get(cause, 0) + row.causes[cause]
		if row.misses > misses:
			misses = row.misses
			worst = i
	var tips := {
		"relay":"红条出现后，换另一脚轻踩补救",
		"gap":"断桥前加速到 27 km/h，坡唇松开下压",
		"timber":"看见红灯一起刹停，绿灯再轮踩",
		"miss":"进弯先减速，沿白色标线回正",
		"fall":"弯前先收脚，松开方向后再交接",
	}
	var most := 0
	var tip := ""
	for cause in tips:
		if errors.get(cause, 0) > most:
			most = errors[cause]
			tip = tips[cause]
	if most:
		return tip
	if misses:
		return "第 %d 段空踩最多，松脚后等队友踩完" % (worst + 1)
	if rows.size() > 4 and rows[4].unlocks == 0:
		return "试试双人合刹，再连续轮踩 4 脚开闸"
	return "节奏稳定，最后 34 米轮踩冲刺"
