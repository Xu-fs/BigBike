extends "res://geometry.gd"

# +X = rider's right. The bike faces -Z. Wheel pivots are local to each hub.
const INK := Color("172331")
const ORANGE := Color("fa5522")
const METAL := Color("a0b4bd")
const SIDES := [Color("26deef"), Color("ffbd32")]
const CRANK := Vector3(0, 0.37, 0.13)
var wheels: Array[Node3D] = []
var legs: Array[Node3D] = []
var phase := 0.44

func _ready() -> void:
	for z: float in [0.61, -0.61]:
		var hub := Vector3(0, 0.368, z)
		var wheel := Node3D.new()
		add_child(wheel)
		wheel.position = hub
		wheels.append(wheel)
		for ring: Vector3 in [Vector3(0.298, 0.368, 0), Vector3(0.289, 0.302, 1), Vector3(0.34, 0.345, 2)]:
			var tire := TorusMesh.new()
			tire.inner_radius = ring.x
			tire.outer_radius = ring.y
			tire.rings = 48
			tire.ring_segments = 10
			var color: Color = [INK, METAL, Color("c5925a")][int(ring.z)]
			shape(tire, Vector3.ZERO, color, wheel).rotation.z = PI / 2
		rod(hub - Vector3.RIGHT * 0.088, hub + Vector3.RIGHT * 0.088, 0.038, INK)
		for i in 20:
			var rim := Vector3.UP.rotated(Vector3.RIGHT, i * TAU / 20) * 0.3
			rod(Vector3.RIGHT * (0.03 if i % 2 else -0.03), rim, 0.0025, METAL, wheel)
	var saddle := Vector3(0, 0.97, 0.27)
	var stem := Vector3(0, 0.94, -0.39)
	rod(CRANK, stem, 0.037, ORANGE)
	rod(CRANK, saddle, 0.027, INK)
	rod(CRANK, saddle.lerp(CRANK, 0.29), 0.032, ORANGE)
	rod(saddle.lerp(CRANK, 0.29), stem, 0.029, ORANGE)
	rod(Vector3(0, 0.51, 0.19), Vector3(0, 0.77, -0.09), 0.026, METAL)
	rod(stem, Vector3(0, 1.046, -0.36), 0.03, INK)
	box(saddle, Vector3(0.15, 0.056, 0.27), INK)
	rod(Vector3(-0.37, 1.05, -0.36), Vector3(0.37, 1.05, -0.36), 0.018, INK)
	for i in 2:
		var s := float(2 * i - 1)
		var offset := Vector3.RIGHT * s
		var rear := Vector3(0.064 * s, 0.37, 0.61)
		rod(rear, CRANK + offset * 0.047, 0.019, ORANGE)
		rod(rear, Vector3(0.03 * s, 0.73, 0.21), 0.014, INK)
		var front := Vector3(0.061 * s, 0.37, -0.61)
		var top := stem + offset * 0.061
		rod(front, top, 0.019, Color("ffae31"))
		rod(front, front.lerp(top, 0.57), 0.029, INK)
		var elbow := Vector3(0.36 * s, 1.21, -0.085)
		var hand := Vector3(0.32 * s, 1.06, -0.36)
		rod(Vector3(0.177 * s, 1.44, -0.105), elbow, 0.075, ORANGE)
		rod(elbow, hand, 0.055, INK)
		oval(elbow, Vector3.ONE * 0.15, ORANGE)
		oval(hand, Vector3.ONE * 0.119, INK)
		rod(hand, hand.lerp(elbow, 0.18), 0.061, SIDES[i])
		_make_leg(i)
	oval(Vector3(0, 1.045, 0.215), Vector3(0.372, 0.26, 0.36), INK)
	oval(Vector3(0, 1.277, 0.043), Vector3(0.468, 0.68, 0.35), ORANGE).rotation.x = -0.72
	oval(Vector3(0, 1.39, 0.15), Vector3(0.296, 0.445, 0.18), INK).rotation.x = -0.72
	for y: float in [1.38, 1.42]:
		box(Vector3(0, y, 0.283 - (y - 1.38)), Vector3(0.16, 0.015, 0.025), METAL).rotation.x = -0.72
	rod(Vector3(0, 1.4, -0.13), Vector3(0, 1.596, -0.24), 0.081, INK)
	oval(Vector3(0, 1.626, -0.238), Vector3(0.296, 0.333, 0.33), INK)
	oval(Vector3(0, 1.7, -0.228), Vector3(0.316, 0.226, 0.36), ORANGE)
	oval(Vector3(0, 1.634, -0.34), Vector3(0.3, 0.115, 0.187), Color("227687"))
	box(Vector3(0, 1.72, -0.404), Vector3(0.283, 0.024, 0.185), ORANGE).rotation.x = 0.11
	for x: float in [-0.075, 0, 0.075]:
		oval(Vector3(x, 1.774, -0.212), Vector3(0.032, 0.073, 0.17), INK)
	pose(phase)

func _make_leg(i: int) -> void:
	var group := Node3D.new()
	add_child(group)
	legs.append(group)
	# Unit cylinders are scaled between hip, knee and ankle during posing.
	for radius: float in [0.016, 0.087, 0.059]:
		rod(Vector3.ZERO, Vector3.UP, radius, INK, group)
	oval(Vector3.ZERO, Vector3.ONE * 0.166, SIDES[i], group)
	box(Vector3.ZERO, Vector3(0.134, 0.035, 0.117), INK, group)
	oval(Vector3.ZERO, Vector3(0.123, 0.105, 0.255), SIDES[i], group)

func _span(part: Node3D, a: Vector3, b: Vector3) -> void:
	part.transform = Transform3D(Basis(Quaternion(Vector3.UP, a.direction_to(b))).scaled_local(
		Vector3(1, a.distance_to(b), 1)), a.lerp(b, 0.5))

func pose(angle: float) -> void:
	phase = angle
	for i in 2:
		var group := legs[i]
		var x := (2 * i - 1) * 0.147
		var hub := CRANK + Vector3(x, 0, 0)
		var foot := hub + Vector3.UP.rotated(Vector3.RIGHT, -angle - i * PI) * 0.17
		var ankle := foot + Vector3(0, 0.078, 0.047)
		var hip := Vector3(x, 1.045, 0.206)
		var axis := hip.direction_to(ankle)
		var bend := sqrt(maxf(0, 0.446 ** 2 - hip.distance_squared_to(ankle) / 4))
		var knee := hip.lerp(ankle, 0.5) + Vector3.RIGHT.cross(axis) * bend
		_span(group.get_child(0), hub, foot)
		_span(group.get_child(1), hip, knee)
		_span(group.get_child(2), knee, ankle)
		group.get_child(3).position = knee
		group.get_child(4).position = foot
		group.get_child(5).position = foot + Vector3.UP * 0.069
