extends SceneTree
const History = preload("res://ride/history_store.gd")
const Store = preload("res://ride/profile_store.gd")
const Profile = preload("res://ride/player_profile.gd")
const Events = preload("res://ride/ride_events.gd")
const INDEX := "ride-history/index.json"
const MAIN := "player-profile.json"
var failed := false
var base: String

class Interrupted extends Store:
	var block := ""
	var blocked_run := ""
	var compact_only := false
	func _replace(temp: String, target: String) -> Error:
		if target.get_file() == block and (blocked_run.is_empty() or target.get_base_dir().get_file() == blocked_run) \
				and (not compact_only or FileAccess.get_file_as_string(temp).contains('"blocks":[]')):
			return ERR_FILE_CANT_WRITE
		return super._replace(temp, target)

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	var qa := OS.get_environment("BB_QA_DIR")
	base = qa.path_join("b-retention-%d" % OS.get_process_id())
	if not qa.is_absolute_path() or DirAccess.make_dir_absolute(base) != OK:
		check(false, "fresh BB_QA_DIR")
		quit(1)
		return
	test_interruptions()
	test_rollback()
	test_boundaries()
	test_favorite_isolation()
	test_trim_interruptions()
	test_protected_history()
	if not failed:
		print("PASS b_retention")
	quit(int(failed))

func read(path: String) -> Dictionary:
	if FileAccess.file_exists(path):
		return JSON.parse_string(FileAccess.get_file_as_string(path))
	return {}

func write(path: String, data: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	check(f != null and f.store_string(data), "fixture write")
	if f:
		f.close()

func runs(path: String) -> Dictionary:
	return read(path.path_join(INDEX)).get("runs", {})

func batch(profile: Profile, tick: int, finish := false, leg := 0, assist := 1) -> Dictionary:
	var events := Events.new()
	var rows := []
	events.recorded.connect(func(row): rows.append(row))
	events.begin({"config":"forest","practice":false,"mode":0,"assist":assist})
	check(profile.apply_summary(events.summary(), leg), "start")
	events.append(tick, "finish" if finish else "checkpoint", -1, {})
	var head := events.summary()
	check(profile.apply_summary(head, leg), "progress")
	return {"run_id":head.run_id,"revision":profile.snapshot().revision,"summary":head,
		"events":rows,"track":[{"run_id":head.run_id,"tick":12}],"path":["ridge"],"gaps":[]}

func test_interruptions() -> void:
	var path := base.path_join("retry")
	var store := Interrupted.new()
	var profile := Profile.new()
	var first := batch(profile, 36, true)
	var doc := profile.snapshot()
	check(store.open_root(path) == OK, "open retry")
	store.block = "index.json"
	store.enqueue(doc, first)
	check(store.drain() != OK and store.is_dirty() and read(path.path_join(MAIN)).get("revision") == 2, "post commit failure")
	store.block = ""
	store.enqueue(doc, first)
	check(store.drain() == OK and not store.is_dirty() and runs(path).size() == 1, "retry same job")
	var late := first.duplicate(true)
	late.events = []
	late.track[0].tick = 24
	late.gaps = [{"first":36,"last":36,"track":true}]
	store.enqueue(doc, late)
	store.enqueue(doc, late)
	check(store.drain() == OK, "late batch")
	var row: Dictionary = runs(path).get(first.run_id,{})
	check(row.get("blocks",[]).size() == 3 and row.get("gaps") == JSON.parse_string(JSON.stringify(late.gaps)), "immutable reuse")
	store.close()
	check(store.open_root(path) == OK, "restart late")
	late.erase("path")
	store.enqueue(doc,late)
	check(store.drain() == OK and runs(path)[first.run_id] == row, "repeat after restart keeps group and gaps")
	var second := batch(profile, 48, true)
	store.block = "summary.json"
	store.enqueue(profile.snapshot(), second)
	check(store.drain() != OK and read(path.path_join(MAIN)).revision == 4, "pending after commit")
	store.close()
	store.block = ""
	check(store.open_root(path) == OK and runs(path).size() == 2, "confirmed pending")
	check(store.load_latest() == profile.snapshot(), "no double growth")
	var third := batch(profile, 60, true)
	store.block = "index.json"
	store.enqueue(profile.snapshot(), third)
	check(store.drain() != OK, "interrupt index")
	store.close()
	store.block = ""
	check(store.open_root(path) == OK and runs(path).size() == 3 and store.load_latest() == profile.snapshot(), "index repair")
	var fourth := batch(profile, 72, true)
	store.block = MAIN
	store.enqueue(profile.snapshot(), fourth)
	check(store.drain() != OK and runs(path).size() == 3, "before commit")
	store.close()
	store.block = ""
	check(store.open_root(path) == OK and profile.restore(store.load_latest()) == OK, "restore committed")
	var fifth := batch(profile, 84, true)
	store.enqueue(profile.snapshot(), fifth)
	var sixth := batch(profile, 96, true)
	store.enqueue(profile.snapshot(), sixth)
	check(store.drain() == OK, "consecutive runs")
	store.close()
	check(store.open_root(path) == OK and runs(path).size() == 5 and not runs(path).has(fourth.run_id), "unrelated revision")
	store.close()

func test_rollback() -> void:
	var path := base.path_join("rollback")
	var store := Store.new()
	var profile := Profile.new()
	var active := batch(profile, 24)
	check(store.open_root(path) == OK, "open rollback")
	store.enqueue(profile.snapshot(), active)
	var end := active.duplicate(true)
	end.summary.status = "finished"
	end.summary.tick = 36
	end.revision += 1
	check(profile.apply_summary(end.summary,0), "finish")
	store.enqueue(profile.snapshot(), end)
	check(store.drain() == OK, "save finish")
	store.close()
	write(path.path_join(MAIN),"corrupt")
	check(store.open_root(path) == OK and profile.restore(store.load_latest()) == OK, "restore backup")
	check(runs(path).get(active.run_id,{}).get("summary") == JSON.parse_string(JSON.stringify(active.summary)), "backup history")
	active.reserved = true
	store.enqueue(profile.snapshot(), active)
	check(store.drain() == OK and runs(path)[active.run_id].reserved, "same revision after backup recovery")
	check(profile.close_incomplete(), "crash close")
	store.enqueue(profile.snapshot(), {"run_id":active.run_id,"revision":3,"summary":{}})
	var next := batch(profile, 24, true)
	store.enqueue(profile.snapshot(), next)
	check(store.drain() == OK and runs(path)[active.run_id].summary.status == "incomplete", "fresh run")
	store.close()
	check(store.open_root(path) == OK and store.load_latest().totals.finishes == 1 and runs(path).size() == 2, "rollback durable")
	store.close()

func test_boundaries() -> void:
	var path := base.path_join("boundary")
	var store := Store.new()
	var profile := Profile.new()
	var item := batch(profile,24,true,1,2)
	item.path = ["jump"]
	check(store.open_root(path) == OK, "open boundary")
	store.enqueue(profile.snapshot(),item)
	check(store.drain() == OK and runs(path)[item.run_id].group == "experience-v1/forest/coop/jump/1/2", "record group")
	check(store.set_favorite("../escape",true) != OK, "invalid id")
	store.close()
	var foreign := path.path_join("ride-history").path_join("f".repeat(32))
	check(DirAccess.make_dir_absolute(foreign) == OK, "foreign folder")
	write(foreign.path_join("pending.json"),"unrelated")
	write(foreign.path_join("summary.json"),History.encode_rows([{"run_id":"../escape","blocks":["../../player-profile.json"]}]))
	write(path.path_join(INDEX),"broken")
	check(store.open_root(path) == OK and runs(path).size() == 1, "reject foreign summary and replace broken index")
	check(FileAccess.file_exists(foreign.path_join("pending.json")), "preserve unrelated file")
	store.close()
	# Optional Windows junction fixture, rooted only inside this QA directory.
	var qa := base.get_base_dir()
	if DirAccess.dir_exists_absolute(qa.path_join("linked/ride-history")):
		check(store.open_root(qa.path_join("linked")) != OK, "reject linked history")
		store.close()
		check(not FileAccess.file_exists(qa.path_join("outside/index.json")), "link target untouched")
		print("checked history junction")

func intact(path: String, id: String) -> bool:
	var row: Dictionary = runs(path).get(id,{})
	if row.get("blocks",[]).is_empty():
		return false
	var dir := path.path_join("ride-history").path_join(id)
	for name in row.blocks:
		if not FileAccess.file_exists(dir.path_join(name)):
			return false
	return read(dir.path_join("summary.json")).get("rows",[{}])[0] == row

func test_favorite_isolation() -> void:
	var path := base.path_join("favorite")
	var store := Interrupted.new()
	var profile := Profile.new()
	var first := batch(profile, 72, true)
	check(store.open_root(path) == OK, "open favorite")
	store.enqueue(profile.snapshot(),first)
	check(store.drain() == OK, "initial finish")
	store.block = "summary.json"
	store.blocked_run = first.run_id
	check(store.set_favorite(first.run_id,true) == ERR_FILE_CANT_WRITE and store.is_dirty(), "persistent favorite failure")
	var results := []
	store.saved.connect(func(rev, err, _elapsed): results.append([rev,err]))
	var second := batch(profile, 48, true)
	store.enqueue(profile.snapshot(),second)
	var third := batch(profile, 24, true)
	store.enqueue(profile.snapshot(),third)
	check(store.drain() == OK and results == [[4,OK],[6,OK]] and store.load_latest() == profile.snapshot(), "saves bypass failed favorite")
	check(store.set_favorite(second.run_id,true) == OK and store.is_dirty(), "other favorite independent")
	check(store.retry_favorite(first.run_id) == ERR_FILE_CANT_WRITE and store.is_dirty(), "retry still blocked")
	store.block = ""
	check(store.retry_favorite(first.run_id) == OK and not store.is_dirty(), "retry after later saves")
	store.close()
	check(store.open_root(path) == OK and store.load_latest().totals.finishes == 3 and runs(path).size() == 3 \
		and runs(path)[first.run_id].favorite and runs(path)[second.run_id].favorite, "favorite and finishes durable")
	store.close()

func test_trim_interruptions() -> void:
	var path := base.path_join("trim")
	var store := Interrupted.new()
	var profile := Profile.new()
	check(store.open_root(path) == OK, "open trim")
	var favorite := ""
	for i in 32:
		var item := batch(profile, 12 * (i+1), true)
		store.enqueue(profile.snapshot(),item)
		if i == 1:
			favorite = item.run_id
			check(store.set_favorite(favorite,true) == OK, "star oldest ordinary detail")
	check(store.drain() == OK and intact(path,favorite), "full ordinary quota")
	store.compact_only = true
	for target in ["summary.json","index.json"]:
		store.block = target
		check(store.set_favorite(favorite,false) != OK and store.is_dirty(), "failed trim retained " + target)
		check(intact(path,favorite) and runs(path)[favorite].favorite, "failed trim intact " + target)
		store.block = ""
		check(store.set_favorite(favorite,true) == OK and intact(path,favorite), "restar after failure " + target)
	store.close()
	check(store.open_root(path) == OK and intact(path,favorite), "restart keeps protected blocks")
	check(store.set_favorite(favorite,false) == OK and runs(path)[favorite].blocks.is_empty(), "release after retry")
	store.close()

func test_protected_history() -> void:
	var path := base.path_join("limits")
	var store := Store.new()
	var profile := Profile.new()
	check(store.open_root(path) == OK, "open limits")
	var best := batch(profile, 36, true)
	var favorite := batch(profile, 60, true)
	var reserved := batch(profile, 72, true)
	var triple := batch(profile, 24, true, 1)
	var ids := [best.run_id,favorite.run_id,reserved.run_id,triple.run_id]
	# Install a full catalog directly. Avoid timing 505 worker fsync/index cycles.
	for i in 505:
		var item: Dictionary = [best,favorite,reserved,triple][i] if i < 4 else batch(profile, 120, true)
		if i >= 4:
			ids.append(item.run_id)
		var id: String = item.run_id
		var dir := path.path_join("ride-history").path_join(id)
		check(DirAccess.make_dir_recursive_absolute(dir) == OK, "fixture directory")
		var names := []
		if i < 36 and i != 4:
			var data := JSON.stringify(item.events)
			var name := "events-1-2-" + data.sha256_text() + ".json"
			write(dir.path_join(name),data)
			names.append(name)
		var row := {"run_id":id,"revision":item.revision,"summary":item.summary,"local_leg":int(i == 3),
			"group":"experience-v1/forest/coop/ridge/%d/1" % int(i == 3),"blocks":names,
			"favorite":i in [1,3],"reserved":i in [2,3],"gaps":[],"profile":"a".repeat(64)}
		write(dir.path_join("summary.json"),History.encode_rows([row]))
	var foreign := path.path_join("ride-history").path_join(ids[4]).path_join("events-1-2.json")
	write(foreign, "foreign")
	batch(profile, 120, true)
	store.enqueue(profile.snapshot(), {})
	check(store.drain() == OK, "fixture snapshot")
	store.close()
	check(store.open_root(path) == OK, "rebuild limits")
	var all := runs(path)
	check(all.size() == 504 and not all.has(ids[4]) and all.has(ids[5]), "500 ordinary summaries")
	var details := 0
	for id in all:
		if id not in ids.slice(0,4) and not all[id].blocks.is_empty():
			details += 1
	check(details == 30, "30 ordinary details")
	check(DirAccess.get_files_at(path.path_join("ride-history").path_join(ids[5])) == PackedStringArray(["summary.json"]), "trim physical detail")
	for id in ids.slice(0,4):
		check(all.has(id) and not all[id].blocks.is_empty(), "protected detail")
	check(FileAccess.get_file_as_string(foreign) == "foreign" and store.load_latest() == profile.snapshot(), "foreign and totals")
	check(store.set_favorite(triple.run_id,false) == OK and runs(path).has(triple.run_id), "unstarred best")
	check(store.set_favorite(best.run_id,true) == OK, "star")
	var fast := batch(profile, 12, true)
	store.enqueue(profile.snapshot(), fast)
	check(store.drain() == OK and runs(path).has(best.run_id) and runs(path).has(fast.run_id), "old best favorite")
	check(store.set_favorite(best.run_id,false) == OK and intact(path,best.run_id), "backup protects former best")
	store.close()
	write(path.path_join(MAIN),"corrupt")
	check(store.open_root(path) == OK and profile.restore(store.load_latest()) == OK, "restore earlier best")
	check(intact(path,best.run_id) and not runs(path).has(fast.run_id), "rollback restores best with blocks")
	fast = batch(profile, 12, true)
	store.enqueue(profile.snapshot(),fast)
	for i in 3:
		check(store.drain() == OK and intact(path,best.run_id), "still recoverable %d" % i)
		batch(profile, 120, true)
		store.enqueue(profile.snapshot(),{})
	check(store.drain() == OK and not runs(path).has(best.run_id), "release former best after backup rotation")
	store.close()
