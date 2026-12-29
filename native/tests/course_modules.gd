extends SceneTree

const Room = preload("res://session.gd")
const Guide = preload("res://levels/route_guide.gd")
const Layout = preload("res://levels/park_layout.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func run() -> void:
	var base: Layout = load(Room.Park.DEFAULT_PATH)
	var variant := base.duplicate() as Layout
	variant.gates_per_loop = 8
	variant.crossing = 14
	variant.wet_end = 60
	variant.finish = 125
	check(variant.validate() and base.validate(), "valid layouts")
	check(base.gate_count == 24 and base.finish == 100, "resource isolation")
	var invalid := variant.duplicate() as Layout
	invalid.finish = invalid.lip
	check(not invalid.validate(), "reject finish before landing")

	var scene := (load("res://main.tscn") as PackedScene).instantiate()
	scene.layout = variant
	root.add_child(scene)
	var room: Room = scene.get_node("Session")
	var trail := scene.get_node("Trail")
	check(room.run.layout == variant and trail.layout == variant, "shared scene layout")
	check(variant.surface_at(58) == 2 and base.surface_at(58) == 0, "surface boundaries")
	trail.show_gate(15)
	check(trail.beacon.visible and trail.beacon.position.is_equal_approx(variant.gate(15)), "last beacon")
	trail.show_gate(16)
	check(not trail.beacon.visible, "no extra beacon")

	room.server = true
	room.seats.assign([2, 1])
	room.state = Room.State.RUNNING
	room.spawn("start")
	room.changed.emit()
	var hud := scene.get_node("HUD")
	check(hud.minimap.layout == variant, "minimap layout")
	hud._process(0.0)
	check("00 / 16" in hud.feedback.text, "gate counter uses selected layout")
	room._apply(0, "lean", 1, 1, 1)
	room._apply(1, "pedal", 1000, 2, 1)
	check(room.bike.handling.lean_keys == [false, true] and room.last_side == 1, "seat mapping")
	var run_state := room.run
	var bike := room.bike
	bike.loads.fill(1.0)
	bike.position.z = -28
	check(run_state.advance(bike) == "miss", "skip protection")
	for index in variant.gate_count:
		bike.position = variant.gate(index) + Vector3.UP
		check(run_state.advance(bike).is_empty() and run_state.gate == index + 1, "gate order")
	check(run_state.checkpoint == 2, "loop checkpoints")
	check(Guide.progress(variant, 16, 14) == 0.5, "progress after loops")
	bike.position.z = -58
	bike.brakes.fill(true)
	run_state.advance(bike)
	check(run_state.wet_stop and run_state.checkpoint == 2, "wet stop before CP03")
	bike.position.z = -61
	run_state.advance(bike)
	room.spawn("reset")
	check(room.bike.position.z == -61 and run_state.gate == 16, "configured respawn")
	bike = room.bike
	bike.loads.fill(1.0)
	bike.position.z = -101
	run_state.advance(bike)
	var frame := room.snapshot()
	check(not frame.done and frame.meters == 101 and frame.cp == 4, "no hardcoded finish")
	bike.position.z = -126
	run_state.advance(bike)
	frame = room.snapshot()
	check(frame.done and frame.meters == 125 and Guide.progress(variant, 16, 125) == 1, "finish")
	var record := Room.ProgressStore.summary(frame)
	check(record.size() == 6 and record.finished and record.cp == 4 and record.gate == 16, "progress schema")
	room._reset_room()
	check(room.run != run_state and not room.run.finished and room.run.gate == 0, "new run")
	scene.free()
	quit(int(failed))
