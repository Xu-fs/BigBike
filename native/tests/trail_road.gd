extends SceneTree
const Road = preload("res://levels/trail_road.gd")
const Bike = preload("res://physics/bike.gd")
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", label)

func _initialize() -> void:
	run.call_deferred()

func leg(id: String, points: Array, mode: int, rails: bool, gap := Vector2.ZERO) -> Road:
	var road := Road.new()
	var segment := Road.Segment.new()
	segment.segment_id = id
	segment.surface = mode
	segment.rails = rails
	segment.gap = gap
	segment.curve = Curve3D.new()
	for node: Array in points:
		segment.curve.add_point(node[0], -node[1], node[1])
	road.segment = segment
	root.add_child(road)
	return road

func ray(a: Vector3, b: Vector3, layer: int) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,layer))

func run() -> void:
	var entry := leg("entry",[[Vector3(0,0,6),Vector3(0,0,-4)],
		[Vector3(0,0,-12),Vector3(0,0,-4)]],0,true)
	var crest := leg("crest",[[Vector3(0,0,-12),Vector3(0,0,-5)],
		[Vector3(1,0.36,-23),Vector3(0,0,-4)],[Vector3(0,0,-35),Vector3(0,0,-4)]],1,true)
	var lip := leg("lip",[[Vector3(0,0,-35),Vector3(0,0,-3)],
		[Vector3(0,0,-47),Vector3(0,0,-3)]],2,false,Vector2(4,7))
	var bend := leg("bend",[[Vector3(20,0,0),Vector3(0,0,-3.31)],
		[Vector3(26,-1,-6),Vector3(3.31,0,0)]],0,false)
	await physics_frame
	await physics_frame
	for road in [entry, crest, lip, bend]:
		var draw: PackedVector3Array = road.road_mesh.mesh.get_faces()
		var collision: PackedVector3Array = road.floor_shape.shape.get_faces()
		check(draw == collision and not draw.is_empty(), "same triangles")
		print("ROAD ",road.segment.segment_id," sections=",road.sections.size()," triangles=",draw.size()/3," build_us=",road.build_us)
	var forest := preload("res://levels/forest_bridge/forest_route.gd").build()
	for segment in forest.segments:
		var desktop := Road.new()
		var server := Road.new()
		server.collision_only = true
		for road in [desktop,server]:
			road.segment = segment
			root.add_child(road)
		check(server.road_mesh == null and server.find_children("*","VisualInstance3D",true,false).is_empty(),"no visuals")
		var faces: PackedVector3Array = server.floor_shape.shape.get_faces()
		var original: PackedVector3Array = desktop.floor_shape.shape.get_faces()
		if faces != original:
			print("FACES ",faces.size()," ", original.size()," ",faces.slice(0,3)," ",original.slice(0,3))
		check(faces == original,"server triangles")
		var a := desktop.find_children("*","CollisionShape3D",true,false)
		var b := server.find_children("*","CollisionShape3D",true,false)
		check(a.size() == b.size(),"rail count")
		for i in range(1,mini(a.size(),b.size())):
			check(a[i].transform == b[i].transform and a[i].shape.size == b[i].shape.size,"rail dimensions")
		desktop.free()
		server.free()
	var peak_error := 0.0
	for i in 101:
		var f := crest.segment.sample(crest.segment.length_m()*(0.002+0.996*i/100.0))
		var hit := ray(f.center+Vector3.UP, f.center+Vector3.DOWN,1)
		check(not hit.is_empty(), "crest contact")
		if hit:
			peak_error = maxf(peak_error,absf(hit.position.y-f.center.y))
	check(peak_error < 0.01, "crest chord deviation")
	print("ROAD peak_height_error_m=",peak_error)
	check(bend.sections.size() > ceili(bend.segment.length_m())+1, "bend refinement")
	for side in [-1,1]:
		var p := Vector3(0,0.5,-8)
		var q: Vector3 = p + Vector3.RIGHT*side*4
		var inner := ray(p,q,2)
		var outer := ray(q,p,2)
		check(inner and outer and side*inner.normal.x < -0.99 and side*outer.normal.x > 0.99, "two rail faces")
	check(ray(Vector3(0,1,-40),Vector3(0,-1,-40),1).is_empty(), "gap is open")
	check(ray(Vector3(0,1,-43),Vector3(0,-1,-43),1).collider.surface(Vector3.ZERO) == 2, "wet landing")
	for speed in [4.0, 10.0]:
		await coast(speed)
	await rail_contact()
	await gap_traction()
	print("trail road checks finished")
	quit(int(failed))

func coast(speed: float) -> void:
	var bike := Bike.new()
	root.add_child(bike)
	Road.enable_rails(bike)
	bike.place(0,speed,0,true)
	var last := speed
	var step := 0.0
	var air := 0
	var min_clearance := INF
	var surfaces := {}
	for tick in 1200:
		await physics_frame
		if bike.frames == 0:
			continue
		step = maxf(step,absf(last-bike.linear_velocity.length()))
		last = bike.linear_velocity.length()
		air += int(bike.loads.max() == 0)
		for i in 2:
			if bike.loads[i] > 0:
				surfaces[bike.surfaces[i]] = true
				min_clearance = minf(min_clearance,bike.position.y-bike.points[i].y)
		if bike.position.z < -37:
			break
	print("ROAD speed=",speed," z=",bike.position.z," peak_dv=",step," air=",air," clearance=",min_clearance," surfaces=",surfaces)
	check(bike.position.z < -37 and surfaces.size()==3, "all surfaces")
	check(air == 0 and step < 0.15 and min_clearance > 0.65, "seam and crest")
	bike.free()
	await physics_frame

func rail_contact() -> void:
	var bike := Bike.new()
	root.add_child(bike)
	Road.enable_rails(bike)
	bike.place(0,2,0,true)
	bike.position.x = 1.98
	bike.linear_velocity.x = 3
	var peak := 0.0
	for tick in 30:
		await physics_frame
		peak = maxf(peak,bike.position.x)
	check(peak < 2.2 and peak > 2, "chassis rail collision")
	print("ROAD max_lateral_m=",peak)
	bike.free()

func gap_traction() -> void:
	var bike := Bike.new()
	root.add_child(bike)
	bike.place(40.5,0,0,true)
	bike.crank.input(0,1,1.0)
	for tick in 12:
		await physics_frame
	check(bike.loads.max() == 0 and absf(bike.linear_velocity.z) < 0.001, "no drive across gap")
	bike.free()
