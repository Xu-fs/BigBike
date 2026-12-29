extends RefCounted

var shake := false
var distance := 0.0
var height := 0.0
var heading := 0.0
var slope := 0.0
var attempt := -1
var airborne := false
var kick := 0.0
var shortened := false

# Only reads a render pose and the collision world. No forces or input commands.
func follow(camera: Camera3D, rider: Node3D, f: Dictionary, dt: float, orbit: float, elevation: float, zoom: float) -> void:
	var snap: bool = attempt != f.attempt
	attempt = f.attempt
	var blend := 1.0 if snap else 1.0-exp(-9*dt)
	var forward := Vector3.FORWARD.rotated(Vector3.UP,rider.rotation.y)
	heading = lerp_angle(heading, rider.rotation.y, blend)
	height = lerpf(height, rider.position.y, blend)
	kick = 0.0 if snap or not shake else kick * exp(-12*dt)
	if shake and airborne and not f.air and not snap:
		kick = 0.05
	airborne = f.air
	var look := rider.position + forward * clampf(f.speed*0.10,0.10,0.85)
	look.y = height + 0.78 + kick
	var space := rider.get_world_3d().direct_space_state
	var probe := look + forward*3.0
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(probe+Vector3.UP*2,probe-Vector3.UP*4,1))
	var rise: float = 0 if hit.is_empty() else hit.position.y-height
	slope = lerpf(slope, clampf(rise*0.07,-0.07,0.07),blend)
	var back := Vector3.BACK.rotated(Vector3.RIGHT,-elevation+slope).rotated(Vector3.UP,heading+orbit)
	var desired := zoom + clampf(f.speed*0.09,0,1.3)
	var limit := desired
	for offset in [-0.18,0.0,0.18]:
		var origin := look + forward.cross(Vector3.UP)*float(offset)
		var block := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,origin+back*desired,3))
		if not block.is_empty():
			limit = minf(limit, maxf(0.22,origin.distance_to(block.position)-0.28))
	shortened = limit < desired
	distance = limit if snap or distance > limit else lerpf(distance,limit,blend)
	camera.position = look + back*distance
	camera.look_at(look, Vector3.UP)
	camera.h_offset = 0
