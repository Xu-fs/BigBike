class_name ParkLayout
extends Resource
## Shared, read-only course data. Each room owns its progress separately.
@export var title: String
@export_group("Figure eight")
@export var crossing: float
@export var radii: Vector2
@export_range(3, 64) var gates_per_loop: int
@export var gate_radius: float
@export_group("Straight (metres along -Z)")
@export var gravel_start: float
@export var wet_start: float
@export var wet_end: float
@export var ramp_start: float
@export var lip: float
@export var landing_end: float
@export var finish: float

var gate_count: int:
	get: return 2 * gates_per_loop

func validate() -> bool:
	return (gates_per_loop >= 3 and gate_radius > 0 and radii.x > 0 and radii.y > 0
		and crossing > 0 and crossing + maxf(radii.x, radii.y) < gravel_start
		and crossing >= maxf(radii.x, radii.y) - 9 and maxf(radii.x, radii.y) <= 12.5
		and gravel_start + 4 < wet_start and wet_start + 2 < wet_end
		and wet_end + 1 < ramp_start and ramp_start + 2 < lip
		and lip + 4 < landing_end and landing_end + 2 < finish)

func arc(loop: int, angle: float) -> Vector3:
	var r := radii[loop]
	return Vector3((2*loop-1)*r*(1-cos(angle)), 0, -crossing-r*sin(angle))

func gate(index: int) -> Vector3:
	return arc(index / gates_per_loop, TAU * ((index % gates_per_loop)+1) / gates_per_loop)

func spawn_distance(checkpoint: int) -> float:
	match checkpoint:
		0: return 0.0
		1, 2: return crossing
		3: return wet_end + 1.0
		4: return landing_end + 2.0
		_: return 0.0

func road_profile() -> Array:
	return [Vector2(-9, 0), Vector2(gravel_start, 0), Vector2(wet_start, 0),
		Vector2(wet_end, 0), Vector2(ramp_start, 0), Vector2(lip, 1.12),
		Vector2(lip, 0.78), Vector2(landing_end, 0), Vector2(finish + 13, 0)]

func surface_at(m: float) -> int:
	if m >= wet_start and m < wet_end:
		return 2
	if m >= gravel_start and m < wet_start:
		return 1
	return 0
