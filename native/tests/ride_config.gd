extends SceneTree
const Room = preload("res://session.gd")
const Config = Room.Config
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
	check(original == "ec955692093d25488b87dc7500509c21b5b7e3ac4b0e808180b6555a2bd5076d", "Pine Ridge fixture")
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
	room.tuning.foot_force = 801
	room.assist = 1
	room.spawn("start")
	check(room.bike.cfg.foot_force == 801 and room.bike.cfg.assist == 1, "active settings")
	check(room.bike.cfg != room.tuning and room.tuning.assist == 0, "isolated settings")
	room.free()
	print("ride config checks finished")
	quit(int(failed))
