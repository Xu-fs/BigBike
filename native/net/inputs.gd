extends RefCounted

# State items are [attempt, sequence, time in host ms, pedal, lean, brake, crouch, reset serial].
const ACTIONS := ["pedal","lean","brake","crouch","reset"]
var keys := PackedInt64Array([0,0,0,0,0])
var history: Array[PackedInt64Array] = []
var queue: Array[Dictionary] = []
var applied := 0
var prior := PackedInt64Array([0,0,0,0,0])
var trace := {}
var sequence := 0
var await_release := false

func unload() -> void:
	queue.clear()
	await_release = prior[0] > 0

func capture(token: int, stamp: int, action := "", value := 0) -> PackedInt64Array:
	sequence += 1
	if action != "":
		keys[ACTIONS.find(action)] = sequence if action=="reset" else value
	var packet := PackedInt64Array([token,sequence,stamp])
	packet.append_array(keys)
	history.append(packet)
	if history.size()>4:
		history.pop_front()
	return packet

func enqueue(p: PackedInt64Array, token: int, now: int, delay: int) -> bool:
	if p.size()!=8 or p[0]!=token or p[1]<=applied or p[2]<now-300 or p[2]>now+50:
		return false
	if p[3]<0 or p[3]>1000 or p[7]<0 or p[7]>p[1] or queue.size()>=64:
		return false
	for i in range(4,7):
		if p[i] != 0 and p[i] != 1:
			return false
	var index := queue.size()
	while index>0 and queue[index-1].packet[1]>p[1]:
		index -= 1
	if index>0 and queue[index-1].packet[1]==p[1]:
		return false
	queue.insert(index, {"packet":p,"received":now,"due":maxi(now,p[2]+delay)})
	return true

func drain(now: int, tick: int, deliver: Callable) -> void:
	while not queue.is_empty() and queue.front().due<=now:
		var item: Dictionary = queue.pop_front()
		var p: PackedInt64Array = item.packet
		applied = p[1]
		for i in ACTIONS.size():
			var value := p[i+3]
			if i == 0 and await_release:
				if value > 0:
					continue
				await_release = false
			if value == prior[i]:
				continue
			if i == 4 and value < prior[i]:
				continue
			prior[i] = value
			if i==0 and value>0:
				trace = {"seq":applied,"sample_ms":p[2],"receive_ms":item.received,
					"queue_ms":item.received,"due_ms":item.due,"apply_ms":now,"frame":tick}
			deliver.call(ACTIONS[i], 1 if i==4 else value, applied, p[0])
