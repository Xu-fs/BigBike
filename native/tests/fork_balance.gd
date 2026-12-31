extends "res://tests/forest_obstacles.gd"
## Paired fixed-step samples. Input policies stand in for timing, not human players.

const Challenges = preload("res://levels/forest_bridge/forest_challenges.gd")

func run() -> void:
	await add_roads()
	var wins := 0
	for phase in range(0,Timber.PERIOD,110):
		var base := await pass_gate(phase,0)
		for trigger in [26,31,34]:
			var team := await pass_gate(phase,trigger)
			if trigger == 26 and team < base:
				wins += 1
			print("SAVING ",phase," ",trigger," ",base-team)
	check(wins > 0,"at least one gate phase benefits")
	for speed in [3.5,4.2,5.5]:
		await branch_case(&"creek", speed)
		await branch_case(Forest.SHORT, speed)
		await branch_case(Forest.SHORT, speed, true)
	for speed in [7.5,8.2,9.0]:
		await branch_case(Forest.SHORT, speed)
	print("fork balance checks finished")
	quit(int(failed))

func pass_gate(phase: int, trigger: int) -> int:
	var room := at_checkpoint(&"")
	room.run.timber_phase = phase
	var brake_at := -1
	var armed_at := -1
	for tick in 1800:
		var f := room.sample
		if f.trail.s > Timber.AT + 2 or f.attempt > 1:
			break
		if trigger and brake_at < 0 and f.trail.s >= trigger:
			brake_at = tick
		if armed_at < 0 and room.run.gate_relay.state == Room.CourseRun.Relay.ARMED:
			armed_at = tick
		for side in 2:
			var cmd := Line.command(f,side,room.layout,f.down[side])
			if brake_at >= 0 and tick < brake_at + 18:
				cmd.brake = 1
				cmd.pedal = 0
			for key in cmd:
				room.controls.apply(room.bike,side,side+1,key,cmd[key],tick)
		await physics_frame
	var row: Dictionary = room.run.stats.rows[4]
	var elapsed := room.run.ride_ticks
	print("WINDOW ",phase," ",trigger," ",elapsed," ",brake_at," ",armed_at," ",row.unlocks," ",row.gate_wait)
	check(room.sample.trail.s > Timber.AT and row.retries == 0,"gate must stay passable")
	check(row.windows == int(trigger > 0),"activation")
	if trigger == 26:
		check(row.unlocks == 1,"early cooperation")
	room.free()
	await physics_frame
	return elapsed

func branch_case(branch: StringName, pace: float, respond := false) -> void:
	var room := at_checkpoint(branch)
	var fail_at := -1
	var warning := -1
	var recovered := -1
	for tick in 6600:
		var f := room.sample
		if f.cp == 6 or f.attempt > 2:
			break
		if f.attempt == 2:
			if fail_at < 0:
				fail_at = tick
			if recovered < 0 and f.valid[0] > 0:
				recovered = tick - fail_at
		if respond and warning < 0 and Challenges.below_jump_target(f):
			warning = tick
		# Model a 600 ms reaction to the additional explicit speed warning.
		var target := 9.0 if fail_at >= 0 or (warning >= 0 and tick >= warning+36) else pace
		drive(room,tick,4.2 if branch == Forest.SHORT and f.trail.s > Forest.LIP else target)
		await physics_frame
	var row: Dictionary = room.run.stats.rows[5]
	print("COST ",branch," ",pace," ",row.ticks," ",row.last_m," ",fail_at," ",recovered," ",warning," ",row.causes)
	if respond:
		check(warning >= 0 and fail_at == -1,"respond to speed warning")
	check(room.sample.cp == 6,"branch must reach merge")
	if fail_at >= 0:
		check(row.causes == {"gap":1} and recovered in [1,2], "accept pedal after a gap failure")
	room.free()
	await physics_frame
