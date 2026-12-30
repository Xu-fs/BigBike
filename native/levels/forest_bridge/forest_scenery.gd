extends "res://geometry.gd"
## Scenery only. TrailRoad is the single source of ground and rail collisions.
const Route = preload("res://levels/trail_route.gd")
const WOOD := Color("633e2d")
const GOLD := Color("ffae32")
const TEAL := Color("137076")
const CREAM := Color("fff4ce")
var _rng := RandomNumberGenerator.new()
var _batches := {}

func build(route: Route) -> void:
	_rng.seed = 501
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var previous: Array[Vector3] = []
	for i in route.segments.size():
		var seg := route.segments[i]
		var steps := ceili(seg.length_m() / 3.0)
		for n in range(steps + 1):
			if i > 0 and n == 0:
				continue
			var frame := seg.sample(seg.length_m() * n / steps)
			var row := _land(ground, frame.center, previous)
			previous = row
		_edges(seg)
		if i > 0:
			_checkpoint(seg.sample(Route.ENTRY), i)
	var last: Vector3 = route.segments.back().sample(route.segments.back().length_m()).center
	for n in range(1, 15):
		previous = _land(ground, last + Vector3.FORWARD * (n * 3.0), previous)
	_flush_ground(ground)
	_landmarks(route)
	_flush_batches()

# Fixed X offsets keep the outer slopes from folding over in tight bends.
func _land(mesh: SurfaceTool, p: Vector3, prev: Array[Vector3]) -> Array[Vector3]:
	var row: Array[Vector3] = []
	var bank := smoothstep(12.0, 27.0, absf(p.z + 639.0))
	for dx: float in [-94,-46,-21,-10,-5,0,5,10,21,46,94]:
		var d := absf(dx)
		var h := -0.24 + maxf(0, d - 7.0) * (0.19 + 0.12 * sin(p.z * 0.05 + signf(dx)))
		h += _rng.randf_range(-0.09,0.09) * maxf(0,d-6)
		var v := p + Vector3(dx,lerpf(-6.4,h,bank),0)
		row.append(v)
		var j := row.size()-1
		if j > 0 and not prev.is_empty():
			var grass := Color("53723d").lerp(Color("94ad52"), _rng.randf_range(0,0.55))
			if d > 24:
				grass = Color("47705a")
			elif bank < 0.88:
				grass = Color("697777")
			for point in [prev[j-1],row[j-1],v,prev[j-1],v,prev[j]]:
				mesh.set_color(grass)
				mesh.add_vertex(point)
		if d >= 10 and d < 50 and bank > 0.97 and _rng.randf() < 0.52:
			_pine(v + Vector3(_rng.randf_range(-1.8,1.8),-0.5,0), _rng.randf_range(5.0,12.5))
	return row

func _flush_ground(ground: SurfaceTool) -> void:
	ground.generate_normals()
	var land := MeshInstance3D.new()
	land.mesh = ground.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	land.material_override = mat
	add_child(land)

func _pine(base: Vector3, h: float) -> void:
	_piece(&"box", base + Vector3.UP*h*0.23, Vector3(0.31,h*0.56,0.31), WOOD)
	for layer in 3:
		var r := h * (0.22 - layer*0.039)
		_piece(&"cone", base + Vector3.UP*h*(0.42+layer*0.18), Vector3(r,h*0.49,r),
			[Color("164b40"),Color("21634a"),Color("398358")][layer])

func _edges(seg: Route.Segment) -> void:
	for metre in range(0,floori(seg.length_m()),6):
		var f := seg.sample(metre)
		var basis := Basis.looking_at(f.forward, f.up)
		for side in [-1,1]:
			var edge: Vector3 = f.center + f.right * side * (seg.width/2 + 0.21)
			_piece(&"box", edge+f.up*0.47, Vector3(0.15,0.98,0.15), WOOD, basis)
			_piece(&"box", edge+f.up*0.93, Vector3(0.18,0.16,0.18), GOLD, basis)
			if not seg.rails:
				_piece(&"box", edge - f.right*side*0.46 + f.up*0.022, Vector3(0.10,0.012,1.85), CREAM, basis)
	if seg.segment_id == &"creek":
		for n in floori(seg.length_m()*2):
			var f := seg.sample(n*0.5+0.25)
			_piece(&"box", f.center+f.up*0.009, Vector3(seg.width,0.018,0.47),
				Color("915c40") if n%3 else Color("a6734d"), Basis.looking_at(f.forward,f.up))

func _checkpoint(f: Dictionary, index: int) -> void:
	for side in [-1,1]:
		var p: Vector3 = f.center + f.right*side*3.1
		box(p+Vector3.UP*1.6,Vector3(0.14,3.7,0.14),WOOD)
		box(p+Vector3.UP*2.45,Vector3(0.88,1.32,0.09),TEAL)
		box(p+Vector3.UP*3.15,Vector3(0.88,0.12,0.10),GOLD)
		_sign(p+Vector3(0,2.45,0.06),"%02d" % index,104)

func _landmarks(route: Route) -> void:
	var start: Vector3 = route.find(&"camp").sample(28).center
	var end: Vector3 = route.find(&"summit").sample(route.find(&"summit").length_m()-Route.FINISH_MARGIN).center
	_arch(start, "林 间 桥", TEAL)
	_arch(Vector3(35,-0.5,-522), "运 木 场", WOOD)
	_arch(end, "山 顶 营 地", TEAL)
	for i in 20:
		for k in 2:
			box(end+Vector3((i-9.5)*0.25,0.021,k*0.25),Vector3(0.25,0.02,0.25),
				CREAM if (i+k)%2 else Color("192329"))
	_cabin(Vector3(-6,-0.3,-6))
	_cabin(end+Vector3(6,-0.3,7))
	for side in [-1,1]:
		for i in 3:
			for j in range(4-i):
				var a := Vector3(35+side*(4.6+j*0.55+i*0.275),-0.48+i*0.47,-514)
				rod(a,a+Vector3.FORWARD*6,0.27,WOOD)
				rod(a,a+Vector3.BACK*0.04,0.21,Color("dba468"))
	box(Vector3(18,-4,-639),Vector3(185,0.1,52),Color("289aab"))
	for side in [-1,1]:
		for i in 65:
			var x := _rng.randf_range(-46,82)
			if absf(x-18) < 4:
				continue
			var p := Vector3(x,-4.45,-639 + side*_rng.randf_range(10,19))
			var scale_factor := _rng.randf_range(0.7,2.4)
			_piece(&"rock",p,Vector3(1.25,0.9,1.05)*scale_factor,Color("586774"))
		for i in 18:
			var p := Vector3(_rng.randf_range(-57,85),-3,-639 + side*_rng.randf_range(25,32))
			if absf(p.x-18) > 11:
				_pine(p, _rng.randf_range(7,14))
	for i in 76:
		_piece(&"box",Vector3(_rng.randf_range(-38,76),-3.93,_rng.randf_range(-657,-621)),
			Vector3(_rng.randf_range(0.5,3.2),0.02,0.12),Color("82d4d0"))
	for z in range(-660,-616,8):
		for side in [-1,1]:
			box(Vector3(18+side*2,-2.8,z),Vector3(0.42,4.55,0.48),WOOD)
	for i in 32:
		var peak := Vector3(60*sin(i*2.4),-2,-910+24*cos(i*1.4))
		_piece(&"cone",peak,Vector3(20,46+17*cos(i),24),Color("567687"))

func _cabin(p: Vector3) -> void:
	box(p+Vector3.UP*1.4,Vector3(5,3,3.6),Color("975235"))
	for side in [-1,1]:
		box(p+Vector3(1.37*side,3.45,0),Vector3(3.18,0.2,4.1),Color("32434b")).rotation.z = -side*0.43
		box(p+Vector3(side*1.52,1.55,1.83),Vector3(0.93,0.97,0.1),Color("ffd378"))
	box(p+Vector3(0,1.05,1.83),Vector3(1.08,2.1,0.12),WOOD)

func _arch(p: Vector3, title: String, color: Color) -> void:
	for side in [-1,1]:
		box(p+Vector3(side*3.2,1.94,0),Vector3(0.36,4.9,0.37),WOOD)
		rod(p+Vector3(side*3.2,2.8,0),p+Vector3(side*1.9,4,0),0.13,WOOD)
	box(p+Vector3.UP*4.2,Vector3(7.4,0.94,0.36),color)
	box(p+Vector3.UP*4.74,Vector3(7.7,0.14,0.58),GOLD)
	_sign(p+Vector3(0,4.2,0.2),title,136)

func _sign(p: Vector3, text: String, size: int) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.modulate = CREAM
	label.outline_size = 5
	label.position = p
	add_child(label)

# One instanced batch per primitive type and tint, no node per tree or plank.
func _piece(kind: StringName, p: Vector3, size: Vector3, tint: Color, basis := Basis.IDENTITY) -> void:
	if not _batches.has(kind):
		_batches[kind] = {}
	if not _batches[kind].has(tint):
		_batches[kind][tint] = []
	_batches[kind][tint].append(Transform3D(basis.scaled_local(size),p))

func _flush_batches() -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0
	cone.bottom_radius = 1
	cone.height = 1
	cone.radial_segments = 7
	cone.rings = 0
	var rock := SphereMesh.new()
	rock.radius = 1
	rock.height = 2
	rock.radial_segments = 6
	rock.rings = 3
	var meshes := {&"box": BoxMesh.new(), &"cone": cone, &"rock": rock}
	for kind in _batches:
		for tint in _batches[kind]:
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = meshes[kind]
			var instances: Array = _batches[kind][tint]
			batch.instance_count = instances.size()
			for i in instances.size():
				batch.set_instance_transform(i,instances[i])
			var node := MultiMeshInstance3D.new()
			node.multimesh = batch
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			node.material_override = mat
			add_child(node)
	_batches.clear()
