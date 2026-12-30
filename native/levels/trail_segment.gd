extends Resource
## Local metres follow the riding direction. Positive lateral offset is rider right.
@export var segment_id: StringName
@export var curve: Curve3D:
	set(value):
		if curve != null and curve.changed.is_connected(_invalidate):
			curve.changed.disconnect(_invalidate)
		curve = value
		if curve != null:
			curve.changed.connect(_invalidate)
		_invalidate()
@export_range(1.0, 24.0) var width := 4.0
@export_enum("Hardpack", "Gravel", "Wet wood") var surface := 0
@export var reverse := false
@export var successors: Array[StringName] = []
@export var rails := false
@export var shoulder := 0.35
## Optional jump gap in metres along travel. No road, shoulder or rail spans it.
@export var gap := Vector2.ZERO

var _dirty := true
var _points := PackedVector3Array()
var _arc := PackedFloat64Array()

func _invalidate() -> void:
	_dirty = true

func _bake() -> void:
	if not _dirty:
		return
	_dirty = false
	_points.clear()
	_arc.clear()
	if curve == null or curve.point_count < 2 or curve.bake_interval <= 0.0:
		return
	# Reject coincident anchors before Curve3D computes a zero-length basis.
	for i in curve.point_count:
		var anchor := curve.get_point_position(i)
		if not anchor.is_finite() or not curve.get_point_in(i).is_finite() or not curve.get_point_out(i).is_finite():
			return
		if i > 0 and anchor.is_equal_approx(curve.get_point_position(i-1)):
			return
	var total := 0.0
	for p in curve.get_baked_points():
		if not p.is_finite():
			_points.clear()
			_arc.clear()
			return
		if not _points.is_empty():
			var delta := p - _points[-1]
			if delta.length_squared() < 1e-10:
				continue
			if delta.slide(Vector3.UP).length_squared() < 1e-10:
				_points.clear()
				_arc.clear()
				return
			total += delta.length()
		_points.append(p)
		_arc.append(total)

func length_m() -> float:
	_bake()
	return _arc[-1] if _arc.size() >= 2 else 0.0

func validate() -> bool:
	return (not segment_id.is_empty() and is_finite(width) and width >= 1.0
		and is_finite(shoulder) and shoulder >= 0.0 and surface in [0,1,2]
		and (gap == Vector2.ZERO or (gap.x > 0 and gap.y > gap.x and gap.y < length_m()))
		and is_finite(length_m()) and length_m() > 0.001)

func _point(at: float) -> Vector3:
	var i := clampi(_arc.bsearch(at), 1, _arc.size()-1)
	return _points[i-1].lerp(_points[i], inverse_lerp(_arc[i-1], _arc[i], at))

func sample(distance: float, offset := 0.0) -> Dictionary:
	if not validate() or not is_finite(distance) or not is_finite(offset):
		return {}
	var end := length_m()
	var s := clampf(distance, 0.0, end)
	var at := end-s if reverse else s
	var center := _point(at)
	var forward := (_point(minf(end,at+0.1)) - _point(maxf(0,at-0.1))).normalized()
	if reverse:
		forward = -forward
	var flat := forward.slide(Vector3.UP).length()
	if flat < 0.0001:
		return {}
	var right := forward.cross(Vector3.UP).normalized()
	return {"id":segment_id, "s":s, "center":center, "position":center+right*offset,
		"forward":forward, "right":right, "up":right.cross(forward),
		"grade":forward.y/flat, "offset":offset, "width":width, "surface":surface}

## Projection stays on this segment. A bounded interval also disambiguates
## two passes over the same location within a single hairpin or overpass.
func project(point: Vector3, lo := 0.0, hi := INF) -> Dictionary:
	if not validate() or not point.is_finite() or not is_finite(lo) or is_nan(hi):
		return {}
	var end := length_m()
	var start := maxf(lo,0.0)
	var stop := minf(hi,end)
	if start > stop:
		return {}
	var a := end-stop if reverse else start
	var b := end-start if reverse else stop
	var nearest := a
	var best := INF
	for i in range(maxi(1,_arc.bsearch(a)), mini(_arc.size(),_arc.bsearch(b)+1)):
		var v := _points[i]-_points[i-1]
		var d := _arc[i-1]+(point-_points[i-1]).dot(v.normalized())
		d = clampf(d,maxf(a,_arc[i-1]),minf(b,_arc[i]))
		var error := _point(d).distance_squared_to(point)
		if error < best:
			best = error
			nearest = d
	var result := sample(end-nearest if reverse else nearest)
	if not result.is_empty():
		var delta: Vector3 = point-result.center
		result.offset = delta.dot(result.right)
		result.position = result.center + result.right*result.offset
		result.height = delta.dot(result.up)
		result.distance = delta.length()
	return result
