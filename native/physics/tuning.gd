extends Resource

# SI units, except for the dimensionless coefficients.
@export var mass_kg := 82.0
@export var wheelbase := 1.22
@export var radius := 0.368
@export var center_height := 0.86
@export var spring := 18500.0
@export var damping := 1340.0
@export var friction := 0.83
@export var rolling := 0.012
@export var drag := 0.37
@export var crank_length := 0.17
@export var gear := 1.62
@export var foot_force := 790.0
@export var crank_inertia := 1.05
@export var efficiency := 0.94
@export_range(0, 150, 1) var buffer_ms := 120
@export var max_steer := 0.38
@export var max_lean := 0.68
@export_range(0, 2) var assist := 2
@export var gravel_friction := 0.47
@export var wet_friction := 0.31
@export var solo_brake := 0.24
@export var max_brake := 0.53

func coefficient(surface: int) -> float:
	return [friction, gravel_friction, wet_friction][surface]
