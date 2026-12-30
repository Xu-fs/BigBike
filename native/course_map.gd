extends Control

const Layout = preload("res://levels/park_layout.gd")
var layout: Layout
const CYAN := Color("43dfed")
const GOLD := Color("ffbf4d")
var frame := {}
var paths := {}
var origin := Vector2.ZERO
var fit := 1.0
var preview := false

func set_route(route: Resource) -> void:
	paths.clear()
	var bounds := Rect2()
	var first := true
	for segment in route.segments:
		var line := PackedVector2Array()
		for p in segment.curve.get_baked_points():
			var point := Vector2(-p.z,p.x) if preview else Vector2(p.x,p.z)
			if first:
				bounds.position = point
				first = false
			bounds = bounds.expand(point)
			line.append(point)
		paths[segment.segment_id] = line
	origin = bounds.get_center()
	fit = minf(210/maxf(0.01,bounds.size.x),124/maxf(0.01,bounds.size.y))
	for id in paths:
		var points: PackedVector2Array = paths[id]
		for i in points.size():
			points[i] = Vector2(122,79)+(points[i]-origin)*fit
		paths[id] = points

func map_scale() -> float:
	# Keep at least 14 pixels around either loop for the gate and rider markers.
	return minf(4.65, 54.0 / maxf(layout.radii.x, layout.radii.y))

func project(p: Vector3) -> Vector2:
	if not paths.is_empty():
		return Vector2(122,79)+(Vector2(p.x,p.z)-origin)*fit
	return Vector2(122,79) + Vector2(p.x,p.z+layout.crossing)*map_scale()

func _draw() -> void:
	if frame.is_empty() and not preview:
		return
	draw_rect(Rect2(0,0,244,158), Color("081c23df"))
	if not paths.is_empty():
		for id in paths:
			var active: bool = preview or id == frame.trail.segment or id == frame.trail.exit
			var visited: bool = not preview and id in frame.trail.path
			var tint := GOLD if preview and id == &"jump" else CYAN if active else Color("549a8d") if visited else Color("66818a")
			if paths[id].size() > 1:
				draw_polyline(paths[id], tint, 4, true)
				if preview and id == &"camp":
					draw_circle(paths[id][0],4,Color("9df6d0"))
				elif preview and id == &"summit":
					draw_circle(paths[id][-1],4,GOLD)
				else:
					draw_circle(paths[id][0], 2.5, Color("e7f7ef"))
		if not preview:
			draw_circle(project(frame.trail.marker),5,GOLD)
	else:
		draw_line(Vector2(122,146),Vector2(122,12),Color("739091"),4)
		for i in 2:
			var r: float = layout.radii[i]
			var center := project(Vector3((2*i-1)*r,0,-layout.crossing))
			var tint := CYAN if i == 0 else GOLD
			draw_arc(center,r*map_scale(),0,TAU,64,tint.darkened(0.45),5,true)
			for phase in [PI/2, 3*PI/2]:
				var pos := project(layout.arc(i,phase))
				var forward := Vector2((2*i-1)*sin(phase),-cos(phase))
				draw_polyline(PackedVector2Array([pos-forward.rotated(0.65)*7, pos, pos-forward.rotated(-0.65)*7]),tint,2,true)
			for j in layout.gates_per_loop:
				var k := i*layout.gates_per_loop+j
				draw_circle(project(layout.gate(k)),2.6,tint if preview or frame.gate>k else Color("638182"))
		if not preview and frame.gate < layout.gate_count:
			var goal := project(layout.gate(frame.gate))
			draw_circle(goal,8,Color.WHITE,false,2,true)
			draw_circle(goal,4,Color("ff6421"))
	if preview:
		return
	var pos := project(frame.position).clamp(Vector2(11,11), Vector2(233,147))
	var arrow := Vector2.UP.rotated(-frame.heading)
	var verts := PackedVector2Array([pos+arrow*11,pos-arrow.rotated(0.67)*8,pos-arrow.rotated(-0.67)*8])
	draw_colored_polygon(verts,Color.WHITE)
