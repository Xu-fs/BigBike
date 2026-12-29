extends Node3D

@onready var camera: Camera3D = $Camera
const Room = preload("res://session.gd")
@onready var room: Room = $Session
var yaw := 1.03
var target_phase := 0.44
var seen_strokes := 0
var distance := 3.52
var elevation := 0.19

func _ready() -> void:
	var hud := preload("res://hud.gd").new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(room)
	room.changed.connect(_on_state)
	_update_camera()
	print("BIGBIKE scene ready | ", Engine.get_version_info().string, " | ", OS.get_name(), " | ", Room.Info.BUILD, " t_ms=", Time.get_ticks_msec())
	if "--bb-test" in OS.get_cmdline_user_args():
		var driver := preload("res://test_driver.gd").new()
		add_child(driver)
		driver.start(room)
	if "--capture" in OS.get_cmdline_user_args():
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("BB_CAPTURE")
		print("capture ", get_viewport().get_texture().get_image().save_png(path))
		get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.keycode == KEY_SPACE and not event.echo:
		room.act("pedal", int(event.pressed))
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		yaw -= event.relative.x * 0.006
		elevation = clampf(elevation + event.relative.y * 0.005, 0.03, 0.91)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = maxf(2.4, distance - 0.18)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = minf(5.7, distance + 0.18)
	_update_camera()

func _update_camera() -> void:
	var target := Vector3.UP * 0.917
	camera.position = target + Vector3.BACK.rotated(Vector3.RIGHT, -elevation).rotated(Vector3.UP, yaw) * distance
	camera.look_at(target)
	camera.h_offset = -distance * 0.215

func _on_state() -> void:
	if room.strokes == 0:
		target_phase = 0.44
		$Rider.pose(target_phase)
	elif room.strokes != seen_strokes:
		var down := PI - 0.19 if room.last_side == 1 else TAU - 0.19
		var change := fposmod(down - target_phase, TAU)
		if change > TAU - 0.01:
			change = 0.0
		target_phase += change
	seen_strokes = room.strokes

func _process(delta: float) -> void:
	if not is_equal_approx($Rider.phase, target_phase):
		$Rider.pose(move_toward($Rider.phase, target_phase, 10.0 * delta))
