extends StaticBody3D

# Horizontal distance in metres, then altitude. The repeated 76 m is a drop.
const POINTS := [Vector2(-12,0), Vector2(16,0), Vector2(32,0.8), Vector2(44,2),
	Vector2(50,2), Vector2(70,0.4), Vector2(76,0.4), Vector2(76,0), Vector2(145,0)]
const FINISH := 100.0

static func section(m: float) -> int:
	for i in range(1, POINTS.size()):
		if m < POINTS[i].x:
			return i-1
	return POINTS.size()-2

static func height(m: float) -> float:
	var i := section(m)
	var a: Vector2 = POINTS[i]
	var b: Vector2 = POINTS[i+1]
	return lerpf(a.y,b.y,inverse_lerp(a.x,b.x,m))

var profile: Array = POINTS

func _ready() -> void:
	for i in profile.size()-1:
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i+1]
		if a.x == b.x:
			continue
		add_surface(a, b)

func add_surface(a: Vector2, b: Vector2) -> void:
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(4, 0.12, a.distance_to(b))
	var surface := CollisionShape3D.new()
	surface.shape = floor_shape
	surface.rotation.x = (b-a).angle()
	surface.position = Vector3(0, (a.y+b.y)/2, -(a.x+b.x)/2) - surface.basis.y * 0.06
	add_child(surface)
