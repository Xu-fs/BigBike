extends Node3D

@onready var camera: Camera3D = $Camera
const Room = preload("res://session.gd")
@onready var room: Room = $Session
var yaw := 1.03
var debug_contacts := false
var trigger := 0
var keyboard := false
var riding := false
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
	if event is InputEventKey and not event.echo and event.pressed:
		if event.keycode == KEY_H:
			$HUD.hints = not $HUD.hints
		if event.keycode == KEY_F3:
			debug_contacts = not debug_contacts
	if room.state == Room.State.RUNNING:
		if event is InputEventKey and event.keycode == KEY_SPACE and not event.echo:
			keyboard = event.pressed
			room.act("pedal", 1000 if keyboard else trigger)
		elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_TRIGGER_RIGHT:
			var amount := roundi(clampf(event.axis_value,0,1)*20) * 50
			amount = amount if amount >= 100 else 0
			if amount != trigger:
				trigger = amount
				room.act("pedal", 1000 if keyboard else trigger)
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
	var target: Vector3 = $Rider.position + Vector3.UP * 0.917
	camera.position = target + Vector3.BACK.rotated(Vector3.RIGHT, -elevation).rotated(Vector3.UP, yaw) * distance
	camera.look_at(target)
	camera.h_offset = 0 if riding else -distance * 0.215

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		keyboard = false
		trigger = 0

func _on_state() -> void:
	if riding == (room.state == Room.State.RUNNING):
		return
	riding = not riding
	trigger = 0
	keyboard = false
	yaw = 0.26 if riding else 1.03
	distance = 5.35 if riding else 3.52
	elevation = 0.24 if riding else 0.19
	if not riding:
		$Rider.transform = Transform3D.IDENTITY
		$Rider.pose(0.44)
		for i in 2:
			$Trail.show_contact(i,Vector3.ZERO,false)
	_update_camera()

func _process(delta: float) -> void:
	var frame := room.sample
	if not riding or frame.is_empty():
		return
	var weight := 1.0-exp(-28*delta)
	$Rider.position = $Rider.position.lerp(frame.position,weight)
	$Rider.rotation.x = lerpf($Rider.rotation.x,frame.pitch,weight)
	$Rider.pose(lerpf($Rider.phase,frame.angle,weight))
	for i in 2:
		$Rider.wheels[i].rotation.x = -frame.spin
		$Trail.show_contact(i,frame.points[i],debug_contacts and frame.loads[i]>0)
	_update_camera()
