extends RefCounted

const BUFFER_MS := 50
const HZ := 30
const COPIES := 3
var token := -1
var tick := -1
var frames: Array[Dictionary] = []
var cursor := -1

func clear(attempt: int) -> void:
	token = attempt
	tick = -1
	cursor = -1
	frames.clear()

func push(frame: Dictionary) -> bool:
	if frame.attempt != token or frame.tick <= tick:
		return false
	tick = frame.tick
	frames.append(frame)
	if frames.size()>12:
		frames.pop_front()
	return true

func view(at_ms: int) -> Dictionary:
	cursor = maxi(cursor,at_ms)
	while frames.size()>1 and frames[1].stamp<=cursor:
		frames.pop_front()
	if frames.is_empty():
		return {}
	var a := frames[0]
	if frames.size()==1 or cursor<=a.stamp:
		return a
	var b := frames[1]
	var t := clampf(float(cursor-a.stamp)/maxi(1,b.stamp-a.stamp),0,1)
	var f := a.duplicate()
	f.position = a.position.lerp(b.position,t)
	for key in ["pitch","roll","heading","angle","spin","steer"]:
		f[key] = lerp_angle(a[key],b[key],t)
	return f
