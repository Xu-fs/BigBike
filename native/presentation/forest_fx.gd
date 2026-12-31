extends Node3D
## Cosmetic weather and wildlife, local to this client. No collision objects or room writes.
const Terrain = preload("res://levels/forest_bridge/forest_terrain.gd")
const REAR := 1  # Physics snapshots order contacts front, rear.
const WEATHER_NAMES := ["晴空", "阴天", "小雨", "黄昏", "夜幕"]
var weather := 0
var motion := true
var env: Environment
var sun: DirectionalLight3D
var sky: ShaderMaterial
var vegetation: ShaderMaterial
var leaf: CPUParticles3D
var rain: CPUParticles3D
var dust: CPUParticles3D
var spray: CPUParticles3D
var mist: CPUParticles3D
var birds: Array[Node3D] = []
var butterflies: Array[Node3D] = []
var clock := 0.0
var cloud_update := 0.0
var last_focus := Vector3.ZERO
var last_attempt := -1
const FLOCK_CENTERS := [Vector3(12,14,-28),Vector3(-14,16,-225),Vector3(6,13,-625),Vector3(-24,16,-800)]

func setup(trail: Node3D) -> void:
	for child in trail.get_children():
		if child is WorldEnvironment:
			env = child.environment
		elif child is DirectionalLight3D:
			sun = child
	sky = env.sky.sky_material as ShaderMaterial
	vegetation = trail.land.get_node("Vegetation").wind_material
	leaf = _emitter(38,4.0,Vector3(8,0.7,7),Vector3(0.7,-0.2,0.3),0.5,1.4,Vector3(1.2,-0.35,0.65),Vector2(0.08,0.15),Color("ac8b40"),false)
	leaf.name = "DriftingLeaves"
	leaf.angular_velocity_min = -150.0
	leaf.angular_velocity_max = 150.0
	leaf.angle_max = 360.0
	rain = _emitter(180,0.85,Vector3(9,0.6,8),Vector3(0.13,-1,0.06),10.0,13.0,Vector3(0,-2,0),Vector2(0.6,1.0),Color(0.68,0.83,0.95,0.45),true)
	rain.name = "LightRain"
	var streak := BoxMesh.new()
	streak.size = Vector3(0.013,0.32,0.013)
	rain.mesh = streak
	streak.material = _mat(Color(0.68,0.83,0.95,0.45),true)
	dust = _emitter(26,0.65,Vector3(0.10,0.06,0.12),Vector3(0,0.5,1),0.4,1.6,Vector3(0,0.6,0),Vector2(0.10,0.28),Color(0.64,0.48,0.32,0.42),true)
	dust.name = "TyreDust"
	spray = _emitter(32,0.55,Vector3(0.10,0.04,0.12),Vector3(0,0.7,1),0.7,2.1,Vector3(0,-6,0),Vector2(0.035,0.09),Color(0.73,0.88,0.94,0.73),true)
	spray.name = "TyreSpray"
	mist = _emitter(40,1.7,Vector3(2,0.3,0.8),Vector3(0,0.9,0.1),0.3,1.0,Vector3(0,0.5,0.1),Vector2(0.25,0.7),Color(0.81,0.91,0.93,0.23),true)
	mist.name = "WaterfallMist"
	mist.global_position = Vector3(-62,Terrain.WATER_Y+0.3,-660)
	for i in 5:
		birds.append(_winged(0.45,Color("343e43"),Color("586b73")))
	for i in 3:
		butterflies.append(_winged(0.065,Color("ca8932"),Color("f3c85d")))
	apply_weather(0,true)

func _mat(color: Color, translucent: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if translucent:
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat

func _emitter(count: int, seconds: float, area: Vector3, dir: Vector3, vmin: float, vmax: float,
		gravity: Vector3, size_range: Vector2, color: Color, translucent: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = count
	p.lifetime = seconds
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = area
	p.direction = dir.normalized()
	p.spread = 17.0 if dir.y < -0.8 else 38.0
	p.gravity = gravity
	p.initial_velocity_min = vmin
	p.initial_velocity_max = vmax
	p.scale_amount_min = size_range.x
	p.scale_amount_max = size_range.y
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	var mesh := SphereMesh.new()
	mesh.radial_segments = 5
	mesh.rings = 2
	if not translucent:
		var blade := SurfaceTool.new()
		blade.begin(Mesh.PRIMITIVE_TRIANGLES)
		var outline := [Vector3(-0.55,0,0),Vector3(-0.20,0.24,0),Vector3(0.22,0.19,0),
			Vector3(0.53,0,0),Vector3(0.12,-0.22,0),Vector3(-0.23,-0.19,0)]
		for i in outline.size():
			blade.add_vertex(Vector3(0,0,0.055))
			blade.add_vertex(outline[i])
			blade.add_vertex(outline[(i+1)%outline.size()])
		blade.generate_normals()
		p.mesh = blade.commit()
		p.mesh.surface_set_material(0,_mat(color,false))
	else:
		mesh.material = _mat(color,true)
		p.mesh = mesh
	if translucent:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0,0.18,0.68,1.0])
		fade.colors = PackedColorArray([Color(1,1,1,0),Color.WHITE,Color(1,1,1,0.65),Color(1,1,1,0)])
		p.color_ramp = fade
	add_child(p)
	return p

func _winged(size: float, body: Color, feather: Color) -> Node3D:
	var animal := Node3D.new()
	add_child(animal)
	var torso := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = _mat(body,false)
	torso.mesh = mesh
	animal.add_child(torso)
	torso.scale = Vector3(size*0.26,size*0.22,size*0.8)
	for side in [-1,1]:
		var wing := MeshInstance3D.new()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for point in [Vector3.ZERO,Vector3(side*size,0,size*0.22),Vector3(side*size*0.60,0,-size*0.18),
			Vector3.ZERO,Vector3(side*size*0.60,0,-size*0.18),Vector3(side*size*0.2,0,-size*0.35)]:
			st.add_vertex(point)
		st.generate_normals()
		wing.mesh = st.commit()
		wing.material_override = _mat(feather,false)
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		animal.add_child(wing)
	return animal

func apply_weather(mode: int, animate: bool) -> void:
	weather = clampi(mode,0,4)
	motion = animate
	var colors := [Color("ffe2b9"),Color("d6e4ef"),Color("c3d2df"),Color("ffb478"),Color("99b9ed")]
	var ambient := [Color("b6cad3"),Color("bfcedb"),Color("a9bfce"),Color("c1a9b3"),Color("9caec7")]
	sun.light_color = colors[weather]
	sun.light_energy = [0.95,0.65,0.55,0.80,0.35][weather]
	sun.rotation_degrees = Vector3(-26,-63,0) if weather==3 else (Vector3(-40,35,0) if weather==4 else Vector3(-46,-38,0))
	env.ambient_light_color = ambient[weather]
	env.ambient_light_energy = [0.38,0.52,0.50,0.48,0.55][weather]
	env.fog_density = [0.0026,0.0040,0.0050,0.0035,0.0035][weather]
	env.fog_light_color = [Color("90b3c1"),Color("a3b6c3"),Color("8fa8b9"),Color("bf9f9e"),Color("657891")][weather]
	sky.set_shader_parameter("weather",weather)
	vegetation.set_shader_parameter("wind_strength", [0.8,1.0,1.6,0.6,0.45][weather] if motion else 0.0)
	for flyer in birds + butterflies:
		flyer.visible = motion and weather not in [2,4]
	if not motion:
		for emitter in [leaf,rain,dust,spray,mist]:
			emitter.emitting = false
			emitter.restart()
			emitter.emitting = false
			emitter.hide()
	else:
		for emitter in [leaf,rain,dust,spray,mist]:
			emitter.show()
		rain.visible = weather == 2
		leaf.visible = weather != 2
		if weather != 2:
			rain.emitting = false
			rain.restart()
			rain.emitting = false
		else:
			leaf.emitting = false
			leaf.restart()
			leaf.emitting = false

func update_fx(frame: Dictionary, active: bool, focus: Vector3, dt: float) -> void:
	if not motion:
		return
	clock += dt
	cloud_update += dt
	if cloud_update >= 0.5:
		cloud_update = 0.0
		sky.set_shader_parameter("cloud_offset",Vector2(clock*0.028,clock*0.009))
	var moving: bool = active and not frame.is_empty() and not frame.get("done",false)
	var attempt := int(frame.get("attempt",-1)) if moving else -1
	var teleport := focus.distance_to(last_focus)>15.0 or attempt != last_attempt
	last_focus = focus
	last_attempt = attempt
	if teleport:
		for emitter in [leaf,rain,dust,spray]:
			emitter.restart()
	leaf.global_position = focus+Vector3(0,3.9,0)
	leaf.emitting = weather != 2
	rain.global_position = focus+Vector3(0,6.0,0)
	rain.emitting = weather == 2
	mist.emitting = focus.distance_to(mist.global_position)<60.0
	var loads: Array = frame.get("loads",[0,0])
	var points: Array = frame.get("points",[focus,focus])
	var grounded: bool = moving and loads.size()>REAR and points.size()>REAR and float(loads[REAR])>0.0 and not frame.get("air",false)
	var speed := absf(float(frame.get("speed",0.0)))
	var surface := int(frame.get("surface",0))
	var rear: Vector3 = points[REAR] if grounded else focus
	var rearward := Vector3.BACK.rotated(Vector3.UP,float(frame.get("heading",0.0)))
	for emitter in [dust,spray]:
		emitter.global_position = rear+Vector3.UP*0.08
		emitter.direction = (rearward+Vector3.UP*0.55).normalized()
		emitter.speed_scale = clampf(0.55+speed*0.12,0.55,1.8)
	dust.emitting = grounded and speed>1.7 and surface!=2 and weather!=2
	# Weather rain is visual only. Moisture spray is a cosmetic road cue.
	spray.emitting = grounded and speed>1.7 and (surface==2 or weather==2)
	# Bird flock crosses the sky over the route; butterflies stay beside the camp.
	var center: Vector3 = FLOCK_CENTERS[0]
	for candidate: Vector3 in FLOCK_CENTERS:
		if focus.distance_squared_to(candidate) < focus.distance_squared_to(center):
			center = candidate
	for i in birds.size():
		var a := clock*0.17+float(i)*0.56
		var bird := birds[i]
		bird.visible = weather not in [2,4] and focus.distance_to(center)<95.0
		bird.global_position = center+Vector3(16*sin(a),sin(a*2.1)*2+float(i)*0.4,cos(a)*12)
		bird.rotation.y = -a
		_flap(bird,sin(clock*8.0+float(i))*0.58)
	for i in butterflies.size():
		var bug := butterflies[i]
		var t := clock*1.7+i*2.1
		bug.visible = weather not in [2,4] and focus.z>-42
		bug.global_position = Vector3(-5.2+sin(t)*0.55,1.0+sin(t*1.6)*0.36,-10.5-i*1.5+cos(t)*0.7)
		bug.rotation.y = t
		_flap(bug,sin(clock*32+i)*0.85)

func _flap(animal: Node3D, flap: float) -> void:
	animal.get_child(1).rotation.z = -flap
	animal.get_child(2).rotation.z = flap
