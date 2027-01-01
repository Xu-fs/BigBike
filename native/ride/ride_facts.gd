extends RefCounted
## Translate the authority's effective inputs into facts for the current run.
const CourseRun = preload("res://ride/course_run.gd")
const Bike = preload("res://physics/bike.gd")
const RideControls = preload("res://ride/ride_controls.gd")
var _bike: Bike
var _controls: RideControls
var _run: CourseRun
var _tick := 0

func bind(bike: Bike, controls: RideControls, run: CourseRun) -> void:
	detach()
	_bike = bike
	_controls = controls
	_run = run
	_tick = run.events.summary().tick
	_bike.crank.fact.connect(_record)
	_controls.fact.connect(_record)

func detach() -> void:
	if is_instance_valid(_bike):
		_bike.crank.fact.disconnect(_record)
	if _controls:
		_controls.fact.disconnect(_record)
	_bike = null
	_controls = null
	_run = null

func _record(kind: String, leg: int, data: Dictionary) -> void:
	# Inputs drain before CourseRun.advance. Child bike decisions use the
	# incremented tick. A pause/respawn can close an edge on that same tick.
	var child_step: bool = kind == "danger" or data.get("buffered", false) or data.get("reason") == "expired"
	var stop: bool = data.get("source") in ["pause", "respawn"]
	_tick = maxi(_tick, _run.ride_ticks + int(not child_step and not stop))
	var segment := str(_run.trail.current.segment_id) if _run.trail else "park"
	_run.events.locate(segment, _run.checkpoint, _bike.position)
	_run.events.append(_tick, kind, leg, data)
