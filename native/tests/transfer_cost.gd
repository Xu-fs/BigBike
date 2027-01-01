extends SceneTree
## Cold and repeated construction of the real scene and inactive transfer worlds.
const Catalog = preload("res://levels/catalog.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var started := Time.get_ticks_usec()
	change_scene_to_file(Catalog.entry(Catalog.START).scene)
	await scene_changed
	var game := current_scene
	print("COLD forest_us=",Time.get_ticks_usec()-started)
	var room: Node = game.room
	for id in [Catalog.SECOND,Catalog.START,Catalog.SECOND,Catalog.START]:
		var move: Node = room.transfer
		move._start(id)
		if not move._configure(Catalog.entry(id).version):
			quit(1)
			return
		# No network peer. Hold publication until the test commits the staging world.
		room.server = true
		room.dedicated = true
		move.serial += 1
		move._build(move._generation)
		if not move.loaded:
			quit(2)
			return
		print("BUILD ",id," us=",move.build_us," static_peak=",Performance.get_monitor(Performance.MEMORY_STATIC_MAX))
		move._commit(move.serial)
		room.state = room.State.HOME
		room.changed.emit()
		await process_frame
		if game.get_node("Trail").route != room.route or game.find_children("Rider","",true,false).size()!=1:
			quit(3)
			return
	print("transfer cost checks finished")
	quit()
