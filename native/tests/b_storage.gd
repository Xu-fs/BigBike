extends SceneTree
const Store = preload("res://ride/profile_store.gd")
const Profile = preload("res://ride/player_profile.gd")
const Events = preload("res://ride/ride_events.gd")
const MAIN := "player-profile.json"
var failed := false
var base: String
var docs: Array[Dictionary] = []

class SlowDisk extends Store:
	var started := Semaphore.new()
	var resume := Semaphore.new()
	var block := true
	var fail := false

	func _replace(temp: String, target: String) -> Error:
		if target.ends_with(MAIN):
			if block:
				started.post()
				var until := Time.get_ticks_msec() + 5000
				while not resume.try_wait() and Time.get_ticks_msec() < until:
					OS.delay_msec(1)
				block = false
			if fail:
				return ERR_FILE_CANT_WRITE
		return super._replace(temp, target)

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		failed = true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var qa := OS.get_environment("BB_QA_DIR")
	if not qa.is_absolute_path():
		check(false, "requires BB_QA_DIR")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "--hold" and args[1].is_valid_int():
		hold(qa.path_join("b-storage-" + args[1]).path_join("lock"))
		return
	base = qa.path_join("b-storage-%d" % OS.get_process_id())
	if DirAccess.make_dir_absolute(base) != OK:
		check(false, "fresh test directory")
		quit(1)
		return
	var profile := Profile.new()
	var events := Events.new()
	events.begin({})
	var head := events.summary()
	docs.append(profile.snapshot())
	for i in 8:
		head.tick = i * 60
		check(profile.apply_summary(head, 0), "snapshot fixture")
		docs.append(profile.snapshot())
	await test_atomic_profile_and_compatibility()
	test_failed_queue()
	test_damaged_favorite()
	test_damage()
	test_mixed_case()
	test_invalid_checksum_type()
	test_owner()
	await test_process_lock()
	if not failed:
		print("PASS b_storage")
	quit(int(failed))

func write(path: String, data: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	check(f != null and f.store_string(data), "fixture write")
	if f:
		f.close()

func read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func backup(path: String, revision: int) -> String:
	return path.path_join("player-profile.%d.json" % revision)

func backups(path: String) -> Array:
	var result := []
	for file in DirAccess.get_files_at(path):
		if file.begins_with("player-profile.") and file.ends_with(".json") and file != MAIN:
			result.append(int(file.get_slice(".", 1)))
	result.sort()
	result.reverse()
	return result

func test_atomic_profile_and_compatibility() -> void:
	var path := base.path_join("atomic")
	var main := path.path_join(MAIN)
	var store := SlowDisk.new()
	check(store.open_root(path) == OK and store.load_latest() == docs[0], "fresh")
	var results := []
	store.saved.connect(func(rev, err, elapsed):
		check(OS.get_thread_caller_id() == OS.get_main_thread_id() and elapsed > 0, "main thread")
		results.append([rev, err]))
	for rev in range(1,6):
		var snap := docs[rev].duplicate(true)
		store.enqueue(snap, {})
		snap.cursor.ticks = -1
	var until := Time.get_ticks_msec() + 4000
	while not store.started.try_wait() and Time.get_ticks_msec() < until:
		await physics_frame
	var frames := Engine.get_physics_frames()
	for i in 4:
		await physics_frame
	check(Engine.get_physics_frames() >= frames + 4 and store.is_dirty()
		and results.is_empty() and read(main).is_empty(), "physics moves while blocked")
	store.resume.post()
	check(store.drain() == OK and store.load_latest() == docs[5], "queue deep copies")
	check(results == [[1,OK],[2,OK],[3,OK],[4,OK],[5,OK]], "ordered signals")
	check(backups(path) == [4,3,2], "three backups")
	var before := read(main)
	store.fail = true
	store.enqueue(docs[6], {})
	check(store.drain() == ERR_FILE_CANT_WRITE and store.is_dirty() and read(main) == before,
		"dirty after failure")
	check(backups(path) == [4,3,2], "failed replace keeps previous backups")
	store.fail = false
	store.enqueue(docs[6], {})
	check(store.drain() == OK and store.load_latest() == docs[6] and not store.is_dirty(),
		"retry latest snapshot")
	store.enqueue(docs[5], {})
	store.enqueue(docs[7], {})
	store.enqueue(docs[8], {})
	store.close()
	await process_frame
	check(results.slice(5) == [[6,ERR_FILE_CANT_WRITE],[6,OK],[7,OK],[8,OK]], "close drains once")
	check(store.open_root(path) == OK and store.load_latest() == docs[8], "reopen")
	store.close()
	print("queue revisions 1..8, retry 6, physics advanced during blocked replacement")

func test_failed_queue() -> void:
	var path := base.path_join("queue")
	var store := SlowDisk.new()
	check(store.open_root(path) == OK, "queue open")
	store.fail = true
	store.block = false
	var results := []
	store.saved.connect(func(rev, err, _elapsed): results.append([rev,err]))
	store.enqueue(docs[1], {})
	check(store.drain() == ERR_FILE_CANT_WRITE and store.drain() == ERR_FILE_CANT_WRITE,
		"drain does not retry")
	store.fail = false
	store.enqueue(docs[2], {})
	check(store.drain() == OK and results == [[1,ERR_FILE_CANT_WRITE],[1,OK],[2,OK]],
		"keep failed job before new revision")
	store.fail = true
	store.enqueue(docs[3], {})
	store.close()
	check(store.is_dirty() and results.size() == 4 and results.back() == [3,ERR_FILE_CANT_WRITE],
		"exit reports failure once")
	check(store.open_root(path) == OK and store.load_latest() == docs[2], "exit releases lock")
	store.close()

func test_damaged_favorite() -> void:
	var path := base.path_join("favorite")
	var store := SlowDisk.new()
	store.block = false
	check(store.open_root(path) == OK, "damaged favorite open")
	var id: String = docs[1].cursor.run_id
	store.enqueue(docs[1], {"run_id":id,"revision":1,"summary":{"run_id":id,"status":"active","seq":1,"tick":0}})
	check(store.drain() == OK, "favorite fixture")
	var summary := path.path_join("ride-history").path_join(id).path_join("summary.json")
	var before := read(summary)
	write(summary, "corrupt")
	check(store.set_favorite(id,true) == ERR_INVALID_DATA and store.is_dirty(), "damaged favorite")
	var results := []
	store.saved.connect(func(rev, err, _elapsed): results.append([rev,err]))
	store.fail = true
	store.enqueue(docs[2],{})
	check(store.drain() == ERR_FILE_CANT_WRITE, "independent save failure")
	store.fail = false
	store.enqueue(docs[3],{})
	check(store.drain() == OK and results == [[2,ERR_FILE_CANT_WRITE],[2,OK],[3,OK]], "profile retry order despite damaged favorite")
	check(store.load_latest() == docs[3] and read(summary) == "corrupt", "profile saved while favorite unresolved")
	write(summary,before)
	check(store.set_favorite(id,true) == OK and not store.is_dirty(), "repair then retry favorite")
	store.close()

func seed_profile(path: String) -> void:
	var store := Store.new()
	check(store.open_root(path) == OK, "seed")
	for rev in range(1,6):
		store.enqueue(docs[rev], {})
	store.close()
	check(backups(path) == [4,3,2], "seed order")

func test_damage() -> void:
	var store := Store.new()
	var path := base.path_join("damage")
	var main := path.path_join(MAIN)
	seed_profile(path)
	write(main, "{bad")
	check(store.open_root(path) == OK and store.load_latest() == docs[4], "newest valid")
	store.enqueue(docs[5], {})
	store.close()
	var kept := false
	for file in DirAccess.get_files_at(path):
		if file.begins_with(MAIN + ".bad-") and read(path.path_join(file)) == "{bad":
			kept = true
	check(kept, "keep original")
	for file in [main, backup(path,4)]:
		var altered: Dictionary = JSON.parse_string(read(file))
		altered.cursor.seq += 1
		write(file, JSON.stringify(altered))
	check(store.open_root(path) == OK and store.load_latest() == docs[3], "checksum both")
	store.close()
	for rev in [2,3]:
		write(backup(path,rev), "{}")
	var before := read(main)
	check(store.open_root(path) == ERR_INVALID_DATA and store.load_latest().is_empty(), "no valid copy")
	store.enqueue(docs[6], {})
	check(store.drain() != OK and read(main) == before, "keep all bad")
	store.close()
	path = base.path_join("future")
	main = path.path_join(MAIN)
	seed_profile(path)
	for file in [backup(path,2), main]:
		var original := read(file)
		var future := JSON.stringify({"version":2})
		write(file, future)
		check(store.open_root(path) == ERR_UNAVAILABLE, "future stops writes")
		store.enqueue(docs[6], {})
		store.close()
		check(read(file) == future, "never downgrade")
		write(file, original)
	check(store.open_root(path) == OK, "before external change")
	write(main, '{"version":2}')
	store.enqueue(docs[6], {})
	check(store.drain() == ERR_UNAVAILABLE and read(main) == '{"version":2}', "runtime newer")
	store.close()
	path = base.path_join("changed")
	main = path.path_join(MAIN)
	check(store.open_root(path) == OK, "before corruption")
	write(main, "broken")
	store.enqueue(docs[1], {})
	check(store.drain() == ERR_INVALID_DATA and read(main) == "broken", "runtime no valid copy")
	store.close()
	print("backup [4,3,2], recovered 4 then 3, all corrupt and future read-only")

func test_mixed_case() -> void:
	for name in ["Player-Profile.json", "Player-Profile.2.JSON"]:
		var path := base.path_join("case-" + name)
		check(DirAccess.make_dir_absolute(path) == OK, "case directory")
		var file := path.path_join(name)
		write(file, '{"version":2}')
		var store := Store.new()
		check(store.open_root(path) == ERR_UNAVAILABLE, "mixed case future " + name)
		store.enqueue(docs[6], {})
		store.close()
		check(read(file) == '{"version":2}', "mixed case keep future")
	var path := base.path_join("case-damage")
	seed_profile(path)
	check(DirAccess.remove_absolute(path.path_join(MAIN)) == OK, "case remove")
	write(path.path_join("Player-Profile.json"), "broken")
	var store := Store.new()
	check(store.open_root(path) == OK and store.load_latest() == docs[4], "mixed case recover")
	store.enqueue(docs[5], {})
	store.close()
	var kept := false
	for name in DirAccess.get_files_at(path):
		if name.to_lower().begins_with(MAIN + ".bad-") and read(path.path_join(name)) == "broken":
			kept = true
	check(kept, "mixed case keep original")

func test_invalid_checksum_type() -> void:
	var path := base.path_join("checksum")
	seed_profile(path)
	var store := Store.new()
	for item in [[path.path_join(MAIN), 42], [backup(path,4), {}]]:
		var doc: Dictionary = JSON.parse_string(read(item[0]))
		doc.checksum = item[1]
		write(item[0], JSON.stringify(doc))
	check(store.open_root(path) == OK and store.load_latest() == docs[3], "invalid checksum types")
	store.close()

func test_owner() -> void:
	var path := base.path_join("owner")
	var a := Store.new()
	var b := Store.new()
	check(a.open_root(path) == OK and b.open_root(path) != OK, "same PID")
	b.close()
	check(b.open_root(path) != OK, "close cannot unlock another")
	a.close()
	var lock := path.path_join("player-profile.lock")
	check(DirAccess.make_dir_absolute(lock) == OK, "orphan")
	check(a.open_root(path) != OK and DirAccess.dir_exists_absolute(lock), "unknown owner preserved")
	a.close()

func hold(path: String) -> void:
	var store := Store.new()
	if store.open_root(path) == OK:
		write(path.path_join("ready"), str(OS.get_process_id()))
		OS.delay_msec(15000)
		store.close()
	quit(1)

func test_process_lock() -> void:
	var path := base.path_join("lock")
	var ready := path.path_join("ready")
	var main := path.path_join(MAIN)
	seed_profile(path)
	var before := read(main)
	var stale := SlowDisk.new()
	check(stale.open_root(path) == OK, "first writer")
	stale.enqueue(docs[6], {})
	var deadline := Time.get_ticks_msec() + 2500
	while not stale.started.try_wait() and Time.get_ticks_msec() < deadline:
		await physics_frame
	check(Time.get_ticks_msec() < deadline, "paused before replacement")
	check(DirAccess.rename_absolute(path.path_join("player-profile.lock"),
		path.path_join("old.lock")) == OK, "simulate lost lock")
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path",
		ProjectSettings.globalize_path("res://"), "--log-file", base.path_join("holder.log"),
		"--script", "res://tests/b_storage.gd", "--", "--hold", str(OS.get_process_id())])
	var until := Time.get_ticks_msec() + 8000
	while pid > 0 and read(ready) != str(pid) and Time.get_ticks_msec() < until:
		OS.delay_msec(2)
		await physics_frame
	if pid <= 0 or read(ready) != str(pid):
		check(false, "child ready")
		stale.resume.post()
		stale.close()
		return
	stale.resume.post()
	check(stale.drain() == ERR_ALREADY_IN_USE and read(main) == before,
		"stale writer cannot publish")
	stale.close()
	var store := Store.new()
	check(store.open_root(path) != OK, "single writer")
	store.enqueue(docs[6], {})
	store.close()
	check(read(main) == before, "first content unchanged")
	check(OS.kill(pid) == OK, "simulate crash")
	until = Time.get_ticks_msec() + 5000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < until:
		OS.delay_msec(2)
		await physics_frame
	check(not OS.is_process_running(pid) and store.open_root(path) == OK
		and store.load_latest() == docs[5], "exclusive takeover")
	store.close()
	print("holder ", pid, " refused second open, recovered after exit")
