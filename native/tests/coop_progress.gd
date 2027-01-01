extends SceneTree
const Book = preload("res://ride/coop_progress.gd")
const Catalog = Book.Catalog
var failed := false

class Interrupted extends Book:
	func _rename(a: String,b: String) -> bool:
		return false if ".tmp-" in a else super._rename(a,b)

func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failed = true

func write(file: String, data: String) -> void:
	var stream := FileAccess.open(file, FileAccess.WRITE)
	stream.store_string(data)
	stream.close()

func _initialize() -> void:
	var root_path := OS.get_environment("BB_QA_DIR")
	if not root_path.is_absolute_path():
		quit(2)
		return
	var folder := root_path.path_join("coop-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var path := folder.path_join(Book.FILE)
	var book := Book.new()
	var legacy := '{"cp":6,"finished":true}'
	for name in ["progress.json","practice-v1.json","keyboard.cfg","presentation.cfg"]:
		write(folder.path_join(name),legacy)
	book.open(path)
	check(book.proposal().is_empty() and book.revision == 0 and "旧摘要" in book.notice, "legacy is not a finish")
	var path1 := ["camp","rise","bends","logs","gate","jump","summit"]
	var a := Book.point(Catalog.START,path1.slice(0,3),false)
	var b := Book.point(Catalog.START,path1.slice(0,6),false)
	var win := Book.point(Catalog.START,path1,true)
	check(not Book.valid({}) and not Book.valid({"id":1}),"bad type")
	check(Book.point(Catalog.START,["camp","summit"],true).is_empty(),"no teleport")
	check(Book.point(Catalog.START,["camp","rise"],true).is_empty(),"no early finish")
	check(book.record(a) and book.record(b) and book.record(a) and book.revision == 2,"monotonic")
	var other := Book.point(Catalog.START,["camp","rise","bends","logs","gate","creek"],false)
	check(book.record(other) and book.revision == 2, "same checkpoint does not replace a different branch")
	book.open(path)
	check(book.proposal().get("cp")==5 and "断桥" in Book.describe(book.proposal()),"branch restart")
	var interrupted := Interrupted.new()
	interrupted.open(path)
	check(not interrupted.record(win) and interrupted.readonly,"interrupted publication")
	book.open(path)
	check(book.revision == 2 and "备份" in book.notice and not FileAccess.file_exists(path),"ignore orphan temp")
	check(book.record(win) and book.record(win) and book.revision == 3,"once only")
	check(book.proposal().get("id") == Catalog.SECOND,"ridge after forest finish")
	write(path,"{")
	book.open(path)
	check(book.revision==2 and FileAccess.get_file_as_string(path)=="{","restore without rewriting damage")
	check(book.record(win),"save after recovery")
	var preserved := false
	for name in DirAccess.get_files_at(folder):
		if ".replaced-" in name:
			preserved = FileAccess.get_file_as_string(folder.path_join(name)) == "{"
	check(preserved,"keep corrupt bytes")
	var good: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	for patch in [{"version":9},{"cp":3},{"path":["camp","jump"]}]:
		var doc := good.duplicate(true)
		doc.levels.forest_bridge.merge(patch,true)
		doc.erase("checksum")
		doc.checksum = JSON.stringify(JSON.parse_string(JSON.stringify(doc))).sha256_text()
		write(path,JSON.stringify(doc))
		book.open(path)
		check(book.readonly and not book.record(a) and book.proposal().is_empty(),"incompatible authority")
	write(path,'{"version":2}')
	book.open(path)
	check(book.readonly and not book.record(win) and FileAccess.get_file_as_string(path)=='{"version":2}',"future preserved")
	for file in [path,path+".bak"]:
		write(file,"{")
	book.open(path)
	check(book.readonly and book.proposal().is_empty(),"all corrupt")
	book.open(folder.path_join("missing/book.json"))
	check(not book.record(win) and book.revision==0,"unwritable")
	for name in ["progress.json","practice-v1.json","keyboard.cfg","presentation.cfg"]:
		check(FileAccess.get_file_as_string(folder.path_join(name))==legacy,"untouched "+name)
	print("coop progress checks finished")
	quit(int(failed))
