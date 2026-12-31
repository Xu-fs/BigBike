extends RefCounted
## Wire format for compatibility, independent of resource names and local settings.
const Encoding = preload("res://net/config_encoding.gd")
const Layout = preload("res://levels/park_layout.gd")
const Tuning = preload("res://physics/tuning.gd")
const CourseRun = preload("res://ride/course_run.gd")
# Increment when physics or rule semantics change without changing exported data.
const RULES := 2
const MISMATCH := "赛道或物理配置不一致，请核对地图与参数后重新入房"

static func signature(course: Layout, cfg: Tuning, rules := RULES) -> String:
	var road := [course.crossing, course.radii.x, course.radii.y, course.gates_per_loop,
		course.gate_radius, course.gravel_start, course.wet_start, course.wet_end,
		course.ramp_start, course.lip, course.landing_end, course.finish]
	for cp in 5:
		road.append(course.spawn_distance(cp))
	var tuning := {}
	# Only numeric script exports are part of Tuning. Assist is negotiated in
	# the lobby and checked separately on ready, overriding the local default.
	for field in cfg.get_property_list():
		if field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and field.usage & PROPERTY_USAGE_STORAGE:
			if field.name != "assist":
				tuning[field.name] = cfg.get(field.name)
	var data := [rules, Engine.physics_ticks_per_second, CourseRun.VOTE_TICKS,
		CourseRun.Bike.Crank.WARN_TICKS, CourseRun.Bike.Crank.FALL_TICKS, road, tuning]
	return Encoding.digest(data)
