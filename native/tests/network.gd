extends SceneTree
const Room = preload("res://session.gd")
const Play = Room.Playback
const SEED := 42861
var failed := false
var csv: FileAccess
var clip: Dictionary
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.add_child(Room.Bike.Course.new())
	clip = JSON.parse_string(FileAccess.get_file_as_string("res://tests/replays/pair.json"))
	csv = FileAccess.open(OS.get_environment("BB_CSV"),FileAccess.WRITE)
	csv.store_line("rtt_ms,jitter_ms,loss_pct,buffer_ms,hz,copies,host_leg,miss_L_pct,miss_R_pct,duplicates,median_ms,p95_ms,mean_correction_m,max_correction_m,payload_Bps,reordered")
	for rtt in [0,50,100,150]:
		for loss in [0,1,3]:
			for mode in [[50,30,3],[17,30,3],[50,20,3],[50,30,1]]:
				await replay(rtt,loss,mode,1)
			await replay(rtt,loss,[Play.BUFFER_MS,Play.HZ,Play.COPIES],2)
	csv.close()
	print("network seed=",SEED," rows=60 failed=",failed)
	quit(int(failed))

func replay(rtt: int,loss: int,mode: Array,host_leg: int) -> void:
	await physics_frame
	rng.seed = SEED
	var room := Room.new()
	root.add_child(room)
	room.server = true
	room.state = Room.State.RUNNING
	room.seats.assign([host_leg,3-host_leg])
	room.bike = Room.Bike.new()
	room.add_child(room.bike)
	room.bike.place()
	room.set_physics_process(false)
	var sources := [Room.Inputs.new(),Room.Inputs.new()]
	var view := Play.new()
	view.clear(0)
	var uplink := []
	var downlink := []
	var times := [[],[]]
	var seen := [0,0]
	var stamps := [0,0]
	var delays := []
	var corrections := []
	var truth := []
	var jitter := 20 if loss else 0
	var traffic := 0
	var reordered := 0
	var dup := 0
	var highest := 0
	for tick in 630:
		var now := roundi(tick*1000.0/60)
		# Consume identical random draws per step for every configuration.
		var up_ms := maxi(0,rtt/2+rng.randi_range(-jitter,jitter))
		var down_ms := maxi(0,rtt/2+rng.randi_range(-jitter,jitter))
		var drop_up := rng.randf()*100 < loss
		var drop_down := rng.randf()*100 < loss
		var sent := false
		for event in clip.events:
			if tick>=576 or tick%int(clip.repeat)!=int(event[0]):
				continue
			var side := int(event[1])
			var idx := room.seats.find(side+1)
			var src: Room.Inputs = sources[idx]
			var p := src.capture(0,now,"pedal",int(event[2])*1000)
			if event[2]>0:
				times[side].append(now)
				stamps[side] = now
			if idx==0:
				room.streams[0].enqueue(p,0,now,rtt/2)
			else:
				sent = true
		if sent or tick%2==0:
			if not sent:
				sources[1].capture(0,now)
			var batch: Array = sources[1].history.slice(-int(mode[2]))
			traffic += var_to_bytes(batch).size()
			if not drop_up:
				uplink.append([now+up_ms,batch])
		for item in uplink.duplicate():
			if item[0]<=now:
				uplink.erase(item)
				var seq: int = item[1].back()[1]
				reordered += int(seq<highest)
				highest = maxi(highest,seq)
				for packet in item[1]:
					room.streams[1].enqueue(packet,0,now,rtt/2)
		for idx in 2:
			room.streams[idx].drain(now,tick,room._scheduled.bind(idx))
		var frame := room.snapshot()
		frame.stamp = now
		truth.append(frame.position)
		if tick%(60/int(mode[1]))==0:
			traffic += var_to_bytes(frame).size()
			if not drop_down:
				downlink.append([now+down_ms,frame])
		var observed := [frame.valid[host_leg-1],seen[2-host_leg]]
		for item in downlink.duplicate():
			if item[0]<=now:
				downlink.erase(item)
				if view.push(item[1]):
					observed[1] = item[1].valid[2-host_leg]
				else:
					reordered += 1
		for idx in 2:
			var side := room.seats[idx]-1
			if observed[idx]>seen[side]:
				delays.append(now-stamps[side])
				dup += maxi(0,observed[idx]-seen[side]-1)
				seen[side] = observed[idx]
		var target := now-rtt/2-int(mode[0])
		var pose := view.view(target)
		if target>=0 and not pose.is_empty():
			var pos: Vector3 = truth[roundi(target*0.06)]
			corrections.append(pos.distance_to(pose.position))
		await physics_frame
	delays.sort()
	for side in 2:
		dup += maxi(0,room.bike.crank.attempts[side]-times[side].size())
	if dup!=0 or delays.size()<2 or corrections.is_empty():
		failed = true
	else:
		var mean: float = corrections.reduce(func(a,b): return a+b,0.0)/corrections.size()
		csv.store_line("%d,%d,%d,%d,%d,%d,%d,%.2f,%.2f,%d,%d,%d,%.5f,%.5f,%d,%d" % [
			rtt,jitter,loss,mode[0],mode[1],mode[2],host_leg,
			100.0*(1.0-float(seen[0])/times[0].size()),100.0*(1.0-float(seen[1])/times[1].size()),
			dup,delays[ceili(delays.size()*0.5)-1],delays[ceili(delays.size()*0.95)-1],
			mean,corrections.max(),roundi(traffic/10.5),reordered])
	room.free()
