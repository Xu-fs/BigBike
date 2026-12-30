extends SceneTree
const Room = preload("res://session.gd")
const Trial = preload("res://levels/fork_trial.gd")
const Route = Trial.Route
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",label)

func _initialize() -> void:
	run.call_deferred()

func move(room: Room, id: StringName, s: float, back := false) -> String:
	var f := room.route.find(id).sample(s)
	var bike := room.bike
	bike.position = f.center+f.up*bike.cfg.center_height
	bike.basis = Basis.looking_at(-f.forward if back else f.forward, f.up)
	bike.loads.fill(400)
	return room.run.advance(bike)

func ride(room: Room, id: StringName, start: int, stop: int) -> void:
	for s in range(start,stop):
		check(move(room,id,s).is_empty(),"ride %s at %d" % [id,s])

func run() -> void:
	var invalid := Trial.build()
	invalid.find(&"ridge").successors.assign([&"not_here"])
	check(not invalid.validate(), "missing link")
	invalid = Trial.build()
	invalid.find(&"runout").successors.assign([&"approach"])
	check(not invalid.validate(), "back edge")
	var route := Trial.build()
	check(route.validate(), "valid course")
	var alt := Trial.build()
	alt.find(&"ridge").width += 1
	check(route.signature() != alt.signature(), "geometry in handshake")
	alt = Trial.build()
	alt.find(&"cut").successors.clear()
	check(route.signature() != alt.signature(), "links in handshake")
	for branch in [&"ridge", &"cut"]:
		var host := Room.new()
		host.route = route
		root.add_child(host)
		host.server = true
		host.state = Room.State.RUNNING
		host.seats.assign([1,2])
		host.spawn("start")
		check(move(host,&"runout",6) == "miss" and not host.run.finished, "skip prevention")
		host.spawn("miss")
		ride(host,&"approach",2,19)
		ride(host,branch,1,4)
		check(move(host,branch,4.2,true) == "miss" and host.run.checkpoint == 0, "reverse gate")
		host.spawn("miss")
		ride(host,&"approach",2,19)
		ride(host,branch,1,8)
		check(host.run.checkpoint==1 and host.run.trail.current.segment_id==branch, "choice")
		var old := host.snapshot()
		var other := &"cut" if branch==&"ridge" else &"ridge"
		check(move(host,other,10) == "miss", "parallel road")
		host.spawn("reset")
		var here := host.snapshot()
		check(here.trail.segment == branch and here.trail.s == 4 and here.speed == 0, "safe spawn")
		check(here.position.distance_to(route.find(branch).sample(4).center) < 0.001, "contact point")
		ride(host,branch,4,ceili(route.find(branch).length_m())+1)
		ride(host,&"runout",1,8)
		check(host.run.checkpoint == 2 and host.run.trail.current.segment_id == &"runout", "merge")
		host._pause()
		var guest := Room.new()
		guest.route = route
		root.add_child(guest)
		guest.state = Room.State.CONNECTING
		guest._begin(false,"127.0.0.1")
		guest._sync(2,[1,2],[false,false],[false,false],0,0,0,host.attempt,2,true)
		guest._restore(host.sample)
		check(guest.sample.trail == host.sample.trail and guest.sample.cp==2, "restore merged branch")
		host._resume()
		host.state = Room.State.RUNNING
		guest._sync(4,[1,2],[true,true],[false,false],0,0,0,host.attempt,2)
		guest._critical(33,"finish",old)
		check(guest.settlements==0,"old finish")
		ride(host,&"runout",8,23)
		var end := host.snapshot()
		check(end.done and end.trail.path==[&"approach",branch,&"runout"],"finish path")
		guest._critical(34,"finish",end)
		guest._critical(34,"finish",end)
		check(guest.settlements==1 and guest.sample.trail==end.trail,"one settlement")
		var saved: Dictionary = JSON.parse_string(JSON.stringify(Room.ProgressStore.summary(end)))
		check(saved.trail.path[1] == String(branch) and saved.trail.forward.size()==3,"save branch")
		print("BRANCH ", branch, " metres=", end.meters, " checkpoint=", end.cp, " path=", end.trail.path)
		guest.free()
		host.free()
	print("branch checks finished")
	quit(int(failed))
