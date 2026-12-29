extends "res://physics/course.gd"

const Layout = preload("res://levels/park_layout.gd")
const DEFAULT_PATH := "res://levels/pine_ridge.tres"
var layout: Layout

func _ready() -> void:
	if layout == null:
		layout = load(DEFAULT_PATH)
	profile = layout.road_profile()
	super()
	for piece in get_children():
		piece.shape.size.x = 52 if piece.get_index() == 0 else 8

func surface(point: Vector3) -> int:
	return layout.surface_at(-point.z)
