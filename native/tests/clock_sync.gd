extends SceneTree
const ClockSync = preload("res://net/clock.gd")
const Inputs = preload("res://net/inputs.gd")
var log := []

func record(action: String, value: int, seq: int, token: int) -> void:
	log.append([action,value,seq,token])

func _initialize() -> void:
	var clock := ClockSync.new()
	var ok := clock.observe(1000,1550,1553,1103)
	ok = ok and not clock.observe(980,1500,1500,1100)
	ok = ok and clock.observe(1200,1752,1752,1300) and clock.peer_time(1400)==1900
	var stream := Inputs.new()
	var first := stream.capture(4,clock.peer_time(1400),"pedal",1000)
	var second := stream.capture(4,1910,"pedal",0)
	stream.enqueue(second,4,1945,clock.delay())
	stream.enqueue(first,4,1948,clock.delay())
	for i in 10:
		stream.enqueue(first,4,1949,clock.delay())
	stream.drain(1949,119,record)
	ok = ok and log.is_empty()
	stream.drain(1951,120,record)
	print("rtt=",clock.rtt," offset=",clock.offset," ",JSON.stringify(stream.trace))
	stream.drain(1968,121,record)
	ok = ok and not stream.enqueue(first,4,1970,0) and not stream.enqueue(second,5,1970,0)
	ok = ok and not stream.enqueue(stream.capture(4,1000),4,2000,0)
	ok = ok and not stream.enqueue(stream.capture(4,2100),4,2000,0)
	print(log)
	ok = ok and log==[["pedal",1000,1,4],["pedal",0,2,4]]
	quit(0 if ok else 1)
