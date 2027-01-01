extends RefCounted
## One caller on the main thread. Always close before dropping the store.
## A failed profile save stays first. Failed favorites wait separately by run.
signal saved(revision: int, error: int, elapsed_usec: int)

const Profile = preload("res://ride/player_profile.gd")
const History = preload("res://ride/history_store.gd")
const MAIN := "player-profile.json"
const BACKUP := "player-profile.%d.json"
const LOCK := "player-profile.lock"
const KEEP := 3

var _root := ""
var _owner := ""
var _thread := Thread.new()
var _mutex := Mutex.new()
var _wake := Semaphore.new()
var _done := Semaphore.new()
var _queue: Array[Dictionary] = []
var _favorite_retries := {}
var _results: Array[Array] = []
var _latest := {}
var _history: History
var _error := ERR_UNCONFIGURED
var _busy := false
var _waiting := false
var _stop := false

func open_root(path: String) -> Error:
	if _thread.is_started():
		return ERR_ALREADY_IN_USE
	_latest = {}
	_queue.clear()
	_favorite_retries.clear()
	_stop = false
	if not path.is_absolute_path():
		_error = ERR_INVALID_PARAMETER
		return _error
	_root = ProjectSettings.globalize_path(path)
	_error = _acquire()
	if _error != OK:
		return _error
	_error = _scan()
	if _error == OK:
		_error = _thread.start(_worker)
	if _error != OK:
		_release()
	return _error

func load_latest() -> Dictionary:
	_mutex.lock()
	var copy := _latest.duplicate(true)
	_mutex.unlock()
	return copy

func is_dirty() -> bool:
	_mutex.lock()
	var pending := not _queue.is_empty() or not _favorite_retries.is_empty()
	_mutex.unlock()
	return pending

func enqueue(doc: Dictionary, history: Dictionary) -> void:
	if not _thread.is_started() or _stop:
		return
	var profile := Profile.new()
	var err := profile.restore(doc)
	if err != OK:
		saved.emit(int(doc.get("revision", -1)) if doc.get("revision") is int else -1, err, 0)
		return
	var job := {"doc":profile.snapshot(), "history":history.duplicate(true)}
	_mutex.lock()
	var last: Dictionary = _latest if _queue.is_empty() else _queue.back().doc
	var extra: bool = not history.is_empty() and job.doc == last and (_queue.is_empty() or _queue.back() != job)
	if (job.doc.revision > last.revision or extra) and _error != ERR_UNAVAILABLE:
		_queue.append(job)
	if not _busy and not _queue.is_empty() and _error != ERR_UNAVAILABLE:
		_busy = true
		_wake.post()
	_mutex.unlock()

## Synchronous maintenance is serialized with autosaves. No profile revision
## is consumed and no saved notification is issued for a favorite toggle.
func set_favorite(run_id: String, enabled: bool) -> Error:
	if not _thread.is_started() or _stop:
		return ERR_UNCONFIGURED
	var err := drain()
	_mutex.lock()
	if not _queue.is_empty():
		_mutex.unlock()
		return err if err != OK else ERR_BUSY
	_queue.append({"doc":_latest, "favorite":run_id, "enabled":enabled})
	_busy = true
	_wake.post()
	_mutex.unlock()
	return drain()

func retry_favorite(run_id: String) -> Error:
	_mutex.lock()
	var enabled: Variant = _favorite_retries.get(run_id)
	_mutex.unlock()
	if enabled == null:
		return ERR_DOES_NOT_EXIST
	return set_favorite(run_id,enabled)

## Wait for one attempt. Never spin on an unwritable filesystem.
func drain() -> Error:
	_mutex.lock()
	var wait_needed := _busy
	_waiting = wait_needed
	_mutex.unlock()
	if wait_needed:
		_done.wait()
	_mutex.lock()
	var err := _error
	_mutex.unlock()
	_dispatch()
	return err

func close() -> void:
	if not _thread.is_started():
		return
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	_wake.post()
	_thread.wait_to_finish()
	_release()
	_dispatch()

func _worker() -> void:
	while true:
		_wake.wait()
		_mutex.lock()
		if not _busy and _stop:
			_mutex.unlock()
			return
		while _busy:
			var job := _queue.front() as Dictionary
			_mutex.unlock()
			var started := Time.get_ticks_usec()
			var toggle := job.has("favorite")
			var err := _history.set_favorite(job.favorite, job.enabled) if toggle else _save(job.doc, job.history)
			_mutex.lock()
			if toggle:
				_queue.pop_front()
				if err == OK or err == ERR_DOES_NOT_EXIST:
					_favorite_retries.erase(job.favorite)
				else:
					_favorite_retries[job.favorite] = job.enabled
			else:
				_results.append([job.doc.revision, err, Time.get_ticks_usec() - started])
				_dispatch.call_deferred()
				if err == OK:
					_latest = job.doc
					_queue.pop_front()
			_error = err
			_busy = (toggle or err == OK) and not _queue.is_empty()
		if _waiting:
			_waiting = false
			_done.post()
		_mutex.unlock()

func _dispatch() -> void:
	_mutex.lock()
	var results := _results
	_results = []
	_mutex.unlock()
	for item in results:
		saved.emit(item[0], item[1], item[2])

## Only the contender that removes the exact dead owner's unique marker
## may remove the empty directory. A losing contender cannot unlink a new lock.
static func owner_alive(pid: int) -> bool:
	if pid == OS.get_process_id():
		return true
	if OS.get_name() in ["macOS", "Linux"]:
		# Godot uses waitpid on Unix. The writer normally isn't our child.
		# Unknown exit status or an unavailable ps must leave its lock alone.
		var output := []
		var code := OS.execute("/bin/ps", ["-p", str(pid), "-o", "pid="], output, true)
		return code != 1 or not "".join(output).strip_edges().is_empty()
	return OS.is_process_running(pid)

func _acquire() -> Error:
	var err := DirAccess.make_dir_recursive_absolute(_root)
	if err != OK:
		return err
	var lock := _root.path_join(LOCK)
	if DirAccess.make_dir_absolute(lock) != OK:
		var parent := DirAccess.open(_root)
		if not parent or parent.is_link(LOCK):
			return ERR_ALREADY_IN_USE
		var dir := DirAccess.open(lock)
		if not dir:
			return ERR_CANT_OPEN
		dir.include_hidden = true
		var files := dir.get_files()
		if files.size() != 1 or not dir.get_directories().is_empty() or dir.is_link(files[0]):
			return ERR_ALREADY_IN_USE
		var pid := int(files[0].get_slice("-", 0))
		var token := files[0].get_slice("-", 1)
		if pid <= 0 or pid > 2147483647 or token.length() != 32 or not token.is_valid_hex_number(false) \
				or files[0] != "%d-%s" % [pid,token] or owner_alive(pid) \
				or FileAccess.get_file_as_string(lock.path_join(files[0])) != files[0]:
			return ERR_ALREADY_IN_USE
		if dir.remove(files[0]) != OK or DirAccess.remove_absolute(lock) != OK \
				or DirAccess.make_dir_absolute(lock) != OK:
			return ERR_ALREADY_IN_USE
	_owner = lock.path_join("%d-%s" % [OS.get_process_id(), Crypto.new().generate_random_bytes(16).hex_encode()])
	var marker := FileAccess.open(_owner, FileAccess.WRITE)
	if not marker:
		_owner = ""
		DirAccess.remove_absolute(lock)
		return ERR_CANT_CREATE
	var written := marker.store_string(_owner.get_file())
	marker.close()
	if not written or FileAccess.get_file_as_string(_owner) != _owner.get_file():
		_release()
		return ERR_FILE_CANT_WRITE
	return OK

func _owns_lock() -> bool:
	if _owner.is_empty() or not FileAccess.file_exists(_owner):
		return false
	var root := DirAccess.open(_root)
	var lock := DirAccess.open(_owner.get_base_dir())
	if not root or root.is_link(LOCK) or not lock or lock.is_link(_owner.get_file()):
		return false
	var marker := FileAccess.open(_owner, FileAccess.READ)
	return marker != null and marker.get_as_text() == _owner.get_file()

func _release() -> void:
	if _owns_lock() and DirAccess.remove_absolute(_owner) == OK:
		DirAccess.remove_absolute(_root.path_join(LOCK))
	_owner = ""

## Validate the format version first, even when the checksum is absent.
## Only the on-disk representation adds a checksum over the canonical integers.
func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {"error":ERR_FILE_CANT_READ}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK or not parser.data is Dictionary:
		return {"error":ERR_INVALID_DATA}
	var data: Dictionary = parser.data
	var checksum: Variant = data.get("checksum")
	data.erase("checksum")
	var profile := Profile.new()
	var err := profile.restore(data)
	if err != OK:
		return {"error":err}
	var doc := profile.snapshot()
	if not checksum is String or checksum != JSON.stringify(doc).sha256_text():
		return {"error":ERR_INVALID_DATA}
	return {"error":OK, "doc":doc}

func _catalog() -> Dictionary:
	var dir := DirAccess.open(_root)
	if not dir:
		return {"error":ERR_CANT_OPEN}
	var valid := {}
	var damaged := []
	var current := {}
	# Resolve case-insensitive aliases, preserving the actual path for all writes.
	var names := {}
	var ambiguous := false
	dir.include_hidden = true
	for actual in dir.get_files():
		var name := actual.to_lower()
		var rev := int(name.get_slice(".", 1)) if name.begins_with("player-profile.") else -1
		if name != MAIN and (rev < 0 or name != BACKUP % rev):
			continue
		if names.has(name):
			ambiguous = true
		names[name] = actual
		if dir.is_link(actual):
			return {"error":ERR_FILE_CANT_READ}
		var record := _read(_root.path_join(actual))
		if record.error == ERR_INVALID_DATA or (record.error == OK and name != MAIN and record.doc.revision != rev):
			damaged.append(actual)
		elif record.error != OK:
			return record
		elif name == MAIN:
			current = record.doc
		else:
			valid[rev] = record.doc
	if ambiguous or (current.is_empty() and valid.is_empty() and not damaged.is_empty()):
		return {"error":ERR_INVALID_DATA}
	return {"error":OK, "current":current, "valid":valid, "damaged":damaged, "names":names}

func _scan() -> Error:
	var entries := _catalog()
	if entries.error != OK:
		return entries.error
	_latest = entries.current
	if not entries.valid.is_empty():
		var newest: int = entries.valid.keys().max()
		if _latest.is_empty() or newest > _latest.revision:
			_latest = entries.valid[newest]
	if _latest.is_empty():
		_latest = Profile.new().snapshot()
	_history = History.new(_root, _latest, _replace, _owns_lock, _favorite_retries)
	var copies: Array = entries.valid.values()
	if not entries.current.is_empty() and entries.current != _latest:
		copies.append(entries.current)
	return _history.rebuild_index(copies)

## History staging and publication share this worker and its retry queue.
func _save(doc: Dictionary, history: Dictionary) -> Error:
	if not _owns_lock():
		return ERR_ALREADY_IN_USE
	var entries := _catalog()
	if entries.error != OK:
		return entries.error
	var old: Dictionary = entries.current
	var valid: Dictionary = entries.valid
	if (not old.is_empty() and old.revision >= doc.revision and old != doc) \
			or (not valid.is_empty() and valid.keys().max() > doc.revision) \
			or (valid.has(doc.revision) and valid[doc.revision] != doc):
		return ERR_INVALID_DATA
	if not history.is_empty():
		var staged := _history.write_batch(history, doc)
		if staged != OK:
			return staged
	# A damaged main may have been recovered from an exact, valid backup.
	if old == doc or valid.has(doc.revision):
		var copies := valid.values()
		if not old.is_empty() and old != doc:
			copies.append(old)
		return _history.publish(doc,copies)
	var new_backup := not old.is_empty() and not valid.has(old.revision)
	var main: String = entries.names.get(MAIN, MAIN)
	var backup := ""
	if new_backup:
		backup = entries.names.get(BACKUP % old.revision, BACKUP % old.revision)
		var backup_err := _install(backup, old, entries.damaged)
		if backup_err != OK:
			return backup_err
		valid[old.revision] = old
	var err := _install(main, doc, entries.damaged)
	if err != OK:
		# Some filesystems can lose the destination on a failed rename.
		# Only roll back our new backup if the original is still intact.
		if new_backup and _read(_root.path_join(main)).get("doc") == old and _owns_lock():
			DirAccess.remove_absolute(_root.path_join(backup))
		return err
	var revisions := valid.keys()
	revisions.sort()
	while revisions.size() > KEEP and _owns_lock():
		var revision: int = revisions.pop_front()
		var name := BACKUP % revision
		var path := _root.path_join(entries.names.get(name, name))
		if DirAccess.remove_absolute(path) != OK:
			push_warning("无法清理旧备份 " + path)
		else:
			valid.erase(revision)
	return _history.publish(doc,valid.values())

func _install(name: String, doc: Dictionary, damaged: Array) -> Error:
	var path := _root.path_join(name)
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var temp := path + ".tmp-" + token
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return ERR_FILE_CANT_WRITE
	var data := doc.duplicate()
	data.checksum = JSON.stringify(doc).sha256_text()
	var ok := file.store_string(JSON.stringify(data))
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	var err := ERR_FILE_CANT_WRITE
	if ok and _read(temp).get("doc") == doc:
		if not _owns_lock():
			err = ERR_ALREADY_IN_USE
		elif name in damaged:
			err = DirAccess.copy_absolute(path, path + ".bad-" + token)
		else:
			err = OK
		if err == OK:
			err = _replace(temp, path)
	if err != OK:
		DirAccess.remove_absolute(temp)
	return err

func _replace(temp: String, target: String) -> Error:
	if not _owns_lock():
		return ERR_ALREADY_IN_USE
	return DirAccess.rename_absolute(temp, target)
