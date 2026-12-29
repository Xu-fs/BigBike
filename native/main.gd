extends Node3D

@onready var camera: Camera3D = $Camera
var yaw := 0.95
var distance := 3.52
var elevation := 0.19

func _ready() -> void:
	_update_camera()
	print("BIGBIKE scene ready | ", Engine.get_version_info().string, " | ", OS.get_name())
	if "--capture" in OS.get_cmdline_user_args():
		await get_tree().create_timer(1.0).timeout
		await RenderingServer.frame_post_draw
		var path := OS.get_environment("BB_CAPTURE")
		print("capture ", get_viewport().get_texture().get_image().save_png(path))
		get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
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
