extends RefCounted

const Tuning = preload("res://physics/tuning.gd")
var lean_keys: Array[bool] = [false, false]
var steer := 0.0
var roll := 0.0
var roll_rate := 0.0
var radius := 0.0
var sliding := false
var lateral := 0.0

func step(cfg: Tuning, dt: float, speed: float, drift: float, grip: float, imbalance := 0.0) -> void:
	var v := absf(speed)
	var demand := float(lean_keys[0]) - float(lean_keys[1])
	var slow := 1.0 - smoothstep(0, 4, v)
	var limit := cfg.max_steer * (1.0 - slow*cfg.assist*0.11) / (1.0 + 0.015*v*v)
	steer = move_toward(steer, demand * limit, dt * (1.45 if demand == 0 else 0.85))
	var requested := speed*speed * tan(steer) / cfg.wheelbase
	var available := grip / cfg.mass_kg
	var accel := clampf(requested, -available, available)
	sliding = absf(requested) > available + 0.01
	# Positive steering is left, about +Y. Scrub lateral velocity at the contact limit.
	lateral = clampf(-cfg.mass_kg * (accel + drift*8.0), -grip, grip)
	radius = speed*speed / absf(accel) if absf(accel)>0.001 else 0.0

	var target: float = atan2(accel, 9.8) + demand * slow * [1.15, 0.52, 0.20][cfg.assist]
	var lean_limit := cfg.max_lean
	if cfg.assist == 0:
		lean_limit += 0.47*slow
	target = clampf(target, -lean_limit, lean_limit)
	if imbalance != 0:
		# Keep the rescue window usable even when already leaning into a turn.
		target = clampf(target + imbalance, -0.86, 0.86)
	var stiffness := 10.0 + slow * (cfg.assist * 3.0 - 4.0)
	roll_rate += dt * (stiffness*stiffness*(target-roll) - 1.8*stiffness*roll_rate)
	roll += roll_rate * dt
