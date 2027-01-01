extends RefCounted
## Per-installation copy of authoritative adventure checkpoints. No account,
## settings, credentials, role, timers or personal records cross this boundary.
const Catalog = preload("res://levels/catalog.gd")
const PathPolicy = preload("res://ride/profile_path.gd")
const FILE := "coop-v1.json"
const VERSION := 1
const LIMIT := 16384
var path := ""
var levels := {}
var revision := 0
var notice := ""
var readonly := false
var _recovered := false
var _snapshot := ""

static func point(id: StringName, branch: Array, done: bool) -> Dictionary:
	var item := Catalog.entry(id)
	if item.is_empty():
		return {}
	var data := {"id":str(id),"version":item.version,"route":str(item.route),
		"cp":branch.size()-1,"path":Array(PackedStringArray(branch)),"done":done}
	return data if valid(data) else {}

static func valid(data: Variant) -> bool:
	if not data is Dictionary or data.size() != 6 or not data.has_all(["id","version","route","cp","path","done"]):
		return false
	if not data.id is String or not data.route is String or not data.done is bool or not data.path is Array:
		return false
	if typeof(data.cp) not in [TYPE_INT,TYPE_FLOAT] or typeof(data.version) not in [TYPE_INT,TYPE_FLOAT]:
		return false
	if data.id.length() > 32 or data.path.is_empty() or data.path.size() > 16 or data.cp != data.path.size()-1:
		return false
	var item := Catalog.entry(data.id)
	if item.is_empty() or data.version != item.version or data.route != item.route:
		return false
	var route := Catalog.build(data.id)
	var allowed: Array = [route.first]
	for part in data.path:
		if not part is String or part.length() > 32 or not part in allowed:
			return false
		var section := route.find(part)
		if not section or section.length_m() <= Catalog.Route.ENTRY:
			return false
		allowed = section.successors
	return not data.done or (allowed.is_empty() and data.path.back() == item.finish)

static func rank(data: Dictionary) -> int:
	if data.is_empty():
		return -1
	return (100 if data.id == Catalog.SECOND else 0) + int(data.cp) + (20 if data.done else 0)

func proposal() -> Dictionary:
	var ridge: Dictionary = levels.get(str(Catalog.SECOND),{})
	if not ridge.is_empty() and not ridge.done:
		return ridge.duplicate(true)
	var first: Dictionary = levels.get(str(Catalog.START),{})
	if first.is_empty():
		return {}
	if not first.done:
		return first.duplicate(true)
	if ridge.is_empty():
		return point(Catalog.SECOND,[Catalog.build(Catalog.SECOND).first],false)
	return {}

static func describe(data: Dictionary) -> String:
	if data.is_empty():
		return "起点"
	var branch := " · 断桥" if "jump" in data.path else (" · 缓坡" if "creek" in data.path else "")
	return "%s CP%02d%s" % [Catalog.entry(data.id).title, int(data.cp), branch]

func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {"status":"absent"}
	var input := FileAccess.open(file, FileAccess.READ)
	if not input or input.get_length() > LIMIT:
		return {"status":"blocked"}
	var raw := input.get_as_text()
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		return {"status":"broken"}
	var doc: Dictionary = json.data
	if doc.get("version") != VERSION:
		return {"status":"blocked"}
	var checksum: Variant = doc.get("checksum")
	doc.erase("checksum")
	if not checksum is String or checksum != JSON.stringify(doc).sha256_text():
		return {"status":"broken"}
	if doc.size() != 3 or not doc.get("levels") is Dictionary or not doc.get("revision") is float \
			or doc.revision <= 0 or doc.revision > 2147483647 or doc.revision != floor(doc.revision):
		return {"status":"blocked"}
	for key in doc.levels:
		var row: Variant = doc.levels[key]
		if not valid(row) or key != row.id:
			return {"status":"blocked"}
	return {"status":"ok","doc":doc,"raw":raw}

func open(file := PathPolicy.file(FILE)) -> void:
	path = file
	levels = {}
	revision = 0
	notice = ""
	_recovered = false
	_snapshot = ""
	readonly = path.is_empty()
	if readonly:
		return
	var primary := _read(path)
	var backup := _read(path+".bak")
	if primary.status == "blocked" or backup.status == "blocked":
		_block("存档或关卡版本不兼容，原文件已保留")
		return
	var selected := primary
	if backup.status == "ok" and (primary.status != "ok" or backup.doc.revision > primary.doc.revision):
		selected = backup
		_recovered = true
		notice = "已恢复合作备份，请核对出发点"
	if selected.status == "ok":
		levels = selected.doc.levels
		revision = int(selected.doc.revision)
		_snapshot = selected.raw
	elif primary.status != "absent" or backup.status != "absent":
		_block("合作存档损坏，已保留原件")
	elif FileAccess.file_exists(path.get_base_dir().path_join("progress.json")):
		notice = "旧摘要已保留，请从起点开始"

func _block(message: String) -> void:
	readonly = true
	notice = message

func _rename(a: String, b: String) -> bool:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(a),ProjectSettings.globalize_path(b)) == OK

func _publish(next: Dictionary) -> bool:
	var suffix := Crypto.new().generate_random_bytes(8).hex_encode()
	var temp := path+".tmp-"+suffix
	var data := {"version":VERSION,"revision":revision+1,"levels":next}
	data.checksum = JSON.stringify(JSON.parse_string(JSON.stringify(data))).sha256_text()
	var output := FileAccess.open(temp,FileAccess.WRITE)
	if not output:
		return false
	var written := output.store_string(JSON.stringify(data))
	output.flush()
	written = written and output.get_error() == OK
	output.close()
	var candidate := _read(temp)
	if not written or candidate.status != "ok" or candidate.doc.revision != revision+1:
		return false
	# Preserve damaged originals and the last good generation even if the
	# process exits between renames. Never promote an abandoned temp file.
	var previous := _read(path)
	var backup := _read(path+".bak")
	if backup.status == "blocked" or previous.status == "blocked":
		return false
	if _recovered:
		if backup.get("raw") != _snapshot:
			return false
		if previous.status != "absent" and not _rename(path,path+".replaced-"+suffix):
			return false
	elif previous.status != "absent":
		if previous.get("raw") != _snapshot:
			return false
		if backup.status == "broken" and not _rename(path+".bak",path+".bak.damaged-"+suffix):
			return false
		if not _rename(path,path+".bak"):
			return false
	elif revision != 0:
		return false
	if not _rename(temp,path):
		return false
	_snapshot = candidate.raw
	_recovered = false
	return true

func record(data: Dictionary) -> bool:
	if readonly or not valid(data):
		return false
	if rank(data) <= rank(levels.get(data.id,{})):
		return true
	var next := levels.duplicate(true)
	next[data.id] = data.duplicate(true)
	if not _publish(next):
		_block("进度未保存，请检查目录或磁盘空间")
		return false
	levels = next
	revision += 1
	notice = ""
	return true
