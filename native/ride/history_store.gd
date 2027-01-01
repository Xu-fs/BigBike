extends RefCounted
## ProfileStore owns this instance and serializes all operations under its lock.
## A pending file is a proposal. Only the exact committed profile authorizes it.
const Experience = preload("res://levels/ride_experience.gd")
const Drill = preload("res://ride/practice_drill.gd")
const SUMMARY := "summary.json"
const PENDING := "pending.json"
const INDEX := "index.json"
const LIMIT := 500
const DETAILS := 30

var _root: String
var _path: String
var _doc: Dictionary
var _replace: Callable
var _owns: Callable
var _versions := {}
var _copies := []
var _favorite_retries: Dictionary
var _pending := []
var _block := RegEx.new()

func _init(root: String, doc: Dictionary, replace: Callable, owns: Callable, retries: Dictionary) -> void:
	_root = root
	_path = root.path_join("ride-history")
	_doc = doc
	_replace = replace
	_owns = owns
	_favorite_retries = retries
	_block.compile("^(events|track)-[0-9]+-[0-9]+-[a-f0-9]{64}\\.json$")

func _id(value: Variant) -> bool:
	return value is String and value.length() == 32 and value == value.to_lower() \
		and value[0] not in ["+","-"] and value.is_valid_hex_number(false)

func _safe(dir: String, name: String) -> bool:
	var parent := DirAccess.open(dir)
	return parent != null and not parent.is_link(name)

func _inside(id: String) -> bool:
	return _id(id) and _safe(_root,"ride-history") and _safe(_path,id)

func _write(dir: String, name: String, text: String) -> Error:
	if not _owns.call() or not _safe(dir,name):
		return ERR_FILE_CANT_WRITE
	var path := dir.path_join(name)
	var temp := dir.path_join("tmp-" + Crypto.new().generate_random_bytes(16).hex_encode())
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if not file:
		return ERR_FILE_CANT_WRITE
	var ok := file.store_string(text)
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	var err := ERR_FILE_CANT_WRITE
	if ok and FileAccess.get_file_as_string(temp) == text and _safe(dir,name):
		err = _replace.call(temp,path)
	if err != OK:
		DirAccess.remove_absolute(temp)
	return err

## Godot parses JSON numbers as floats. Canonicalize before checksumming.
static func encode_rows(rows: Array) -> String:
	var values: Array = JSON.parse_string(JSON.stringify(rows))
	return JSON.stringify({"version":1,"rows":values,"checksum":JSON.stringify(values).sha256_text()})

func _read(id: String, name: String) -> Array:
	var dir := _path.path_join(id)
	if not _inside(id) or not _safe(dir,name):
		return []
	var parser := JSON.new()
	var file := FileAccess.open(dir.path_join(name), FileAccess.READ)
	if not file or parser.parse(file.get_as_text()) != OK:
		return []
	var data: Variant = parser.data
	if not data is Dictionary or not data.get("version") is float or data.version != 1 or not data.get("rows") is Array \
			or not data.get("checksum") is String or data.checksum != JSON.stringify(data.rows).sha256_text():
		return []
	for row in data.rows:
		if not row is Dictionary or not row.get("run_id") is String or row.run_id != id or not row.get("revision") is float \
				or row.revision <= 0 or not row.get("profile") is String or not row.get("summary") is Dictionary \
				or not row.summary.get("run_id") is String or row.summary.run_id != id or not row.summary.get("tick") is float \
				or row.summary.get("status") not in ["active","finished","incomplete","drill"] \
				or not row.get("blocks") is Array or not row.get("group") is String \
				or not row.get("reserved") is bool or not row.get("favorite") is bool or not row.get("gaps") is Array:
			return []
		for block in row.blocks:
			if not block is String or not _block.search(block):
				return []
	return data.rows

func _matches(row: Dictionary) -> bool:
	return row.revision == _doc.revision and row.profile == JSON.stringify(_doc).sha256_text() \
		and row.run_id == _doc.cursor.get("run_id")

func _isolate(id: String, name: String) -> Error:
	var path := _path.path_join(id).path_join(name)
	return _replace.call(path, path + ".orphan-" + Crypto.new().generate_random_bytes(8).hex_encode())

## Restore at most one summary per run, never replay events or mutate totals.
## Move rejected proposals aside now, before a different save reuses the number.
func rebuild_index(copies: Array = _copies) -> Error:
	_copies = copies
	_versions.clear()
	if not _safe(_root,"ride-history"):
		return ERR_FILE_CANT_READ
	if not DirAccess.dir_exists_absolute(_path):
		return OK
	var parent := DirAccess.open(_path)
	if not parent:
		return ERR_CANT_OPEN
	for id in parent.get_directories():
		if not _inside(id):
			continue
		var dir := _path.path_join(id)
		if _safe(dir,PENDING) and FileAccess.file_exists(dir.path_join(PENDING)):
			var pending := _read(id,PENDING)
			if not pending.is_empty() and _matches(pending[0]):
				if not _safe(dir,SUMMARY) or _replace.call(dir.path_join(PENDING),dir.path_join(SUMMARY)) != OK:
					return ERR_FILE_CANT_WRITE
			elif not pending.is_empty() and _isolate(id,PENDING) != OK:
				return ERR_FILE_CANT_WRITE
		if not _safe(dir,SUMMARY) or not FileAccess.file_exists(dir.path_join(SUMMARY)):
			continue
		var rows := _read(id,SUMMARY)
		if rows.is_empty():
			continue
		var old_size := rows.size()
		while not rows.is_empty() and rows[0].revision >= _doc.revision and not _matches(rows[0]):
			rows.pop_front()
		if rows.size() != old_size:
			if rows.is_empty():
				if _isolate(id,SUMMARY) != OK:
					return ERR_FILE_CANT_WRITE
			elif _write(dir,SUMMARY,encode_rows(rows)) != OK:
				return ERR_FILE_CANT_WRITE
		if not rows.is_empty():
			_versions[id] = rows
	return _index_and_prune()

func _chunk(id: String, kind: String, items: Array, names: Array) -> Error:
	if items.is_empty():
		return OK
	var key := "seq" if kind == "events" else "tick"
	var last := -1
	for item in items:
		if not item is Dictionary or item.get("run_id") != id or not item.get(key) is int or item[key] <= last:
			return ERR_INVALID_DATA
		last = item[key]
	var data := JSON.stringify(items)
	var name := "%s-%d-%d-%s.json" % [kind,items[0][key],last,data.sha256_text()]
	var dir := _path.path_join(id)
	if not _safe(dir,name):
		return ERR_FILE_CANT_WRITE
	if FileAccess.file_exists(dir.path_join(name)):
		if FileAccess.get_file_as_string(dir.path_join(name)) != data:
			return ERR_INVALID_DATA
	else:
		var err := _write(dir,name,data)
		if err != OK:
			return err
	if name not in names:
		names.append(name)
	return OK

func _group(head: Dictionary, path: Array, leg: int) -> String:
	var meta: Dictionary = head.get("meta",{})
	if head.status != "finished" or meta.get("mode",Drill.FULL) != Drill.FULL:
		return ""
	var frame := {} if path.is_empty() else {"trail":{"path":path}}
	var key := Experience.record_revision(meta.get("config",""),frame,meta.get("practice",false))
	return "%s/%d/%d" % [key,leg,meta.get("assist",0)]

## Stage immutable chunks and an unpublished summary. Save only the three
## preceding revisions of this run for recovery from profile backups.
func write_batch(batch: Dictionary, doc: Dictionary = _doc) -> Error:
	var cursor: Dictionary = doc.cursor
	var id: Variant = batch.get("run_id")
	if not _id(id) or id != cursor.get("run_id") or batch.get("revision") != doc.revision \
			or not batch.get("summary") is Dictionary or not batch.get("reserved",false) is bool:
		return ERR_INVALID_DATA
	for key in ["events","track","path","gaps"]:
		if not batch.get(key,[]) is Array:
			return ERR_INVALID_DATA
	var rows: Array = _versions.get(id,[]).duplicate()
	var old: Dictionary = {} if rows.is_empty() else rows[0]
	var head: Dictionary = batch.summary
	if head.is_empty() and cursor.status == "incomplete":
		head = old.get("summary",{}).duplicate()
		head.merge({"run_id":id,"tick":cursor.ticks,"seq":cursor.seq,"status":"incomplete"},true)
	if head.get("run_id") != id or head.get("status") != cursor.status or head.get("tick") != cursor.ticks \
			or head.get("seq") != cursor.seq or not head.get("meta",{}) is Dictionary:
		return ERR_INVALID_DATA
	if not _safe(_root,"ride-history") or DirAccess.make_dir_recursive_absolute(_path) != OK or not _inside(id):
		return ERR_FILE_CANT_WRITE
	var dir := _path.path_join(id)
	if DirAccess.make_dir_recursive_absolute(dir) != OK or not _safe(dir,SUMMARY) or not _safe(dir,PENDING):
		return ERR_FILE_CANT_WRITE
	if (old.is_empty() and FileAccess.file_exists(dir.path_join(SUMMARY))) \
			or (FileAccess.file_exists(dir.path_join(PENDING)) and _read(id,PENDING).is_empty()):
		return ERR_INVALID_DATA
	var names: Array = old.get("blocks",[]).duplicate()
	for kind in ["events","track"]:
		var err := _chunk(id,kind,batch.get(kind,[]),names)
		if err != OK:
			return err
	var gaps: Array = old.get("gaps",[]).duplicate()
	var incoming: Array = JSON.parse_string(JSON.stringify(batch.get("gaps",[])))
	for gap in incoming:
		if gap not in gaps:
			gaps.append(gap)
	var group := _group(head,batch.get("path",[]),cursor.local_leg)
	if old.get("revision") == doc.revision:
		group = old.group
		rows.pop_front()
	var row := {"run_id":id,"revision":doc.revision,"profile":JSON.stringify(doc).sha256_text(),
		"summary":head,"local_leg":cursor.local_leg,"group":group,
		"favorite":old.get("favorite",false),"reserved":batch.get("reserved",false),"blocks":names,"gaps":gaps}
	rows.push_front(row)
	_pending = rows.slice(0,4)
	return _write(dir,PENDING,encode_rows(_pending))

func publish(doc: Dictionary, copies: Array) -> Error:
	_doc = doc
	_copies = copies
	if _pending.is_empty():
		return OK if _versions.is_empty() else prune()
	var id: String = _pending[0].run_id
	var dir := _path.path_join(id)
	if not _matches(_pending[0]) or not _inside(id) or not _safe(dir,SUMMARY) or not _safe(dir,PENDING):
		return ERR_INVALID_DATA
	var err: Error = _replace.call(dir.path_join(PENDING),dir.path_join(SUMMARY))
	if err != OK:
		return err
	_versions[id] = _pending
	_pending = []
	return _index_and_prune()

func _index(versions: Dictionary) -> Error:
	if not _safe(_root,"ride-history"):
		return ERR_FILE_CANT_WRITE
	var runs := {}
	for id in versions:
		runs[id] = versions[id][0]
	return _write(_path,INDEX,JSON.stringify({"version":1,"runs":runs}))

func _index_and_prune() -> Error:
	var err := _index(_versions)
	return prune() if err == OK else err

func set_favorite(run_id: String, enabled: bool) -> Error:
	if not _versions.has(run_id) or not _inside(run_id):
		return ERR_DOES_NOT_EXIST
	return prune(run_id,enabled)

## A former winner must survive as long as any valid backup can restore it.
## Revisions need not be consecutive, so inspect the actual recovery points.
func _protected() -> Dictionary:
	var keep := {}
	for doc in _copies + [_doc]:
		var digest := JSON.stringify(doc).sha256_text()
		var best := {}
		for rows in _versions.values():
			for row in rows:
				if row.revision > doc.revision or (row.revision == doc.revision and row.profile != digest):
					continue
				if row.reserved or row.summary.status == "active":
					keep[row.run_id] = true
				if row.group != "":
					var prev: Dictionary = best.get(row.group,{})
					if prev.is_empty() or row.summary.tick < prev.summary.tick \
							or (row.summary.tick == prev.summary.tick and row.revision < prev.revision):
						best[row.group] = row
				break
		for winner in best.values():
			keep[winner.run_id] = true
	return keep

func prune(toggle := "", enabled := false) -> Error:
	var planned := _versions.duplicate()
	var changes := {}
	if toggle != "":
		planned[toggle] = _versions[toggle].duplicate(true)
		for row in planned[toggle]:
			row.favorite = enabled
		changes[toggle] = true
	var keep := _protected()
	var ordered := []
	for rows in planned.values():
		ordered.append(rows[0])
	ordered.sort_custom(func(a,b): return a.revision > b.revision)
	var summaries := 0
	var details := 0
	for row in ordered:
		# A failed toggle must neither lose its target nor block unrelated saves.
		if row.favorite or keep.has(row.run_id) or (row.run_id != toggle and _favorite_retries.has(row.run_id)):
			continue
		summaries += 1
		if not row.blocks.is_empty():
			details += 1
		if summaries > LIMIT:
			planned.erase(row.run_id)
			changes[row.run_id] = true
		elif details > DETAILS and not row.blocks.is_empty():
			var compact: Dictionary = row.duplicate()
			compact.blocks = []
			planned[row.run_id] = [compact]
			changes[row.run_id] = true
	if changes.is_empty():
		return OK
	# First remove references in the index. Until the corresponding summary is
	# replaced, startup can still recover the old record with all its blocks.
	var err := _index(planned)
	if err != OK:
		return err
	for id in changes:
		err = _change(id,planned.get(id,[]))
		if err != OK:
			_index(_versions)
			return err
	return OK

func _change(id: String, rows: Array) -> Error:
	var dir := _path.path_join(id)
	var disk := _read(id,SUMMARY)
	if disk.is_empty() or encode_rows(disk) != encode_rows(_versions[id]):
		return ERR_INVALID_DATA
	if not _inside(id) or not _safe(dir,SUMMARY) or not _owns.call():
		return ERR_FILE_CANT_WRITE
	if rows.is_empty():
		if DirAccess.remove_absolute(dir.path_join(SUMMARY)) != OK:
			return ERR_FILE_CANT_WRITE
		_versions.erase(id)
	else:
		var err := _write(dir,SUMMARY,encode_rows(rows))
		if err != OK:
			return err
		_versions[id] = rows
		if not rows[0].blocks.is_empty():
			return OK
	# No durable metadata can reference these blocks now. A failed unlink
	# leaves an unreferenced file, never a missing detail in a protected run.
	for name in disk[0].blocks:
		if not _inside(id) or not _safe(dir,name) or not _owns.call():
			continue
		var path := dir.path_join(name)
		if FileAccess.file_exists(path) and FileAccess.get_sha256(path) == name.get_basename().get_slice("-",3):
			if DirAccess.remove_absolute(path) != OK:
				push_warning("无法清理旧明细 " + path)
	if rows.is_empty() and _inside(id) and _owns.call():
		DirAccess.remove_absolute(dir)
	return OK
