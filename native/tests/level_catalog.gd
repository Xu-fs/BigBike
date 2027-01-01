extends SceneTree
const Catalog = preload("res://levels/catalog.gd")
const Room = preload("res://session.gd")
const Line = preload("res://ride/riding_line.gd")
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ",message)

func run() -> void:
	check(Catalog.valid(),"level catalog")
	var probe := Room.new()
	probe.route = Catalog.Forest.build()
	root.add_child(probe)
	probe.state = Room.State.RUNNING
	probe.attempt = 3
	probe.transfer.epoch = 2
	probe.transfer.serial = 2
	probe.sample = {"done":true,"trail":{"route":Catalog.Forest.ID,"segment":&"summit","last":true}}
	check(probe.other_course() == Catalog.SECOND, "authority picks next")
	probe.transfer._start(Catalog.SECOND)
	check(not probe.transfer._configure(999), "version mismatch")
	probe.transfer._clear()
	probe.transfer._prepare(2,3,Catalog.SECOND,1,"")
	probe.transfer._prepare(3,2,Catalog.SECOND,1,"")
	check(not probe.transfer.busy(),"stale prepare")
	probe.run.trial = true
	check(probe.other_course().is_empty(),"trial does not grant transfer")
	probe.free()
	for invalid in [{"id":Catalog.START},{"next":&"unknown"},{"next":Catalog.START},
			{"scene":"res://missing.tscn"},{"version":0}]:
		var items := Catalog.ENTRIES.duplicate(true)
		items[1].merge(invalid,true)
		check(not Catalog.valid(items),"invalid catalog "+str(invalid.keys()))
	var bad := Catalog.Ridge.build()
	bad.segments[2].gap = Vector2(3,7)
	check(not bad.validate(),"checkpoint in gap")
	bad = Catalog.Ridge.build()
	bad.segments[1].successors.assign([&"lost"])
	check(not bad.validate(),"missing segment")
	var success := {"done":true,"trail":{"route":Catalog.Forest.ID,"segment":&"summit","last":true}}
	check(Catalog.next_level(Catalog.START,success,false)==Catalog.SECOND,"forest unlocks ridge")
	check(Catalog.next_level(Catalog.START,success,true).is_empty(),"trial cannot unlock")
	for item in Catalog.ENTRIES:
		var route := Catalog.build(item.id)
		check(Catalog.checkpoints(route).size()==route.segments.size(),"spawns")
		var game = load(item.scene).instantiate()
		root.add_child(game)
		check(game.room.route.signature()==route.signature(),"authority route")
		check(game.get_node("Trail").route.signature()==route.signature(),"render route")
		game.free()
	change_scene_to_file(Catalog.entry(Catalog.SECOND).scene)
	await scene_changed
	var room: Room = current_scene.room
	room.records.path = ""
	room.start_practice()
	room.act("ready",1)
	for i in 3:
		room.tick_at = 0
		room._process(0)
	var previous := {}
	var wet := false
	for i in 5400:
		var f := room.sample
		if f.done or f.attempt>1:
			break
		if f.trail.segment==&"boardwalk" and f.surface==2:
			wet = true
		var cmd := Line.command(f,0,room.layout,previous.get("pedal",0)>0)
		for action in cmd:
			if previous.get(action,0)!=cmd[action]:
				room.act(action,cmd[action])
		previous = cmd
		await physics_frame
	var end := room.sample
	check(wet and end.done and end.cp==3 and end.attempt==1,"wet ridge completed")
	check(Catalog.next_level(Catalog.SECOND,end,false).is_empty(),"last route ends here")
	print("RIDGE cp=",end.cp," tick=",end.tick," wet=",wet," attempt=",end.attempt," done=",end.done)
	print("level catalog checks finished")
	quit(int(failed))
