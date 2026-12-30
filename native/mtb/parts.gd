extends RefCounted
## Build one indexed mesh per rigid part, sharing a surface across all colours
## of the same finish. No geometry is rebuilt during riding.
enum { SATIN, METAL, RUBBER, CARBON, VISOR }
const BLACK := Color("131b28")
const SLATE := Color("334354")
const PAINT := Color("ff5021")
const FIRE := Color("ff9d27")
const ICE := Color("e5f2f3")
const GOLD := Color("efa739")
const STEEL := Color("b5c6d4")
const TEAM := [Color("10d6eb"), Color("ffb424")]
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

class Batch:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()

	func append(data: Array, t: Transform3D, color: Color) -> void:
		var start := vertices.size()
		vertices.append_array(t * data[Mesh.ARRAY_VERTEX])
		var normal_matrix := t.basis.inverse().transposed()
		var linear := color.srgb_to_linear()
		for n: Vector3 in data[Mesh.ARRAY_NORMAL]:
			normals.append((normal_matrix * n).normalized())
			colors.append(linear)
		uv.append_array(data[Mesh.ARRAY_TEX_UV])
		for index: int in data[Mesh.ARRAY_INDEX]:
			indices.append(start + index)

	func arrays() -> Array:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = uv
		data[Mesh.ARRAY_INDEX] = indices
		return data

var finishes: Array[StandardMaterial3D] = []
var batches := {}
var cube := BoxMesh.new().get_mesh_arrays()
var sphere: Array

func _init() -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 16
	ball.rings = 9
	sphere = ball.get_mesh_arrays()
	for i in 5:
		var mat := StandardMaterial3D.new()
		mat.resource_name = ["Satin", "Alloy", "Rubber", "Carbon twill", "Mirror lens"][i]
		mat.vertex_color_use_as_albedo = true
		mat.metallic = [0.05, 0.78, 0.0, 0.32, 0.55][i]
		mat.roughness = [0.54, 0.27, 0.91, 0.32, 0.13][i]
		if i == CARBON:
			var image := Image.create(128,128,false,Image.FORMAT_RGB8)
			for v in 128:
				for u in 128:
					var strand := u if ((u >> 3) + (v >> 3)) % 4 < 2 else v
					var shade := 0.56 + 0.39*sin(PI*(strand%8+0.5)/8.0)
					image.set_pixel(u,v, Color(shade,shade,shade))
			image.generate_mipmaps()
			mat.albedo_texture = ImageTexture.create_from_image(image)
			mat.uv1_scale = Vector3(3,12,1)
		finishes.append(mat)

func part(parent: Node3D, label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var mesh := ArrayMesh.new()
	for i: int in batches:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, batches[i].arrays())
		mesh.surface_set_material(mesh.get_surface_count()-1, finishes[i])
	batches.clear()
	node.mesh = mesh
	parent.add_child(node)
	return node

func _add(data: Array, pos: Vector3, basis: Basis, color: Color, finish: int) -> void:
	if not batches.has(finish):
		batches[finish] = Batch.new()
	batches[finish].append(data, Transform3D(basis,pos),color)

func box(p: Vector3, size: Vector3, color: Color, finish := SATIN, b := Basis.IDENTITY) -> void:
	_add(cube,p,b.scaled_local(size),color,finish)

func oval(p: Vector3, size: Vector3, color: Color, finish := SATIN, b := Basis.IDENTITY) -> void:
	_add(sphere,p,b.scaled_local(size),color,finish)

func tube(a: Vector3, b: Vector3, radius: float, color: Color, finish := SATIN,
		end := -1.0, sides := 10) -> void:
	var mesh := CylinderMesh.new()
	mesh.radial_segments = sides
	mesh.rings = 0
	mesh.height = a.distance_to(b)
	mesh.bottom_radius = radius
	mesh.top_radius = radius if end < 0 else end
	_add(mesh.get_mesh_arrays(),(a+b)*0.5,Basis(Quaternion(Y,a.direction_to(b))),color,finish)

func cable(a: Vector3, b: Vector3, c: Vector3, d: Vector3, radius: float, color: Color) -> void:
	var prev := a
	for k in range(1,13):
		var point := a.bezier_interpolate(b,c,d,k/12.0)
		tube(prev,point,radius,color,RUBBER,-1,6)
		prev = point

func ring(p: Vector3, radius: float, thickness: float, width: float, color: Color, finish: int) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius-thickness*0.5
	mesh.outer_radius = radius+thickness*0.5
	mesh.rings = 64 if radius > 0.2 else 36
	mesh.ring_segments = 12 if thickness > 0.03 else 6
	_add(mesh.get_mesh_arrays(),p,Basis(Z,PI/2).scaled_local(Vector3(1,width/thickness,1)),color,finish)

## Elliptical sections ordered from bottom to top. Each row is height,
## half-width, half-depth and longitudinal offset, in the local part frame.
func loft(rows: Array, color: Color, finish := SATIN) -> void:
	const N := 20
	var batch := Batch.new()
	for i in rows.size():
		var row: Vector4 = rows[i]
		var slope: Vector4 = rows[mini(i+1,rows.size()-1)] - rows[maxi(i-1,0)]
		for j in N+1:
			var a := j*TAU/N
			var c := cos(a)
			var s := sin(a)
			batch.vertices.append(Vector3(row.y*c,row.x,row.z*s+row.w))
			var tangent := Vector3(-row.y*s,0,row.z*c)
			var along := Vector3(slope.y*c,slope.x,slope.z*s+slope.w)
			batch.normals.append(along.cross(tangent).normalized())
			batch.uv.append(Vector2(float(j)/N,float(i)/(rows.size()-1)))
			if i > 0 and j > 0:
				var k := i*(N+1)+j
				batch.indices.append_array([k-N-2,k-N-1,k,k-N-2,k,k-1])
	# Separate caps preserve hard sole edges and keep the mesh closed
	# when a bent joint exposes the end of a sleeve or boot.
	for end in 2:
		var offset := (N+1)*(rows.size()-1)*end
		var start := batch.vertices.size()
		for j in N:
			batch.vertices.append(batch.vertices[offset+j])
			batch.normals.append(Y if end else -Y)
			batch.uv.append(Vector2.from_angle(j*TAU/N)*0.5+Vector2.ONE*0.5)
			if j >= 2:
				var k := start+j
				batch.indices.append_array([start,k-1,k] if end else [start,k,k-1])
	_add(batch.arrays(),Vector3.ZERO,Basis.IDENTITY,color,finish)
