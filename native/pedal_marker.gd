extends Control
## The ring follows the interpolated pedal on this machine, including camera orbit.
var caption := Label.new()
var tint := Color.WHITE
var direction := 1
var anchor := Vector2.ZERO

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override("font_size", 17)
	add_child(caption)
	modulate.a = 0.0

func update_marker(camera: Camera3D, pedal: Node3D, leg: int, color: Color, message: String, dt: float) -> void:
	if message.is_empty() and modulate.a == 0:
		visible = false
		return
	if camera.is_position_behind(pedal.global_position):
		hide()
		return
	position = camera.unproject_position(pedal.global_position)
	visible = position.y > 50 and position.y < 560 and position.x > 15 and position.x < 1265
	if not message.is_empty():
		var text := ("我 · 左脚    " if leg == 0 else "我 · 右脚    ") + message
		if text != caption.text or color != tint:
			tint = color
			caption.text = text
			caption.reset_size()
			caption.add_theme_color_override("font_color", tint)
		direction = -1 if leg == 0 else 1
		if position.x < 300 or position.x > 980:
			direction = 1 if position.x < 300 else -1
		anchor = Vector2(78 * direction,-38)
		caption.position = anchor + Vector2(12 if direction == 1 else -12-caption.size.x,-caption.size.y/2)
		queue_redraw()
	modulate.a = move_toward(modulate.a, float(not message.is_empty()), dt * (4 if message.is_empty() else 10))

func _draw() -> void:
	if caption.text.is_empty():
		return
	var box := Rect2(caption.position, caption.size).grow_individual(12,7,12,7)
	var ink := Color("081c23f5")
	draw_rect(box, ink)
	draw_rect(Rect2(box.position, Vector2(3,box.size.y)), tint)
	var start := anchor.normalized()*16
	draw_line(start,anchor,ink,5,true)
	draw_line(start,anchor,tint,2,true)
	draw_arc(Vector2.ZERO,16,0,TAU,36,ink,6,true)
	draw_arc(Vector2.ZERO,16,0,TAU,36,tint,3,true)
