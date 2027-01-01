extends SceneTree
## Import the bundled workshop reference with the same engine on both desktop platforms.
const Rider = preload("res://rider.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		if not failed:
			printerr("FAIL ",label)
		failed = true

func run() -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var path := ProjectSettings.globalize_path("res://").get_base_dir().path_join("../assets/mtb/BigBike.glb").simplify_path()
	if doc.append_from_file(path,state) != OK:
		printerr("FAIL GLB import ",path)
		quit(1)
		return
	var model := doc.generate_scene(state)
	root.add_child(model)
	var rig := Rider.new()
	root.add_child(rig)
	var parts := model.find_children("*","MeshInstance3D",true,false)
	var live := rig.find_children("*","MeshInstance3D",true,false)
	check(parts.size()==34 and parts.size()==live.size(),"rig inventory")
	check(model.find_children("*","CollisionObject3D",true,false).is_empty(),"visual geometry only")
	var finishes := {}
	var texture := false
	for piece: MeshInstance3D in live:
		var node := model.find_child(piece.name,true,false) as MeshInstance3D
		if node == null:
			check(false,"missing mesh "+piece.name)
			continue
		check(node.global_position.distance_to(piece.global_position)<0.00001,piece.name+" pivot")
		for i in 3:
			check(node.global_basis[i].distance_to(piece.global_basis[i])<0.00001,piece.name+" axis")
		var box := piece.get_aabb()
		check(node.get_aabb().position.distance_to(box.position)<0.0001 and node.get_aabb().size.distance_to(box.size)<0.0001,piece.name+" scale")
		check(node.mesh.get_surface_count()==piece.mesh.get_surface_count(),piece.name+" materials")
		for index in node.mesh.get_surface_count():
			var mat := node.mesh.surface_get_material(index) as StandardMaterial3D
			check(mat != null and mat.vertex_color_use_as_albedo,piece.name+" vertex colours")
			if mat:
				finishes[mat.resource_name] = true
				if mat.albedo_texture:
					texture = mat.albedo_texture.get_size()==Vector2(128,128)
		piece.mesh = node.mesh
	check(texture and finishes.size()==8,"embedded carbon and finishes")
	for deg in range(0,361,5):
		rig.pose(deg_to_rad(deg))
		var a := rig.bike.pedals[0].position-rig.bike.crank.position
		var b := rig.bike.pedals[1].position-rig.bike.crank.position
		check((a+b).length()<0.00001 and absf(Vector2(a.y,a.z).length()-0.17)<0.00001,"crank travel")
	print("GLB meshes=",parts.size()," materials=",finishes.size()," embedded=",texture)
	quit(1 if failed else 0)
