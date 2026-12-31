extends RefCounted
## Local lessons use accepted samples only. No input, timers or physics writes.
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Challenge = preload("res://levels/forest_bridge/forest_challenges.gd")
const Layout = preload("res://levels/park_layout.gd")
const Crank = preload("res://physics/crank.gd")
enum { PEDAL, RELEASE, BRAKE, UNLOAD }
const GOALS := [3, 3, 2, 2]
var successes := [0, 0, 0, 0]
var failures := [0, 0, 0, 0]
var previous := {}
var needs_release := false
var loaded := false
var released := false
var brake := false
var load_now := false
var release_now := false

func _pass(stage: int) -> void:
	failures[stage] = 0
	successes[stage] = mini(successes[stage] + 1, GOALS[stage])

func _miss(stage: int) -> void:
	failures[stage] += 1
	if successes[stage] < GOALS[stage] or failures[stage] >= 2:
		successes[stage] = 0

func _update_zone(f: Dictionary, layout: Layout) -> void:
	brake = false
	load_now = false
	release_now = false
	if f.has("trail"):
		if f.trail.route == Forest.ID:
			var phase := Challenge.phase(f)
			brake = Challenge.brake(f)
			load_now = phase == &"load"
			release_now = phase == &"release" and f.trail.s < Forest.LIP
	elif f.gate == layout.gate_count:
		brake = not f.wet_stop and f.meters >= layout.wet_start + 1 and f.meters < layout.wet_end - 1
		load_now = f.meters >= layout.ramp_start - 4 and f.meters < layout.lip - 1.5
		release_now = f.meters >= layout.lip - 1.5 and f.meters < layout.lip

func observe(f: Dictionary, layout: Layout, leg: int, player: int) -> void:
	var prev := previous
	if not prev.is_empty() and prev.attempt == f.attempt and prev.tick == f.tick:
		return
	previous = f
	var was_brake := brake
	_update_zone(f, layout)
	if prev.is_empty() or prev.attempt != f.attempt:
		needs_release = false
		loaded = false
		released = false
		match f.reason:
			"relay":
				_miss(PEDAL)
				_miss(RELEASE)
			"timber": _miss(BRAKE)
			"gap": _miss(UNLOAD)
		return
	if f.valid[leg] > prev.valid[leg]:
		_pass(PEDAL)
		needs_release = true
	elif f.result[leg].begins_with("空踩") and (f.result[leg] != prev.result[leg] or (f.down[player] and not prev.down[player])):
		_miss(PEDAL)
	if needs_release and not f.down[player]:
		needs_release = false
		_pass(RELEASE)
	if f.braking == 2 and (brake or was_brake) and prev.braking != 2:
		_pass(BRAKE)
	if load_now and f.crouching == 2 and f.compression >= 0.04:
		loaded = true
	if loaded and release_now and f.crouching == 0:
		released = true
	if loaded and f.jumps > prev.jumps:
		if released:
			_pass(UNLOAD)
		else:
			_miss(UNLOAD)
		loaded = false
		released = false

func hint(f: Dictionary, leg: int, down: bool, pad: bool, coast: bool) -> String:
	if f.done or f.air or f.votes > 0 or f.relay >= Crank.WARN_TICKS:
		return ""
	if brake or f.braking:
		if successes[BRAKE] >= GOALS[BRAKE] or not brake:
			return ""
		return "一起按住 " + ("LT" if pad else "S")
	if load_now or release_now:
		if successes[UNLOAD] >= GOALS[UNLOAD]:
			return ""
		return ("现在松开 " if release_now else "按住蓄力 ") + ("A" if pad else "W")
	var key := "RT" if pad else "空格"
	if f.pending == leg:
		return ""
	if down and (f.active != leg or coast):
		return "松开 " + key if successes[RELEASE] < GOALS[RELEASE] else ""
	if f.active == -1 and f.leg == leg and not coast and not down and successes[PEDAL] < GOALS[PEDAL]:
		return "踩下 " + key
	return ""
