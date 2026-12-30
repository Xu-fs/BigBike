extends RefCounted
## Local practice results only. Times are integral physics ticks, never rounded seconds.
const Layout = preload("res://levels/park_layout.gd")
const Drill = preload("res://ride/practice_drill.gd")
const FILENAME := "practice-v1.json"
var path := "user://" + FILENAME
var error := ""
var previous_best := 0
var _rows := {}
var _course := ""

func _init() -> void:
	if "--bb-test" in OS.get_cmdline_user_args():
		var folder := OS.get_environment("BB_QA_DIR")
		path = folder.path_join(FILENAME) if folder.is_absolute_path() else ""

func open(course: Layout, revision: String = "") -> void:
	# In-memory edits to the same .tres can change the difficulty.
	var course_data := [course.title, course.crossing, course.radii.x, course.radii.y,
		course.gates_per_loop, course.gate_radius, course.gravel_start, course.wet_start,
		course.wet_end, course.ramp_start, course.lip, course.landing_end, course.finish]
	# Only new route revisions opt into an extra key; preserve old rows and legacy layouts.
	if not revision.is_empty():
		course_data.append(revision)
	_course = JSON.stringify(course_data, "", true, true)
	previous_best = 0
	if not path.is_empty():
		_read()

func _key(mode: int, seat: int, assist: int) -> String:
	return "%s/%d/%d/%d" % [_course, mode, seat, assist]

func lookup(mode: int, seat: int, assist: int) -> Dictionary:
	return _rows.get(_key(mode, seat, assist), {}).duplicate()

func _valid(row: Variant) -> bool:
	if not row is Dictionary:
		return false
	for field in ["first", "best", "last", "wins"]:
		var n: Variant = row.get(field)
		if typeof(n) not in [TYPE_FLOAT, TYPE_INT] or n < 1 or n > 2147483647 or n != int(n):
			return false
	return row.best <= row.first and row.best <= row.last

func _read() -> void:
	error = ""
	_rows.clear()
	if not FileAccess.file_exists(path):
		return
	var parser := JSON.new()
	var data: Variant = null
	if parser.parse(FileAccess.get_file_as_string(path)) == OK:
		data = parser.data
	if not data is Dictionary or data.get("version") != 1 or not data.get("records") is Dictionary:
		error = "无法读取练习纪录，已保留原文件"
		return
	for row in data.records.values():
		if not _valid(row):
			error = "练习纪录格式异常，已保留原文件"
			return
	_rows = data.records

func _save() -> bool:
	var tmp := path + ".tmp-%d" % OS.get_process_id()
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(JSON.stringify({"version":1, "records":_rows}))
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),
		ProjectSettings.globalize_path(path)) == OK

func record(mode: int, seat: int, assist: int, ticks: int) -> void:
	previous_best = 0
	if ticks <= 0 or _course.is_empty():
		return
	if not path.is_empty():
		_read()
		if error:
			return
	var key := _key(mode, seat, assist)
	var old: Dictionary = _rows.get(key, {})
	previous_best = int(old.get("best", 0))
	_rows[key] = {"first":int(old.get("first", ticks)), "last":ticks,
		"wins":int(old.get("wins", 0))+1, "best":mini(ticks, previous_best) if previous_best else ticks}
	if not path.is_empty() and not _save():
		if old.is_empty():
			_rows.erase(key)
		else:
			_rows[key] = old
		error = "本次成绩未保存，请检查存储空间"

func completed(seat: int, assist: int) -> int:
	var count := 0
	for mode in range(Drill.RELAY, Drill.TITLES.size()):
		if _rows.has(_key(mode, seat, assist)):
			count += 1
	return count

func comparison(ticks: int) -> String:
	if error:
		return error
	if previous_best == 0:
		return "首次完成"
	if previous_best == ticks:
		return "追平个人最佳"
	if previous_best > ticks:
		return "新纪录 · 快了 %.2f 秒" % ((previous_best-ticks)/60.0)
	return "距最佳 %.2f 秒" % ((ticks-previous_best)/60.0)
