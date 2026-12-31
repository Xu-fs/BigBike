extends RigidBody3D

const Course = preload("res://physics/course.gd")
const Tuning = preload("res://physics/tuning.gd")
@export var cfg: Tuning = Tuning.new()
var points := [Vector3.ZERO, Vector3.ZERO]
var loads := [0.0, 0.0]
var crouch: Array[bool] = [false,false]
var compression := 0.0
var brakes: Array[bool] = [false,false]
var surfaces: Array[int] = [0,0]
var tangents := [Vector3.FORWARD, Vector3.FORWARD]
var caps := [0.0,0.0]
var tyre_forces := [Vector2.ZERO, Vector2.ZERO]
var wheel_angle := 0.0
var frames := 0
const Handling = preload("res://physics/handling.gd")
var handling := Handling.new()
const Crank = preload("res://physics/crank.gd")
var crank: Crank

func _ready() -> void:
	crank = Crank.new(cfg)
	mass = cfg.mass_kg
	can_sleep = false
	collision_layer = 0
	collision_mask = 0 # The chassis has no road response. Only wheel forces support it.
	inertia = Vector3(34, 27, 19)
	linear_damp_mode = DAMP_MODE_REPLACE
	linear_damp = 0
	angular_damp_mode = DAMP_MODE_REPLACE
	angular_damp = 1.8

func place(m := 0.0, speed := 0.0, lift := 0.0, level := false) -> void:
	var grade := 0.0 if level else (Course.height(m+0.1)-Course.height(m-0.1))*5
	rotation.x = atan(grade)
	position = Vector3(0, (0.0 if level else Course.height(m)) + cfg.center_height / cos(rotation.x) + lift, -m)
	linear_velocity = -basis.z * speed
	angular_velocity = Vector3.ZERO

func _physics_process(dt: float) -> void:
	frames += 1
	var forward := -basis.z
	var speed := linear_velocity.dot(forward)
	wheel_angle += speed * dt / cfg.radius
	# Shorten effective suspension while loaded. Return it quickly only on an uphill lip.
	var supported: bool = loads.min() > 0
	var target := 0.039 * crouch.count(true) if supported and speed > 2.5 else 0.0
	var release := 2.8 if supported and forward.y > 0.08 and speed > 3.0 else 0.20
	compression = move_toward(compression, target, dt*(0.22 if target > compression else release))
	var rest: float = cfg.center_height - compression - cfg.radius + mass * 9.8 / (2 * cfg.spring)
	for i in 2:
		var offset := forward * (0.5 if i == 0 else -0.5) * cfg.wheelbase
		var start := position + offset
		var ray := PhysicsRayQueryParameters3D.create(start, start - Vector3.UP * 1.5, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		loads[i] = 0.0
		caps[i] = 0.0
		tyre_forces[i] = Vector2.ZERO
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
		surfaces[i] = hit.collider.surface(point) if hit.collider.has_method("surface") else 0
		caps[i] = load_n * cfg.coefficient(surfaces[i])
		tangents[i] = forward.slide(normal).normalized()
		apply_force(normal * load_n, point - position)
	var side := forward.cross(Vector3.UP).normalized()
	var load_sum: float = loads[0] + loads[1]
	var grip: float = caps[0] + caps[1]
	var airborne := frames > 2 and load_sum == 0
	var imbalance := crank.balance_step(airborne or brakes.count(true) == 2)
	handling.step(cfg, dt, speed, linear_velocity.dot(side), grip, imbalance)
	var drive := crank.advance(dt, speed, loads[1])
	if load_sum > 0:
		var braking := brakes.count(true)
		var effort := cfg.max_brake if braking == 2 else cfg.solo_brake * braking
		var rolling := cfg.rolling * clampf(speed * 6, -1, 1)
		var drag_ratio := rolling
		if braking:
			# Stop at zero instead of applying a fixed reverse force at walking pace.
			var stop := mass*(speed/dt - 9.8*forward.y) / load_sum
			drag_ratio = clampf(stop, -effort, effort)
		var remaining := 0.0
		for i in 2:
			var thrust := drive if i == 1 and not braking else 0.0
			var demand: float = thrust - loads[i]*drag_ratio
			var longitudinal := clampf(demand,-caps[i],caps[i])
			var limit := sqrt(maxf(0, caps[i]*caps[i]-longitudinal*longitudinal))
			var desired: float = handling.lateral*loads[i]/load_sum
			var lateral := clampf(desired,-limit,limit)
			remaining += limit
			handling.sliding = handling.sliding or absf(demand)>caps[i]+0.01 or absf(desired)>limit+0.01
			tyre_forces[i] = Vector2(longitudinal,lateral)
			apply_force(tangents[i] * longitudinal, points[i] - position)
			apply_central_force(side * lateral)
		var yaw_rate := signf(handling.steer)*speed/handling.radius if handling.radius > 0 else 0.0
		if grip > 0:
			yaw_rate *= remaining/grip
		apply_torque(Vector3.UP * (yaw_rate - angular_velocity.y) * inertia.y * 15.0)
	# Pitch follows the two ray contacts. Model rider roll separately about the tyre line.
	apply_torque(forward * (basis.x.y * 900.0 - angular_velocity.dot(forward) * 180.0))
	var horizontal := linear_velocity.slide(Vector3.UP)
	apply_central_force(-cfg.drag * horizontal * horizontal.length())

func snapshot() -> Dictionary:
	return {
		"position": position - basis.y * (cfg.center_height - compression),
		"compression": compression, "crouching": crouch.count(true), "air": frames > 1 and loads.max() == 0,
		"pitch": rotation.x, "speed": 0.0 if freeze else linear_velocity.dot(-basis.z),
		"heading": rotation.y, "roll": handling.roll, "steer": handling.steer,
		"surface": surfaces[1], "braking": brakes.count(true),
		"radius": handling.radius, "sliding": handling.sliding,
		"pending": crank.pending, "relay": crank.relay,
		"angle": crank.angle, "rpm": 0.0 if freeze else crank.omega * 60 / TAU,
		"spin": wheel_angle, "loads": loads.duplicate(), "points": points.duplicate(),
		"leg": crank.next_leg(), "active": crank.active,
		"valid": crank.accepted.duplicate(), "result": crank.result.duplicate()
	}
