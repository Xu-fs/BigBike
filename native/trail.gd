extends "res://geometry.gd"

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color("3476ad")
	sky.sky_horizon_color = Color("ffe6be")
	sky.sky_curve = 0.28
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e4efff")
	env.ambient_light_energy = 0.74
	env.fog_enabled = true
	env.fog_density = 0.014
	env.fog_light_color = Color("b6d8ea")
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -45, 0)
	sun.light_color = Color("ffe1b6")
	sun.light_energy = 1.48
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 35
	add_child(sun)
	var rng := RandomNumberGenerator.new()
	rng.seed = 913
	box(Vector3(0, -0.24, 0), Vector3(135, 0.25, 135), Color("7e943d"))
	box(Vector3(0, -0.126, 0), Vector3(4, 0.16, 128), Color("ca9559"))
	for i in range(-17, 18):
		var wood := Color("ac794b").lerp(Color("daae7a"), rng.randf())
		box(Vector3(0, -0.044, i * 0.22), Vector3(4.2, 0.087, 0.213), wood)
	for s: int in [-1, 1]:
		var x := s * 2.08
		box(Vector3(x, 0.04, 0), Vector3(0.14, 0.12, 7.76), Color("6a4933"))
		for j in range(-4, 5):
			box(Vector3(x, 0.36, j * 1.39), Vector3(0.105, 0.93, 0.105), Color("704634"))
			box(Vector3(x, 0.77, j * 1.39), Vector3(0.112, 0.089, 0.112), Color("ff6923"))
		for h: float in [0.32, 0.66]:
			rod(Vector3(x, h, -5.6), Vector3(x, h, 5.6), 0.019, Color("382e28"))
		for i in 95:
			var pos := Vector3(s * rng.randf_range(3.5, 36), -0.2, rng.randf_range(-42, 38))
			if pos.length() < 6:
				continue
			var height := rng.randf_range(2.4, 9)
			rod(pos, pos + Vector3.UP * height * 0.72, 0.12, Color("503425"))
			for layer in 3:
				var crown := CylinderMesh.new()
				crown.radial_segments = 7
				crown.top_radius = 0
				crown.bottom_radius = height * (0.24 - layer * 0.045)
				crown.height = height * 0.48
				shape(crown, pos + Vector3.UP * height * (0.41 + layer * 0.168),
					Color("104637").lerp(Color("498348"), layer * 0.31))
		for i in 68:
			var rock := Vector3(s * rng.randf_range(2.4, 9), 0, rng.randf_range(-12, 12))
			var r := rng.randf_range(0.1, 1.1)
			oval(rock, Vector3(r, r * 0.8, r * 1.5), Color("54625f")).rotation.z = r
	for i in 35:
		var hill := CylinderMesh.new()
		hill.radial_segments = 6
		hill.top_radius = 0
		hill.bottom_radius = rng.randf_range(12, 28)
		hill.height = rng.randf_range(14, 38)
		var peak := Vector3.BACK.rotated(Vector3.UP, TAU * i / 35) * rng.randf_range(44, 67)
		shape(hill, peak, Color("587488"))
		var snow := hill.duplicate() as CylinderMesh
		snow.height *= 0.27
		snow.bottom_radius *= 0.28
		shape(snow, peak + Vector3.UP * hill.height * 0.366, Color("f4faff"))
