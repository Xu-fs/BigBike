extends RefCounted

# Four monotonic timestamps, in milliseconds. Positive offset means peer ahead.
var rtt := 0.0
var offset := 0.0
var last := -1

func observe(sent: int, arrived: int, echoed: int, now: int) -> bool:
	var elapsed := now - sent - (echoed - arrived)
	if sent <= last or echoed < arrived or elapsed < 0 or elapsed > 1500:
		return false
	var weight := 1.0 if last < 0 else 0.18
	rtt = lerpf(rtt, elapsed, weight)
	offset = lerpf(offset, ((arrived-sent)+(echoed-now))*0.5, weight)
	last = sent
	return true

func peer_time(now: int) -> int:
	return now + roundi(offset)

func delay() -> int:
	return clampi(ceili(rtt*0.5),0,100)
