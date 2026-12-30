extends SceneTree

const Records = preload("res://ride/practice_records.gd")
const Layout = preload("res://levels/park_layout.gd")
const Drill = Records.Drill
var failed := false

func check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		failed = true

func _initialize() -> void:
	var base := OS.get_environment("BB_CSV").get_base_dir()
	if not base.is_absolute_path() or not DirAccess.dir_exists_absolute(base):
		printerr("Run via tools/test_physics.py with an isolated output folder")
		quit(2)
		return
	var file := base.path_join("records-%s.json" % OS.get_process_id())
	var layout: Layout = load("res://levels/pine_ridge.tres")
	var book := Records.new()
	book.path = file
	book.open(layout)
	book.record(Drill.RELAY, 1, 2, 241)
	check(book.comparison(241) == "首次完成", "first recorded result")
	book.record(Drill.RELAY, 1, 2, 181)
	check(book.previous_best == 241 and "快了 1.00" in book.comparison(181), "improved")
	book.record(Drill.RELAY, 1, 2, 181)
	check(book.comparison(181) == "追平个人最佳", "tie")
	book.record(Drill.RELAY, 1, 2, 242)
	check(book.previous_best == 181, "slower")
	book.record(Drill.FULL, 1, 2, 3113)
	var saved := Records.new()
	saved.path = file
	saved.open(layout)
	var row := saved.lookup(Drill.RELAY, 1, 2)
	check(row.get("first") == 241 and row.get("last") == 242 and row.get("wins") == 4, "restore")
	check(row.get("best") == 181 and saved.completed(1, 2) == 1, "separate full time")
	check(saved.completed(2, 2) == 0 and saved.completed(1, 1) == 0, "leg and assist isolation")
	var variant := layout.duplicate() as Layout
	variant.finish += 10
	saved.open(variant)
	check(saved.completed(1, 2) == 0, "layout isolation")
	saved.record(Drill.STOP, 1, 2, 540)
	book.record(Drill.JUMP, 1, 2, 380)
	saved.open(variant)
	check(saved.completed(1, 2) == 1, "another instance keeps prior rows")
	book.open(layout)
	check(book.completed(1, 2) == 2, "second drill on original layout")
	# A changed trail can keep the same title; do not compare different lengths.
	saved.open(layout,"forest-v3")
	check(saved.completed(1,2)==0,"revised route isolated")
	saved.record(Drill.FULL,1,2,4000)
	book.open(layout)
	check(book.completed(1,2)==2,"legacy records remain intact")
	saved.open(layout,"forest-v3")
	check(saved.lookup(Drill.FULL,1,2).get("best")==4000,"revised route record persisted")
	for invalid in ['{', '{"version":2,"records":{}}', '{"version":1,"records":{"id":{"wins":-1}}}']:
		var stream := FileAccess.open(file, FileAccess.WRITE)
		stream.store_string(invalid)
		stream.close()
		book.open(layout)
		book.record(Drill.RELAY, 1, 2, 150)
		check(not book.error.is_empty() and FileAccess.get_file_as_string(file) == invalid, "preserve invalid or unknown data")
	book.path = base.path_join("no-such-folder/records.json")
	book.open(layout)
	book.record(Drill.STOP, 1, 2, 300)
	check(not book.error.is_empty() and book.completed(1, 2) == 0, "no false save confirmation")
	quit(int(failed))
