extends "res://physics/course.gd"

const CROSS := 13.0
const RADII := [10.0, 7.0]
const COUNT := 12

static func arc(loop: int, t: float) -> Vector3:
	var r: float = RADII[loop]
	return Vector3((2*loop-1)*r*(1-cos(t)), 0, -CROSS-r*sin(t))

static func gate(index: int) -> Vector3:
	return arc(index / COUNT, TAU * ((index % COUNT)+1) / COUNT)

func _ready() -> void:
	profile = [Vector2(-9,0), Vector2(25,0), Vector2(36,0), Vector2(56,0), Vector2(70,0),
		Vector2(74,1.12), Vector2(74,0.78), Vector2(88,0), Vector2(113,0)]
	super()
	for piece in get_children():
		piece.shape.size.x = 52 if piece.get_index() == 0 else 8

func surface(point: Vector3) -> int:
	var m := -point.z
	if m >= 36 and m < 56:
		return 2
	if m >= 25 and m < 36:
		return 1
	return 0
