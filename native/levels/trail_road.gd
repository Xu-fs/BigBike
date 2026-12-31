extends StaticBody3D
## Static local mesh and wheel collider share the very same triangles.
const Segment = preload("res://levels/trail_segment.gd")
const MATERIALS := [Color("976e46"), Color("888985"), Color("655343")]
const RAIL_LAYER := 2
@export var segment: Segment
var sections: Array[Dictionary] = []
var collision_only := false
var road_mesh: MeshInstance3D
var floor_shape: CollisionShape3D
var build_us := 0

func surface(_point: Vector3) -> int:
	return segment.surface

func _ready() -> void:
	if segment == null or not segment.validate():
		push_error("Invalid trail segment")
		return
	var start := Time.get_ticks_usec()
	var end := segment.length_m()
	var ranges := [Vector2(0,end)]
	if segment.gap != Vector2.ZERO:
		ranges = [Vector2(0,segment.gap.x), Vector2(segment.gap.y,end)]
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rails: Array[Transform3D] = []
	for span: Vector2 in ranges:
		var a := segment.sample(span.x)
		sections.append(a)
		var stop := minf(end,span.y)
		while a.s < stop - 0.00001:
			var b := segment.sample(minf(stop,a.s + 1.0))
			# Refine bends and crests until offset and tangent variation are small.
			while b.s-a.s > 0.125:
				var mid := segment.sample((a.s+b.s)*0.5)
				var deviation: float = mid.center.distance_to(a.center.lerp(b.center,0.5))
				if a.forward.dot(b.forward) >= 0.998 and deviation < 0.008:
					break
				b = mid
			sections.append(b)
			var edge := segment.width * 0.5
			_quad(strip,a,b,-edge,edge,MATERIALS[segment.surface])
			for side in [-1.0,1.0]:
				var outer := edge+segment.shoulder
				if segment.shoulder > 0:
					_quad(strip,a,b,minf(side*outer,side*edge),maxf(side*outer,side*edge),Color("645843"))
				if segment.rails:
					var from: Vector3 = a.center+a.right*outer*side
					var to: Vector3 = b.center+b.right*outer*side
					var basis := Basis.looking_at(to-from,Vector3.UP)
					rails.append(Transform3D(basis.scaled_local(Vector3(0.12,0.85,from.distance_to(to)+0.025)),
						(from+to)*0.5+Vector3.UP*0.425))
			a = b
	floor_shape = CollisionShape3D.new()
	strip.generate_normals()
	strip.index()
	# Mesh.create_trimesh_shape snaps vertices. Use that identical conversion
	# for both builds, retaining the render mesh only on desktop.
	var surface_mesh := strip.commit()
	floor_shape.shape = surface_mesh.create_trimesh_shape()
	if not collision_only:
		road_mesh = MeshInstance3D.new()
		road_mesh.mesh = surface_mesh
		road_mesh.material_override = _material()
		add_child(road_mesh)
	add_child(floor_shape)
	if not rails.is_empty():
		_add_rails(rails)
	build_us = Time.get_ticks_usec()-start

static func _material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.95
	return material

static func _quad(strip: SurfaceTool, a: Dictionary, b: Dictionary, left: float, right: float, color: Color) -> void:
	var p := [a.center+a.right*left, b.center+b.right*left,
		b.center+b.right*right, a.center+a.right*right]
	for i in [0,1,2,0,2,3]:
		strip.set_color(color)
		strip.add_vertex(p[i])

func _add_rails(transforms: Array[Transform3D]) -> void:
	# Separate layer so a wheel ray can never treat the rail as rideable road.
	var body := StaticBody3D.new()
	body.collision_layer = RAIL_LAYER
	body.collision_mask = 0
	add_child(body)
	for t in transforms:
		var box := BoxShape3D.new()
		box.size = t.basis.get_scale()
		var collider := CollisionShape3D.new()
		collider.shape = box
		collider.transform = t.orthonormalized()
		body.add_child(collider)
	if collision_only:
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = BoxMesh.new()
	batch.instance_count = transforms.size()
	for i in transforms.size():
		batch.set_instance_transform(i,transforms[i])
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = batch
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ba895a")
	visual.material_override = material
	add_child(visual)

## The existing chassis uses wheel rays exclusively. Add a separate contact
## volume for rail-equipped test routes, leaving the training park untouched.
static func enable_rails(bike: RigidBody3D) -> void:
	if bike.has_node("RailContact"):
		return
	var contact := CollisionShape3D.new()
	contact.name = "RailContact"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.24
	capsule.height = 1.5
	contact.shape = capsule
	contact.rotation.x = PI/2
	contact.position.y = -0.32
	bike.add_child(contact)
	bike.collision_mask |= RAIL_LAYER
	bike.continuous_cd = true
