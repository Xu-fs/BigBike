extends "res://geometry.gd"
## Scenery only. TrailRoad is the single source of ground and rail collisions.
const Route = preload("res://levels/trail_route.gd")
const Forest = preload("res://levels/forest_bridge/forest_route.gd")
const Terrain = preload("res://levels/forest_bridge/forest_terrain.gd")
const Vegetation = preload("res://levels/forest_bridge/forest_vegetation.gd")
const Water = preload("res://levels/forest_bridge/forest_water.gdshader")
const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")
const Timber = preload("res://levels/forest_bridge/timber_gate.gd")
var barrier := Node3D.new()
var base_y := 0.0
var signal_material := StandardMaterial3D.new()
var phase := -1

const WOOD := Color("633e2d")
const GOLD := Color("ffae32")
const TEAL := Color("137076")
const CREAM := Color("fff4ce")
var _rng := RandomNumberGenerator.new()
var _batches := {}

func build(route: Route) -> void:
	_rng.seed = 501
	var terrain := Terrain.new()
	terrain.name = "Landscape"
	add_child(terrain)
	terrain.build(route)
	var plants := Vegetation.new()
	plants.name = "Vegetation"
	add_child(plants)
	plants.build(terrain)
	for i in route.segments.size():
		var seg := route.segments[i]
		_edges(seg)
		if i > 0 and seg.segment_id not in [&"creek",Forest.SHORT]:
			_checkpoint(seg.sample(Route.ENTRY), i)
	_landmarks(route)
	_waterway(route, terrain)
	_build_gate(route.find(&"gate").sample(Timber.AT).center)
	_fork_signs(route)
	_flush_batches()


func _edges(seg: Route.Segment) -> void:
	for metre in range(0,floori(seg.length_m()),6):
		if seg.segment_id in [&"creek",Forest.SHORT] and (metre < 14 or seg.length_m()-metre < 14):
			continue
		if seg.gap != Vector2.ZERO and metre > seg.gap.x-1 and metre < seg.gap.y+1:
			continue
		var f := seg.sample(metre)
		var basis := Basis.looking_at(f.forward, f.up)
		for side in [-1,1]:
			var edge: Vector3 = f.center + f.right * side * (seg.width/2 + 0.21)
			_piece(&"box", edge+f.up*0.47, Vector3(0.15,0.98,0.15), WOOD, basis)
			_piece(&"box", edge+f.up*0.93, Vector3(0.18,0.16,0.18), GOLD, basis)
			if not seg.rails:
				_piece(&"box", edge - f.right*side*0.46 + f.up*0.022, Vector3(0.10,0.012,1.85), CREAM, basis)
	if seg.segment_id in [&"creek",Forest.SHORT]:
		for n in floori(seg.length_m()*2):
			var m := n*0.5+0.25
			if seg.gap != Vector2.ZERO and m > seg.gap.x-0.45 and m < seg.gap.y+0.45:
				continue
			if seg.segment_id == Forest.SHORT and (m < Forest.LIP-22 or m > Forest.DECK+30):
				continue
			var f := seg.sample(m)
			var wet := seg.segment_id == &"creek"
			var colors := [Color("536561"),Color("626e66"),Color("465a56"),Color("6c7569")] if wet else [Color("8a6245"),Color("987150"),Color("76543d"),Color("a98058")]
			_piece(&"wet_board" if wet else &"box", f.center+f.up*0.009, Vector3(seg.width,0.018,0.47),
				colors[n%4], Basis.looking_at(f.forward,f.up))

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
				var a := Vector3(35+side*(4.6+j*0.55+i*0.275),-1.03+i*0.47,-514)
				rod(a,a+Vector3.FORWARD*6,0.27,WOOD)
				rod(a,a+Vector3.BACK*0.04,0.21,Color("dba468"))
	_camp_details(Vector3(-6,-0.3,-6))
	_camp_details(end+Vector3(6,-0.3,7))
	# Course-facing signs turn with the local tangent and stay off the riding strip.
	for id in [&"rise",&"bends",&"logs",&"summit"]:
		var segment := route.find(id)
		var f := segment.sample(15)
		var text: String = {&"rise":"林间缓坡", &"bends":"连续发卡弯", &"logs":"碎石下坡", &"summit":"山顶营地 ↑"}[id]
		_route_post(f,text,TEAL)
	var bends := route.find(&"bends")
	var last_sign := -20.0
	for m in range(12, floori(bends.length_m())-10, 2):
		var f := bends.sample(m)
		var before: Vector3 = bends.sample(m-3.0).forward
		var after: Vector3 = bends.sample(m+3.0).forward
		var turn := before.cross(after).y
		if absf(turn)>0.42 and m-last_sign>19:
			var approach := bends.sample(maxf(10,m-9))
			_route_post(approach,"左发卡弯 · 控速" if turn>0 else "右发卡弯 · 控速",GOLD)
			last_sign = m
	var creek := route.find(&"creek")
	_route_post(creek.sample(17),"湿滑 · 13 km/h",Color("2e9ca4"))
	_route_post(creek.sample(creek.length_m()-30),"前方合流",TEAL)
	var summit := route.find(&"summit")
	var start_sprint := summit.length_m()-Challenges.SPRINT_LENGTH
	var sprint := summit.sample(start_sprint)
	_route_post(sprint,"最后冲刺 · 交替踩踏",GOLD)
	var stripe_basis := Basis.looking_at(sprint.forward,sprint.up)
	for i in 2:
		_piece(&"box",sprint.center+sprint.up*0.025+sprint.forward*i*0.36,Vector3(4.96,0.018,0.19),GOLD,stripe_basis)
	for m in range(floori(start_sprint)+5,floori(summit.length_m()-6),7):
		var f := summit.sample(m)
		for side in [-1,1]:
			var origin: Vector3 = f.center + f.right*side*0.19 + f.up*0.026
			var direction := Basis.looking_at(f.forward-f.right*side*0.52,f.up)
			_piece(&"box",origin,Vector3(0.09,0.017,0.72),GOLD,direction)


func _waterway(route: Route, terrain: Terrain) -> void:
	var water := PlaneMesh.new()
	water.size = Vector2(440,46)
	var mat := ShaderMaterial.new()
	mat.shader = Water
	var river := MeshInstance3D.new()
	river.mesh = water
	river.material_override = mat
	river.position = Vector3(0,Terrain.WATER_Y,Terrain.RIVER_Z)
	river.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(river)
	# Timber piers and cross braces follow both actual decks; leave the gap empty.
	for id in [&"creek",Forest.SHORT]:
		var seg := route.find(id)
		for m in range(6,floori(seg.length_m()),6):
			if seg.gap != Vector2.ZERO and m > seg.gap.x-4 and m < seg.gap.y+4:
				continue
			var f := seg.sample(m)
			if absf(f.center.z-Terrain.RIVER_Z)>31:
				continue
			for side in [-1,1]:
				var at: Vector3 = f.center+f.right*side*1.85
				var bottom := terrain.height_at(at.x,at.z)
				var depth := maxf(0.6,at.y-bottom)
				_piece(&"box",at-Vector3.UP*depth/2,Vector3(0.44,depth,0.44),WOOD)
			_piece(&"box",f.center-Vector3.UP*0.32,Vector3(5.0,0.42,0.42),WOOD,Basis.looking_at(f.forward,f.up))
			var left: Vector3 = f.center-f.right*1.85-Vector3.UP*0.45
			var right: Vector3 = f.center+f.right*1.85-Vector3.UP*3
			rod(left,right,0.12,WOOD)
	# A side waterfall is visible from the safe bridge, outside both bike paths.
	var cliff := Vector3(-62,0,-667)
	for i in 23:
		var off := Vector3(_rng.randf_range(-8,8),_rng.randf_range(-3,4),_rng.randf_range(-4,2))
		_piece(&"rock",cliff+off,Vector3(_rng.randf_range(2,5),_rng.randf_range(3.5,6),_rng.randf_range(2.5,4.0)),Color("536364").lerp(Color("87908b"),_rng.randf()))
	var fall := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(4.6,11)
	fall.mesh = sheet
	var falling := ShaderMaterial.new()
	falling.shader = Water
	falling.set_shader_parameter("falling",true)
	fall.material_override = falling
	fall.position = Vector3(-62,1.1,-659.8)
	fall.rotation.x = -0.12
	fall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fall)
	for i in 20:
		var at := Vector3(-62+_rng.randf_range(-4,4),Terrain.WATER_Y+0.025,-660+_rng.randf_range(-1.2,2))
		_piece(&"rock",at,Vector3(_rng.randf_range(0.3,1.5),0.025,_rng.randf_range(0.3,0.9)),Color("b8d8ce"))
	for side in [-1,1]:
		for i in 58:
			var x := _rng.randf_range(-115,115)
			var z: float = Terrain.RIVER_Z+side*_rng.randf_range(21,30)
			if terrain.nearest(x,z).x < 7:
				continue
			var p := Vector3(x,terrain.height_at(x,z),z)
			var size := _rng.randf_range(0.35,2.1)
			_piece(&"rock",p,Vector3(size*1.5,size*0.9,size),Color("58676a").lerp(Color("9b9b83"),_rng.randf()))

func _route_post(f: Dictionary,title: String,tint: Color) -> void:
	var post := Node3D.new()
	add_child(post)
	post.position = f.center+f.right*4.0
	post.basis = Basis.looking_at(f.forward.slide(Vector3.UP),Vector3.UP)
	box(Vector3.UP*0.75,Vector3(0.14,1.6,0.14),WOOD,post)
	box(Vector3.UP*1.55,Vector3(2.8,0.55,0.11),Color("364d42"),post)
	box(Vector3.UP*1.87,Vector3(2.82,0.08,0.14),tint,post)
	var label := Label3D.new()
	label.text = title
	label.font_size = 65
	label.modulate = CREAM
	label.outline_size = 5
	label.position = Vector3(0,1.55,0.066)
	post.add_child(label)

func _camp_details(p: Vector3) -> void:
	# Picnic table, crates, stacked firewood and a campsite stone ring.
	var t := p+Vector3(0,-0.05,4.0)
	box(t+Vector3.UP*0.73,Vector3(2.05,0.12,0.8),Color("92704d"))
	for side in [-1,1]:
		box(t+Vector3(side*0.72,0.34,0),Vector3(0.12,0.72,0.65),WOOD)
		box(t+Vector3(0,0.42,side*0.68),Vector3(2.05,0.13,0.34),WOOD)
		box(p+Vector3(side*1.65,0.3,-2.1),Vector3(0.68,0.72,0.68),Color("8b734e"))
	var center := p+Vector3(0,0.05,7.5)
	for i in 11:
		var a := i*TAU/11
		_piece(&"rock",center+Vector3(cos(a)*0.85,0.12,sin(a)*0.85),Vector3(0.31,0.24,0.28),Color("64675c"))
	for i in 4:
		rod(center+Vector3(-0.4,0.12,i*0.19-0.3),center+Vector3(0.4,0.22,i*0.19-0.3),0.1,WOOD)

func _build_gate(p: Vector3) -> void:
	_arch(p, "运 木 场", WOOD)
	add_child(barrier)
	box(Vector3.ZERO,Vector3(6.05,0.45,0.25),WOOD,barrier)
	for i in 9:
		box(Vector3((i-4)*0.67,0,0.14),Vector3(0.32,0.43,0.05),GOLD,barrier).rotation.z = -0.32
	signal_material.emission_enabled = true
	for side in [-1,1]:
		var light := oval(p+Vector3(side*3.15,2.2,0.3),Vector3(0.66,0.66,0.32),CREAM)
		light.material_override = signal_material
	base_y = p.y
	barrier.position = p
	set_phase(0)
	for i in range(-2,3):
		box(p+Vector3(i,0.025,3),Vector3(0.72,0.026,0.16),GOLD)

func set_phase(tick: int) -> void:
	if phase == tick:
		return
	phase = tick
	barrier.position.y = base_y + 0.82 + 2.55 * Timber.clearance(tick)
	var color := Color("39ed83") if tick < Timber.WARN else (GOLD if tick < Timber.LOWER or tick >= Timber.RAISE else Color("ff3927"))
	signal_material.albedo_color = color
	signal_material.emission = color

func _fork_signs(route: Route) -> void:
	for fast in [false,true]:
		var seg := route.find(Forest.SHORT if fast else &"creek")
		var tint := GOLD if fast else TEAL
		var p := Vector3(39.55,-0.5,-557) if fast else Vector3(30.3,-0.5,-551)
		box(p+Vector3.DOWN*0.6,Vector3(0.18,2.6,0.18),WOOD)
		box(p+Vector3.UP*0.77,Vector3(3.65,1.0,0.14),WOOD)
		box(p+Vector3.UP*1.31,Vector3(3.65,0.12,0.16),tint)
		_sign(p+Vector3(0,0.77,0.10),"05  断桥 ↑" if fast else "05  缓坡 ↖",106)
		for n in range(3,19,3):
			var mark := seg.sample(n)
			var t := Basis.looking_at(mark.forward,mark.up)
			_piece(&"box",mark.center+mark.up*0.03,Vector3(0.22,0.018,1.8),tint,t)
	var jump := route.find(Forest.SHORT)
	for at in [Forest.LIP-9,Forest.LIP-1.4,Forest.LIP-0.15,Forest.DECK+0.18]:
		var f := jump.sample(at)
		_piece(&"box",f.center+f.up*0.035,Vector3(4.96,0.035,0.22),GOLD,Basis.looking_at(f.forward,f.up))
	for x in [31.8,38.2]:
		box(Vector3(x,0.35,-613),Vector3(0.14,1.8,0.14),WOOD)
		box(Vector3(x,1.3,-613),Vector3(2.8,0.74,0.12),WOOD)
		_sign(Vector3(x,1.3,-612.92),"27 km/h",84)
	# The deck itself is occluded by the lip from the default chase camera.
	# Tall, inward-facing chevrons distinguish it from the gold take-off posts.
	var lip: Vector3 = jump.sample(Forest.LIP).center
	var deck: Vector3 = jump.sample(Forest.DECK).center
	for side in [-1,1]:
		_piece(&"box",lip+Vector3(side*2.62,0.53,0),Vector3(0.16,1.2,0.16),WOOD)
		_piece(&"box",lip+Vector3(side*2.62,1.14,0),Vector3(0.25,0.25,0.25),GOLD)
		var post := deck + Vector3(side*2.58,0,0)
		_piece(&"box",post+Vector3.UP*1.21,Vector3(0.14,2.5,0.14),WOOD)
		var sign := post + Vector3.UP*2.46
		_piece(&"box",sign,Vector3(0.9,1.3,0.1),CREAM)
		_piece(&"box",sign+Vector3.BACK*0.06,Vector3(0.8,1.2,0.04),TEAL)
		for half in [-1,1]:
			_piece(&"box", sign+Vector3(0,half*0.18,0.10), Vector3(0.16,0.60,0.04),
				CREAM, Basis(Vector3.BACK,-side*half*0.79))

func _cabin(p: Vector3) -> void:
	box(p+Vector3.UP*1.4,Vector3(5,3,3.6),Color("70523b"))
	for i in 11:
		var y := 0.13+i*0.255
		for side in [-1,1]:
			box(p+Vector3(0,y,side*1.81),Vector3(5.05,0.227,0.07),Color("8c6949").lerp(Color("ac8256"),float(i%3)/3))
			box(p+Vector3(side*2.51,y,0),Vector3(0.07,0.227,3.6),Color("927151"))
	# Close both gables with stepped horizontal timber courses beneath the roof.
	for side in [-1,1]:
		for i in 6:
			var y := 2.96+i*0.18
			var width := maxf(0.25, (4.0-y)*4.35)
			box(p+Vector3(0,y,side*1.8),Vector3(width,0.20,0.12),Color("856343"))
	for side in [-1,1]:
		var roof := box(p+Vector3(1.37*side,3.45,0),Vector3(3.18,0.2,4.1),Color("364b47"))
		roof.rotation.z = -side*0.43
		for j in 7:
			box(Vector3(0,0.12,(j-3)*0.57),Vector3(3.2,0.035,0.05),Color("222f31"),roof)
		box(p+Vector3(side*1.52,1.55,1.87),Vector3(1.12,1.12,0.12),WOOD)
		box(p+Vector3(side*1.52,1.55,1.95),Vector3(0.91,0.91,0.03),Color("a7b7a2"))
		box(p+Vector3(side*1.52,1.55,1.98),Vector3(0.08,1.02,0.04),WOOD)
		box(p+Vector3(side*1.52,1.55,1.98),Vector3(1.02,0.08,0.04),WOOD)
	box(p+Vector3(0,1.05,1.87),Vector3(1.08,2.1,0.12),WOOD)
	box(p+Vector3(0,0.14,2.12),Vector3(2.5,0.28,0.8),Color("847158"))
	box(p+Vector3(1.15,3.85,-0.7),Vector3(0.58,1.7,0.57),Color("75736b"))
	box(p+Vector3(1.15,4.73,-0.7),Vector3(0.77,0.14,0.75),Color("464743"))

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
	var meshes := {&"box": BoxMesh.new(), &"wet_board": BoxMesh.new(), &"cone": cone, &"rock": rock}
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
			if kind == &"wet_board":
				mat.roughness = 0.26
				mat.metallic = 0.05
			node.material_override = mat
			add_child(node)
	_batches.clear()
