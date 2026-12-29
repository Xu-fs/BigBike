extends Control

const Park = preload("res://physics/park.gd")
const CYAN := Color("43dfed")
const GOLD := Color("ffbf4d")
var frame := {}

func project(p: Vector3) -> Vector2:
	return Vector2(132,81) + Vector2(p.x,p.z+Park.CROSS)*4.65

func _draw() -> void:
	if frame.is_empty():
		return
	draw_rect(Rect2(0,0,244,158), Color("081c23df"))
	draw_line(Vector2(132,140),Vector2(132,12),Color("739091"),4)
	for i in 2:
		var r: float = Park.RADII[i]
		var center := project(Vector3((2*i-1)*r,0,-Park.CROSS))
		var tint := CYAN if i == 0 else GOLD
		draw_arc(center,r*4.65,0,TAU,64,tint.darkened(0.45),5,true)
		for j in Park.COUNT:
			var k := i*Park.COUNT+j
			draw_circle(project(Park.gate(k)),2.6,tint if frame.gate>k else Color("638182"))
	if frame.gate<24:
		var goal := project(Park.gate(frame.gate))
		draw_circle(goal,8,Color.WHITE,false,2,true)
		draw_circle(goal,4,Color("ff6421"))
	var pos := project(frame.position)
	var arrow := Vector2.UP.rotated(-frame.heading)
	var verts := PackedVector2Array([pos+arrow*11,pos-arrow.rotated(0.67)*8,pos-arrow.rotated(-0.67)*8])
	draw_colored_polygon(verts,Color.WHITE)
