extends Node3D

# Metric primitives shared by the rig and the test course.
var materials: Dictionary = {}

func shape(mesh: Mesh, pos: Vector3, tint: Color, parent: Node3D = self) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	if not materials.has(tint):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = 0.72
		materials[tint] = mat
	node.material_override = materials[tint]
	parent.add_child(node)
	node.position = pos
	return node

func box(pos: Vector3, size: Vector3, tint: Color, parent: Node3D = self) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return shape(mesh, pos, tint, parent)

func rod(a: Vector3, b: Vector3, radius: float, tint: Color, parent: Node3D = self) -> Node3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.radial_segments = 10
	mesh.rings = 1
	mesh.height = a.distance_to(b)
	var node := shape(mesh, (a + b) / 2, tint, parent)
	node.quaternion = Quaternion(Vector3.UP, a.direction_to(b))
	return node

func oval(pos: Vector3, size: Vector3, tint: Color, parent: Node3D = self) -> Node3D:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 16
	mesh.rings = 9
	var node := shape(mesh, pos, tint, parent)
	node.scale = size
	return node
