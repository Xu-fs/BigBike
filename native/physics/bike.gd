extends RigidBody3D

const Course = preload("res://physics/course.gd")
const Tuning = preload("res://physics/tuning.gd")
@export var cfg: Tuning = Tuning.new()
var points := [Vector3.ZERO, Vector3.ZERO]
var loads := [0.0, 0.0]
var wheel_angle := 0.0
var frames := 0
const Crank = preload("res://physics/crank.gd")
var crank: Crank

func _ready() -> void:
	crank = Crank.new(cfg)
	mass = cfg.mass_kg
	can_sleep = false
	collision_layer = 0
	collision_mask = 0 # The chassis has no road response. Only wheel forces support it.
	inertia = Vector3(34, 27, 19)
	axis_lock_linear_x = true
	axis_lock_angular_y = true
	axis_lock_angular_z = true
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 1.8

func place(m := 0.0, speed := 0.0, lift := 0.0) -> void:
	var grade := (Course.height(m+0.1)-Course.height(m-0.1))*5
	rotation.x = atan(grade)
	position = Vector3(0, Course.height(m) + cfg.center_height / cos(rotation.x) + lift, -m)
	linear_velocity = -basis.z * speed
	angular_velocity = Vector3.ZERO

func _physics_process(dt: float) -> void:
	frames += 1
	var forward := -basis.z
	var speed := linear_velocity.dot(forward)
	wheel_angle += speed * dt / cfg.radius
	var rest: float = cfg.center_height - cfg.radius + mass * 9.8 / (2 * cfg.spring)
	for i in 2:
		var offset := forward * (0.5 if i == 0 else -0.5) * cfg.wheelbase
		var start := position + offset
		var ray := PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 1.5, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		loads[i] = 0.0
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.normal
		var point: Vector3 = hit.position
		var travel := rest + cfg.radius - (start-point).dot(normal)
		if travel < 0:
			continue
		var compression_rate := -(linear_velocity + angular_velocity.cross(offset)).dot(normal)
		var load_n := maxf(0, cfg.spring * travel + cfg.damping * compression_rate)
		points[i] = point
		loads[i] = load_n
		var tangent := forward.slide(normal).normalized()
		var resistance := -load_n * cfg.rolling * clampf(speed * 6, -1, 1)
		apply_force(normal * load_n + tangent * resistance, point - position)
	var force := crank.advance(dt, speed, loads[1])
	if force > 0:
		apply_force(forward * force, points[1] - position)
	apply_central_force(Vector3(0, 0, -cfg.drag * linear_velocity.z * absf(linear_velocity.z)))

func snapshot() -> Dictionary:
	return {
		"position": position - basis.y * cfg.center_height,
		"pitch": rotation.x, "speed": 0.0 if freeze else -linear_velocity.z,
		"meters": minf(Course.FINISH, -position.z), "pending": crank.pending,
		"angle": crank.angle, "rpm": 0.0 if freeze else crank.omega * 60 / TAU,
		"spin": wheel_angle, "loads": loads.duplicate(), "points": points.duplicate(),
		"leg": crank.next_leg(), "active": crank.active,
		"valid": crank.accepted.duplicate(), "result": crank.result.duplicate(),
		"done": -position.z >= Course.FINISH
	}
