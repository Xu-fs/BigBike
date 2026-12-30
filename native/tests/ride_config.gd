extends SceneTree
const Room = preload("res://session.gd")
const Config = Room.Config
const Trial = preload("res://levels/fork_trial.gd")
const RIDGE := "7cea178d1afd5db9b4aa0ad1f1d3d14fe3da963bcf2de653231b17f8f6af1000"
const CUT := "2b979fe01af4a22418e6cc653889eb94737ac270fa42abc225f2b95467ef6c94"
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var room := Room.new()
	root.add_child(room)
	var original := room.config_id()
	print("CONFIG ", original)
	# Shared by both CI and the Mac suite. Update deliberately with rule/data revisions.
	check(original == "f641fe8cad890cf3031fddf0ee217665bf6afc6a2ddbe360c046db3d6f99d78b", "Pine Ridge fixture")
	for shortcut in [false, true]:
		room.route = Trial.build(shortcut)
		var expected := CUT if shortcut else RIDGE
		print("CONFIG ", "cut " if shortcut else "ridge ", room.config_id())
		check(room.config_id() == expected, "fork fixture " + str(shortcut))
		room.route.segments.reverse()
		check(room.config_id() == expected, "segment declaration order")
		room.route.find(&"ridge").gap.x = -0.0
		check(room.config_id() == expected, "signed zero")
	room.route = null
	var copy := room.layout.duplicate() as Config.Layout
	copy.title = "Different title"
	check(copy.resource_path.is_empty() and Config.signature(copy, room.tuning) == original, "cosmetic or path")
	for key in ["gates_per_loop","gate_radius","crossing","gravel_start","wet_start",
			"wet_end","ramp_start","lip","landing_end","finish"]:
		var old: Variant = copy.get(key)
		copy.set(key, old + 1)
		check(Config.signature(copy, room.tuning) != original, key)
		copy.set(key, old)
	copy.radii.y += 0.5
	check(Config.signature(copy, room.tuning) != original, "radii")
	check(Config.signature(room.layout, room.tuning, Config.RULES+1) != original, "rule revision")
	room.tuning.assist = 0
	check(room.config_id() == original, "lobby override")
	for key in ["foot_force", "friction", "buffer_ms", "mass_kg", "max_steer", "wet_friction", "gear"]:
		var old: Variant = room.tuning.get(key)
		room.tuning.set(key, old + 1)
		check(room.config_id() != original, key)
		room.tuning.set(key, old)
	var friction := room.tuning.friction
	room.tuning.friction += 1e-12
	check(room.config_id() != original, "small tuning change")
	room.tuning.friction = friction
	room.tuning.foot_force = 801
	room.assist = 1
	room.spawn("start")
	check(room.bike.cfg.foot_force == 801 and room.bike.cfg.assist == 1, "active settings")
	check(room.bike.cfg != room.tuning and room.tuning.assist == 0, "isolated settings")
	room.free()
	print("ride config checks finished")
	quit(int(failed))
